// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

use crate::common::auth::{authenticated_user, AuthUser};
use crate::common::error::AppError;
use crate::common::response::ApiResponse;
use crate::db::pool::DbPool;
use axum::body::Body;
use axum::extract::{Extension, Path, State};
use axum::http::header::{CONTENT_DISPOSITION, CONTENT_LENGTH, CONTENT_TYPE};
use axum::http::Response;

use axum::Json;
use axum::response::IntoResponse;
use chrono::Utc;
use ::image::Luma;
use printpdf::*;
use qrcode::QrCode;
use serde::Deserialize;
use std::io::{BufWriter, Cursor};
use std::sync::atomic::{AtomicU64, Ordering};
use tracing::warn;

const DB_SELECT_CERT_BY_CODE: &str = r#"
    SELECT uc.id, uc.user_id, uc.template_id,
           CAST(uc.issued_at AS TEXT) AS issued_at,
           uc.verify_code, uc.qr_url, uc.pdf_url,
           CAST(uc.blockchain_metadata AS TEXT) AS blockchain_metadata,
           uc.status, uc.created_at,
           u.full_name,
           t.name AS template_name,
           t.type AS template_type,
           o.name AS organization_name
    FROM user_certificates uc
    JOIN users u ON u.id::text = uc.user_id::text
    JOIN certificate_templates t ON t.id::text = uc.template_id::text
    LEFT JOIN organizations o ON o.id::text = t.organization_id::text
    WHERE uc.verify_code = $1
"#;

const DB_SELECT_EXISTING_CERT: &str = r#"
    SELECT id FROM user_certificates
    WHERE user_id::text = $1 AND template_id::text = $2
"#;

const DB_SELECT_TEMPLATE: &str = r#"
    SELECT id, name FROM certificate_templates WHERE id::text = $1
"#;

const DB_INSERT_CERTIFICATE: &str = r#"
    INSERT INTO user_certificates
        (id, user_id, template_id, issued_at, verify_code,
         blockchain_metadata, pdf_url, qr_url, status)
    VALUES ($1,$2::uuid,$3::uuid,$4::timestamptz,$5,$6::jsonb,$7,$8,$9)
    RETURNING id,
            verify_code,
            CAST(issued_at AS TEXT) AS issued_at,
            blockchain_metadata,
            pdf_url,
            qr_url,
            status
"#;

const DB_SELECT_PORTFOLIO: &str = r#"
    SELECT uc.id, uc.user_id, uc.template_id,
           CAST(uc.issued_at AS TEXT) AS issued_at,
           uc.verify_code, uc.qr_url, uc.pdf_url,
           uc.status, uc.created_at,
           u.full_name,
           t.name AS template_name,
           t.type AS template_type,
           o.name AS organization_name
    FROM user_certificates uc
    JOIN users u ON u.id::text = uc.user_id::text
    JOIN certificate_templates t ON t.id::text = uc.template_id::text
    LEFT JOIN organizations o ON o.id::text = t.organization_id::text
    WHERE uc.user_id::text = $1 AND uc.status = 'active'
    ORDER BY uc.issued_at DESC
"#;

#[derive(Debug, Clone, Deserialize)]
pub struct IssueCertificateBody {
    #[serde(rename = "userId", alias = "user_id")]
    pub user_id: String,
    #[serde(rename = "templateId", alias = "template_id")]
    pub template_id: String,
}

const BASE36_ALPHABET: &str = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ";

fn to_base36(mut value: u64) -> String {
    if value == 0 {
        return String::from("0");
    }
    let mut chars = Vec::new();
    while value > 0 {
        chars.push(BASE36_ALPHABET.chars().nth((value % 36) as usize).unwrap_or('0'));
        value /= 36;
    }
    chars.into_iter().rev().collect()
}

fn generate_verify_code() -> String {
    static SEED: AtomicU64 = AtomicU64::new(0);

    let now = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .expect("time went backwards")
        .as_millis() as u64;

    let mixed = now ^ SEED.fetch_add(1, Ordering::Relaxed);
    let rand = (mixed & 0x0000_FFFF_FFFF_F000) >> 12;

    format!(
        "CERT-{}-{:0>4}",
        to_base36(now),
        to_base36(rand % (36 * 36 * 36 * 36))
    )
}

fn sign_with_blockchain(
    user_id: &str,
    cert_code: &str,
    template_name: &str,
) -> Option<serde_json::Value> {
    Some(crate::modules::blockchain::sign_certificate(user_id, cert_code, template_name))
}

pub async fn issue_certificate(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Json(body): Json<IssueCertificateBody>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let user = authenticated_user(user)?;
    crate::common::auth::ensure_admin(&user)?;

    if body.user_id.is_empty() || body.template_id.is_empty() {
        return Err(AppError::BadRequest(
            "userId và templateId không được để trống.".to_string(),
        ));
    }

    let template = crate::db::query(DB_SELECT_TEMPLATE)
        .bind(&body.template_id)
        .fetch_optional(pool.db())
        .await
        .map_err(AppError::from)?;

    let template = match template {
        Some(row) => row,
        None => {
            return Err(AppError::NotFound("Template không tồn tại".to_string()));
        }
    };

    let existing = crate::db::query(DB_SELECT_EXISTING_CERT)
        .bind(&body.user_id)
        .bind(&body.template_id)
        .fetch_optional(pool.db())
        .await
        .map_err(AppError::from)?;

    if existing.is_some() {
        return Err(AppError::BadRequest(
            "Người dùng đã sở hữu chứng chỉ này".to_string(),
        ));
    }

    let cert_code = generate_verify_code();
    let blockchain_metadata =
        sign_with_blockchain(&body.user_id, &cert_code, &crate::db::text(&template, "name"));

    let inserted = crate::db::query(DB_INSERT_CERTIFICATE)
        .bind(&uuid::Uuid::new_v4().to_string())
        .bind(&body.user_id)
        .bind(&body.template_id)
        .bind(&Utc::now())
        .bind(&cert_code)
        .bind(&blockchain_metadata)
        .bind(&format!("/api/certificates/download/{cert_code}.pdf"))
        .bind(&format!("/api/certificates/verify-qr/{cert_code}"))
        .bind(&"active".to_string())
        .fetch_one(pool.db())
        .await
        .map_err(AppError::from)?;

    Ok(Json(ApiResponse::ok(serde_json::json!({
        "id": crate::db::text(&inserted, "id"),
        "verify_code": crate::db::text(&inserted, "verify_code"),
        "issued_at": crate::db::text(&inserted, "issued_at"),
        "status": crate::db::text(&inserted, "status"),
        "pdf_url": crate::db::opt_text(&inserted, "pdf_url"),
        "qr_url": crate::db::opt_text(&inserted, "qr_url"),
        "blockchain_metadata": crate::db::json(&inserted, "blockchain_metadata"),
        "degraded": blockchain_metadata.is_none(),
    }))))
}

pub async fn verify_certificate(
    State(pool): State<DbPool>,
    Path(code): Path<String>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let row = crate::db::query(DB_SELECT_CERT_BY_CODE)
        .bind(&code)
        .fetch_optional(pool.db())
        .await
        .map_err(AppError::from)?;

    let cert = match row {
        Some(row) => row,
        None => {
            return Ok(Json(ApiResponse::ok(serde_json::json!({
                "isValid": false,
                "message": "Mã xác thực không chính xác."
            }))));
        }
    };

    let blockchain: Option<serde_json::Value> = crate::db::opt_text(&cert, "blockchain_metadata")
        .and_then(|s| s.parse::<serde_json::Value>().ok());

    Ok(Json(ApiResponse::ok(serde_json::json!({
        "isValid": true,
        "message": "Chứng nhận hợp lệ!",
        "details": {
            "title": crate::db::text(&cert, "template_name"),
            "recipient": crate::db::opt_text(&cert, "full_name"),
            "issued_at": crate::db::text(&cert, "issued_at"),
            "blockchain": blockchain,
            "template_type": crate::db::opt_text(&cert, "template_type"),
            "organization_name": crate::db::opt_text(&cert, "organization_name"),
        }
    }))))
}

pub async fn get_portfolio(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let user = authenticated_user(user)?;

    let certs = match crate::db::query(DB_SELECT_PORTFOLIO)
        .bind(&user.id)
        .fetch_all(pool.db())
        .await
    {
        Ok(rows) => rows,
        Err(err) => {
            warn!("could not load user certificates: {}", err);
            return Ok(Json(ApiResponse::ok(serde_json::json!({
                "total": 0,
                "certificates": Vec::<serde_json::Value>::new()
            }))));
        }
    };

    let certificates: Vec<serde_json::Value> = certs
        .into_iter()
        .map(|row| {
            serde_json::json!({
                "id": crate::db::text(&row, "id"),
                "user_id": crate::db::text(&row, "user_id"),
                "template_id": crate::db::text(&row, "template_id"),
                "issued_at": crate::db::text(&row, "issued_at"),
                "verify_code": crate::db::text(&row, "verify_code"),
                "qr_url": crate::db::opt_text(&row, "qr_url"),
                "pdf_url": crate::db::opt_text(&row, "pdf_url"),
                "status": crate::db::text(&row, "status"),
                "created_at": crate::db::text(&row, "created_at"),
                "full_name": crate::db::opt_text(&row, "full_name"),
                "template_name": crate::db::text(&row, "template_name"),
                "template_type": crate::db::text(&row, "template_type"),
                "organization_name": crate::db::opt_text(&row, "organization_name"),
            })
        })
        .collect();

    Ok(Json(ApiResponse::ok(serde_json::json!({
        "total": certificates.len() as i64,
        "certificates": certificates,
    }))))
}

pub async fn download_certificate_pdf(
    State(pool): State<DbPool>,
    Path(code): Path<String>,
) -> Result<impl IntoResponse, AppError> {
    let verify_code = code
        .strip_suffix(".pdf")
        .unwrap_or(&code)
        .to_string();

    let cert = crate::db::query(DB_SELECT_CERT_BY_CODE)
        .bind(&verify_code)
        .fetch_optional(pool.db())
        .await
        .map_err(AppError::from)?;

    let cert = match cert {
        Some(row) => row,
        None => return Err(AppError::NotFound("Chứng chỉ không tồn tại".to_string())),
    };

    let pdf = render_certificate_pdf(&cert)?;

    let mut response = Response::new(Body::from(pdf.clone()));
    let filename = format!("attachment; filename=certificate-{}.pdf", verify_code);

    response.headers_mut().insert(
        CONTENT_TYPE,
        axum::http::HeaderValue::from_static("application/pdf"),
    );
    response.headers_mut().insert(
        CONTENT_DISPOSITION,
        axum::http::HeaderValue::from_str(&filename)
            .map_err(|e| AppError::Internal(format!("không thể tạo header PDF: {}", e)))?,
    );
    response.headers_mut().insert(
        CONTENT_LENGTH,
        axum::http::HeaderValue::from(pdf.len()),
    );

    Ok(response)
}

const PAGE_W: f64 = 297.0;
const PAGE_H: f64 = 210.0;

const MARGIN: f64 = 10.0;

const FONT_BYTES: &[u8] = include_bytes!("./certificate/DejaVuSans.ttf");

fn render_certificate_pdf(row: &sqlx::postgres::PgRow) -> Result<Vec<u8>, AppError> {
    let (doc, page, layer) =
        PdfDocument::new("Chứng nhận EduMap", Mm(PAGE_W), Mm(PAGE_H), "Layer 1");
    let layer = doc.get_page(page).get_layer(layer);

    let mut font_cursor = Cursor::new(FONT_BYTES);
    let font = doc
        .add_external_font(&mut font_cursor)
        .map_err(|e| AppError::Internal(format!("không nạp được font: {}", e)))?;

    let mut border = Line::from_iter(vec![
        (Point::new(Mm(MARGIN), Mm(MARGIN)), false),
        (Point::new(Mm(PAGE_W - MARGIN), Mm(MARGIN)), false),
        (Point::new(Mm(PAGE_W - MARGIN), Mm(PAGE_H - MARGIN)), false),
        (Point::new(Mm(MARGIN), Mm(PAGE_H - MARGIN)), false),
    ]);
    border.set_closed(true);
    border.set_stroke(true);
    border.set_fill(false);

    let gold = Color::Rgb(Rgb::new(234.0 / 256.0, 179.0 / 256.0, 8.0 / 256.0, None));
    let dark = Color::Rgb(Rgb::new(24.0 / 256.0, 24.0 / 256.0, 27.0 / 256.0, None));

    layer.set_outline_color(gold.clone());
    layer.set_outline_thickness(5.0);
    layer.add_shape(border);

    layer.set_fill_color(dark.clone());
    layer.begin_text_section();

    let title = "CHỨNG NHẬN HOÀN THÀNH";
    layer.set_font(&font, 40.0);
    layer.set_text_cursor(
        center_x(title, 40.0),
        Mm(155.0),
    );
    layer.write_text(title, &font);

    let subtitle = "Hệ thống Bản đồ Giáo dục EduMap Biên Hòa trân trọng trao tặng cho:";
    layer.set_font(&font, 20.0);
    layer.set_text_cursor(center_x(subtitle, 20.0), Mm(135.0));
    layer.write_text(subtitle, &font);

    let recipient: String = crate::db::opt_text(&row, "full_name").unwrap_or_default();
    let recipient_name = if recipient.is_empty() {
        "Học viên EduMap".to_string()
    } else {
        recipient
    };
    layer.set_fill_color(gold.clone());
    layer.set_font(&font, 35.0);
    layer.set_text_cursor(center_x(&recipient_name, 35.0), Mm(110.0));
    layer.write_text(&recipient_name, &font);

    layer.set_fill_color(dark.clone());
    layer.set_font(&font, 20.0);
    layer.set_text_cursor(
        center_x("Vì đã hoàn thành xuất sắc:", 20.0),
        Mm(85.0),
    );
    layer.write_text("Vì đã hoàn thành xuất sắc:", &font);

    let template_name: String = crate::db::text(&row, "template_name");
    layer.set_font(&font, 25.0);
    layer.set_text_cursor(center_x(&template_name, 25.0), Mm(70.0));
    layer.write_text(&template_name, &font);

    layer.set_font(&font, 12.0);
    layer.set_text_cursor(Mm(30.0), Mm(38.0));
    layer.write_text(
        &format!("Mã xác thực: {}", crate::db::text(&row, "verify_code")),
        &font,
    );
    layer.set_text_cursor(Mm(30.0), Mm(32.0));
    layer.write_text(
        &format!("Ngày cấp: {}", crate::db::text(&row, "issued_at")),
        &font,
    );

    layer.end_text_section();

    let verify_code: String = crate::db::text(&row, "verify_code");
    let qr_url = format!("https://edumap.vn/verify/{}", verify_code);
    let qr_code = QrCode::new(qr_url.as_bytes())
        .map_err(|e| AppError::Internal(format!("tạo QR thất bại: {}", e)))?;
    let qr_image = qr_code.render::<Luma<u8>>().build();

    let qr_png = {
        use ::image::ImageEncoder;
        let mut png = Vec::new();
        let encoder = ::image::codecs::png::PngEncoder::new(&mut png);
        encoder
            .write_image(
                qr_image.as_raw().as_slice(),
                qr_image.width(),
                qr_image.height(),
                ::image::ColorType::L8,
            )
            .map_err(|e| AppError::Internal(format!("nén QR thất bại: {}", e)))?;
        png
    };
    let qr_dec = printpdf::image_crate::codecs::png::PngDecoder::new(std::io::Cursor::new(qr_png))
        .map_err(|e| AppError::Internal(format!("nhúng QR thất bại: {}", e)))?;
    let qr_image = Image::try_from(qr_dec)
        .map_err(|e| AppError::Internal(format!("nhúng QR thất bại: {}", e)))?;

    let qr_size = 30.0;
    qr_image.add_to_layer(
        layer.clone(),
        ImageTransform {
            translate_x: Some(Mm(PAGE_W - MARGIN - qr_size)),
            translate_y: Some(Mm(60.0)),
            dpi: Some(150.0),
            ..Default::default()
        },
    );

    layer.begin_text_section();
    layer.set_font(&font, 8.0);
    layer.set_text_cursor(Mm(PAGE_W - MARGIN - qr_size - 10.0), Mm(27.0));
    layer.write_text("Quét để xác thực", &font);
    layer.end_text_section();

    let mut out = Vec::new();
    doc.save(&mut BufWriter::new(Cursor::new(&mut out)))
        .map_err(|e| AppError::Internal(format!("lỗi tạo PDF: {}", e)))?;

    Ok(out)
}

fn center_x(text: &str, font_size: f64) -> Mm {
    let width_mm = text.chars().count() as f64 * font_size * 0.55 * 25.4 / 72.0;
    Mm((PAGE_W - width_mm) / 2.0)
}