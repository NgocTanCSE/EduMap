// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

use crate::common::auth::{authenticated_user, AuthUser};
use crate::common::error::AppError;
use crate::common::response::ApiResponse;
use crate::db::pool::DbPool;
use axum::body::to_bytes;
use axum::body::Body;
use axum::extract::{Extension, Path, State};
use axum::http::Request;
use axum::Json;

const MAX_BODY: usize = 10 * 1024 * 1024;
use chrono::Utc;
use hmac::{Hmac, Mac};
use once_cell::sync::Lazy;
use serde::Deserialize;
use serde_json::Value;
use sha2::Sha512;
use std::collections::BTreeMap;
use std::sync::atomic::{AtomicUsize, Ordering};

fn to_app_error(e: sqlx::Error) -> AppError {
    if let Some(db_err) = e.as_database_error() {
        if db_err.code().map_or(false, |c| c == "23505") {
            return AppError::Conflict("Dữ liệu đã tồn tại (trùng khoá duy nhất).".to_string());
        }
    }
    AppError::from(e)
}

static VNP_TMN_CODE: Lazy<String> = Lazy::new(|| env_var_or("VNP_TMN_CODE", ""));
static VNP_HASH_SECRET: Lazy<String> = Lazy::new(|| env_var_or("VNP_HASH_SECRET", ""));
static VNP_URL: Lazy<String> =
    Lazy::new(|| env_var_or("VNP_URL", "https://sandbox.vnpayment.vn/paymentv2/vpcpay.html"));
static VNP_RETURN_URL: Lazy<String> = Lazy::new(|| env_var_or("VNP_RETURN_URL", ""));

fn env_var_or(key: &str, default: &str) -> String {
    std::env::var(key).unwrap_or_else(|_| default.to_string())
}

#[derive(Deserialize)]
pub struct CreateCampaignForm {
    title: String,
    description: String,
    target_amount: String,
    start_date: Option<String>,
    end_date: Option<String>,
    longitude: Option<String>,
    latitude: Option<String>,
    images: Option<String>,
}

#[derive(Deserialize)]
struct PaymentUrlForm {
    amount: f64,
    bank_code: Option<String>,
    order_info: Option<String>,
    order_type: Option<String>,
}

#[derive(Deserialize)]
pub struct DonationForm {
    #[serde(alias = "campaignId")]
    campaign_id: String,
    amount: f64,
    #[serde(alias = "isAnonymous", default)]
    is_anonymous: Option<bool>,
    #[serde(alias = "transactionId", default)]
    transaction_id: Option<String>,
    #[serde(alias = "paymentMethod", default)]
    payment_method: Option<String>,
}

static TXN_SEQUENCE: AtomicUsize = AtomicUsize::new(0);

fn vnp_timestamp() -> String {
    Utc::now().format("%Y%m%d%H%M%S").to_string()
}

fn vnp_encode(s: &str) -> String {
    let mut out = String::with_capacity(s.len());
    for &b in s.as_bytes() {
        match b {
            b'A'..=b'Z' | b'a'..=b'z' | b'0'..=b'9' | b'-' | b'_' | b'.' | b'~' => {
                out.push(b as char);
            }
            b' ' => out.push('+'),
            _ => out.push_str(&format!("%{:02X}", b)),
        }
    }
    out
}

fn vnp_hmac(secret: &str, data: &str) -> Result<String, AppError> {
    let mut mac = Hmac::<Sha512>::new_from_slice(secret.as_bytes()).map_err(|_| {
        AppError::Internal("VNPay: không thể tạo HMAC (khoá bí mật không hợp lệ)".to_string())
    })?;
    mac.update(data.as_bytes());
    Ok(format!("{:x}", mac.finalize().into_bytes()))
}

fn vnpay_build_url(
    ip_addr: &str,
    amount: f64,
    bank_code: Option<String>,
    order_info: Option<String>,
    order_type: Option<String>,
    user_id: &str,
) -> Result<String, AppError> {
    let tmn_code = VNP_TMN_CODE.as_str();
    let secret = VNP_HASH_SECRET.as_str();
    if tmn_code.is_empty() || secret.is_empty() {
        return Err(AppError::Internal(
            "VNPay configuration is missing. Please set VNP_TMN_CODE and VNP_HASH_SECRET environment \
             variables."
                .to_string(),
        ));
    }
    let return_url = VNP_RETURN_URL.as_str();
    if return_url.is_empty() {
        return Err(AppError::Internal(
            "VNPay return URL is missing (set VNP_RETURN_URL).".to_string(),
        ));
    }

    let create_date = vnp_timestamp();
    let txn_ref = format!(
        "{}{:03}",
        create_date,
        TXN_SEQUENCE.fetch_add(1, Ordering::SeqCst) % 1000
    );

    let mut params = BTreeMap::new();
    params.insert("vnp_Version".to_string(), "2.1.0".to_string());
    params.insert("vnp_Command".to_string(), "pay".to_string());
    params.insert("vnp_TmnCode".to_string(), tmn_code.to_string());
    params.insert("vnp_Locale".to_string(), "vn".to_string());
    params.insert("vnp_CurrCode".to_string(), "VND".to_string());
    params.insert("vnp_TxnRef".to_string(), txn_ref);
    params.insert(
        "vnp_OrderInfo".to_string(),
        vnp_encode(&order_info.unwrap_or_else(|| format!("Donation_{}", user_id))),
    );
    params.insert(
        "vnp_OrderType".to_string(),
        vnp_encode(&order_type.unwrap_or_else(|| "donation".to_string())),
    );

    params.insert(
        "vnp_Amount".to_string(),
        format!("{:.0}", (amount * 100.0).round()),
    );
    params.insert("vnp_ReturnUrl".to_string(), vnp_encode(return_url));
    params.insert("vnp_IpAddr".to_string(), ip_addr.to_string());
    params.insert("vnp_CreateDate".to_string(), create_date.clone());
    if let Some(bank) = bank_code.filter(|b| !b.is_empty()) {
        params.insert("vnp_BankCode".to_string(), bank);
    }

    let sign_data = params
        .iter()
        .map(|(k, v)| format!("{}={}", k, v))
        .collect::<Vec<_>>()
        .join("&");
    let signature = vnp_hmac(secret, &sign_data)?;

    let mut final_params = params;
    final_params.insert("vnp_SecureHash".to_string(), signature);
    let query = final_params
        .iter()
        .map(|(k, v)| format!("{}={}", k, v))
        .collect::<Vec<_>>()
        .join("&");

    Ok(format!("{}?{}", VNP_URL.as_str(), query))
}

fn client_ip(req: &Request<Body>) -> String {
    if let Some(hdr) = req.headers().get("x-forwarded-for") {
        if let Ok(forwarded) = hdr.to_str() {
            return forwarded
                .split(',')
                .next()
                .map(|s| s.trim().to_string())
                .unwrap_or_else(|| "127.0.0.1".to_string());
        }
    }
    "127.0.0.1".to_string()
}

const DB_CAMPAIGNS: &str = r#"
    SELECT "id", "title", "description",
           CAST("target_amount" AS DOUBLE PRECISION) AS "target_amount",
           CAST("current_amount" AS DOUBLE PRECISION) AS "current_amount",
           "organizer_id", ST_AsText("location_point") AS "location_point",
           "address", "status", CAST("start_date" AS TEXT) AS "start_date",
           CAST("end_date" AS TEXT) AS "end_date",
           CAST("images" AS TEXT) AS "images",
           CAST("created_at" AS TEXT) AS "created_at",
           CAST("updated_at" AS TEXT) AS "updated_at"
    FROM "donation_campaigns"
    ORDER BY "created_at" DESC
"#;

const DB_CAMPAIGN_BY_ID: &str = r#"
    SELECT "id", "title", "description",
           CAST("target_amount" AS DOUBLE PRECISION) AS "target_amount",
           CAST("current_amount" AS DOUBLE PRECISION) AS "current_amount",
           "organizer_id", ST_AsText("location_point") AS "location_point",
           "address", "status", CAST("start_date" AS TEXT) AS "start_date",
           CAST("end_date" AS TEXT) AS "end_date",
           CAST("images" AS TEXT) AS "images",
           CAST("created_at" AS TEXT) AS "created_at",
           CAST("updated_at" AS TEXT) AS "updated_at"
    FROM "donation_campaigns"
    WHERE "id"::text = $1
"#;

const DB_DONORS: &str = r#"
    SELECT CAST("d"."id" AS TEXT) AS "id",
           CAST("d"."amount" AS TEXT) AS "amount",
           CAST("d"."created_at" AS TEXT) AS "created_at",
           CAST("u"."id" AS TEXT) AS "donor_id",
           "u"."full_name" AS "full_name",
           "u"."avatar_url" AS "avatar_url"
    FROM "donations" AS "d"
    JOIN "users" AS "u" ON "u"."id"::text = "d"."donor_id"::text
    WHERE "d"."campaign_id"::text = $1
      AND "d"."payment_status" IN ('confirmed', 'completed')
    ORDER BY "d"."created_at" DESC
"#;

const DB_INSERT_CAMPAIGN: &str = r#"
    INSERT INTO "donation_campaigns"
        ("title", "description", "target_amount", "current_amount", "status",
         "organizer_id", "location_point", "start_date", "end_date", "images",
         "created_at", "updated_at")
    VALUES ($1, $2, $3::numeric, 0, 'active', $4::uuid,
            ST_SetSRID(ST_MakePoint($5::double precision, $6::double precision), 4326)::geography,
            $7::timestamptz, $8::timestamptz, $9::jsonb, NOW(), NOW())
    RETURNING CAST("id" AS TEXT) AS "id"
"#;

const DB_LOCK_CAMPAIGN: &str = r#"
    SELECT "id", "status", "title", "target_amount", "current_amount"
    FROM "donation_campaigns"
    WHERE "id"::text = $1 FOR UPDATE
"#;

const DB_INSERT_DONATION: &str = r#"
    INSERT INTO "donations"
        ("campaign_id", "donor_id", "amount", "currency", "payment_method",
         "payment_status", "transaction_id", "is_anonymous")
    VALUES ($1::uuid,$2::uuid,$3::numeric,'VND',$4,$5,$6,$7)
"#;

const DB_PENDING_DONATION_BY_TXN: &str = r#"
    SELECT id::text AS id, campaign_id::text AS campaign_id,
           CAST(amount AS DOUBLE PRECISION) AS amount,
           payment_status, donor_id::text AS donor_id
    FROM donations
    WHERE transaction_id = $1
    LIMIT 1
"#;

const DB_CONFIRM_DONATION_BY_ID: &str = r#"
    UPDATE donations
    SET payment_status = $1
    WHERE id::text = $2 AND payment_status = 'pending'
    RETURNING campaign_id::text AS campaign_id,
              CAST(amount AS DOUBLE PRECISION) AS amount
"#;

const DB_CONFIRM_DONATION_BY_TXN: &str = r#"
    UPDATE donations
    SET payment_status = $1
    WHERE transaction_id = $2 AND payment_status = 'pending'
    RETURNING campaign_id::text AS campaign_id,
              CAST(amount AS DOUBLE PRECISION) AS amount
"#;

const DB_DONATION_BY_TXN: &str = r#"
    SELECT id::text AS id, campaign_id::text AS campaign_id,
           CAST(amount AS DOUBLE PRECISION) AS amount, payment_status
    FROM donations
    WHERE transaction_id = $1
    LIMIT 1
"#;

const DB_INCREMENT_AMOUNT: &str = r#"
    UPDATE "donation_campaigns"
    SET "current_amount" = "current_amount" + $1::numeric
    WHERE "id"::text = $2
"#;

const DB_UPDATED_CAMPAIGN: &str = r#"
    SELECT "id", "title",
           CAST("current_amount" AS DOUBLE PRECISION) AS "current_amount",
           CAST("target_amount" AS DOUBLE PRECISION) AS "target_amount"
    FROM "donation_campaigns"
    WHERE "id"::text = $1
"#;

fn campaign_to_json(row: &sqlx::postgres::PgRow) -> Value {
    serde_json::json!({
        "id": crate::db::opt_text(&row, "id").unwrap_or_default(),
        "title": crate::db::opt_text(&row, "title").unwrap_or_default(),
        "description": crate::db::opt_text(&row, "description").unwrap_or_default(),
        "target_amount": crate::db::opt_num(&row, "target_amount").map(|v| {
            serde_json::Number::from_f64(v).map(Value::Number).unwrap_or(Value::Null)
        }),
        "current_amount": crate::db::opt_num(&row, "current_amount").map(|v| {
            serde_json::Number::from_f64(v).map(Value::Number).unwrap_or(Value::Null)
        }),
        "organizer_id": crate::db::opt_text(&row, "organizer_id").unwrap_or_default(),
        "location_point": crate::db::opt_text(&row, "location_point"),
        "address": crate::db::opt_text(&row, "address").unwrap_or_default(),
        "status": crate::db::opt_text(&row, "status").unwrap_or_else(|| "active".to_string()),
        "start_date": crate::db::opt_text(&row, "start_date"),
        "end_date": crate::db::opt_text(&row, "end_date"),
        "images": crate::db::opt_text(&row, "images").map(Value::String).unwrap_or(Value::Null),
        "created_at": crate::db::opt_text(&row, "created_at").unwrap_or_default(),
        "updated_at": crate::db::opt_text(&row, "updated_at").unwrap_or_default(),
    })
}

fn donor_to_json(row: &sqlx::postgres::PgRow) -> Value {
    serde_json::json!({
        "id": crate::db::opt_text(&row, "id").unwrap_or_default(),
        "amount": crate::db::opt_text(&row, "amount")
            .unwrap_or_else(|| "0".to_string()),
        "created_at": crate::db::opt_text(&row, "created_at").unwrap_or_default(),
        "donor": serde_json::json!({
            "id": crate::db::opt_text(&row, "donor_id").unwrap_or_default(),
            "fullName": crate::db::opt_text(&row, "full_name").unwrap_or_default(),
            "avatarUrl": crate::db::opt_text(&row, "avatar_url").unwrap_or_default(),
        }),
    })
}

pub async fn get_campaigns(State(pool): State<DbPool>) -> Result<Json<ApiResponse<Value>>, AppError> {
    let rows = crate::db::query(DB_CAMPAIGNS)
        .fetch_all(pool.db())
        .await
        .map_err(AppError::from)?;
    let campaigns: Vec<Value> = rows.into_iter().map(|r| campaign_to_json(&r)).collect();
    Ok(Json(ApiResponse::ok(Value::Array(campaigns))))
}

pub async fn get_campaign_by_id(
    State(pool): State<DbPool>,
    Path(id): Path<String>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let row = crate::db::query(DB_CAMPAIGN_BY_ID)
        .bind(&id)
        .fetch_optional(pool.db())
        .await
        .map_err(AppError::from)?;
    let campaign = match row {
        Some(row) => campaign_to_json(&row),
        None => return Ok(Json(ApiResponse::ok(Value::Null))),
    };
    Ok(Json(ApiResponse::ok(campaign)))
}

pub async fn get_donors_by_campaign_id(
    State(pool): State<DbPool>,
    Path(id): Path<String>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let rows = crate::db::query(DB_DONORS)
        .bind(&id)
        .fetch_all(pool.db())
        .await
        .map_err(AppError::from)?;
    let donors: Vec<Value> = rows.into_iter().map(|r| donor_to_json(&r)).collect();
    Ok(Json(ApiResponse::ok(Value::Array(donors))))
}

pub async fn create_campaign(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Json(form): Json<CreateCampaignForm>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let user = authenticated_user(user)?;

    let inserted = crate::db::query(DB_INSERT_CAMPAIGN)
        .bind(&form.title)
        .bind(&form.description)
        .bind(&form.target_amount)
        .bind(&user.id)
        .bind(form.longitude.as_deref().and_then(|v| v.parse::<f64>().ok()))
        .bind(form.latitude.as_deref().and_then(|v| v.parse::<f64>().ok()))
        .bind(form.start_date.as_deref())
        .bind(form.end_date.as_deref())
        .bind(form.images.as_deref())
        .fetch_one(pool.db())
        .await
        .map_err(to_app_error)?;

    let id = crate::db::text(&inserted, "id");
    let row = crate::db::query(DB_CAMPAIGN_BY_ID)
        .bind(&id)
        .fetch_one(pool.db())
        .await
        .map_err(AppError::from)?;

    Ok(Json(ApiResponse::ok(campaign_to_json(&row))))
}

#[axum::debug_handler]
pub async fn create_payment_url(
    user: Option<Extension<AuthUser>>,
    req: Request<Body>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let user = authenticated_user(user)?;

    let client = client_ip(&req);

    let body = to_bytes(req.into_body(), MAX_BODY).await.map_err(AppError::from)?;
    let form = serde_json::from_slice::<PaymentUrlForm>(body.as_ref())
        .map_err(|e| AppError::BadRequest(format!("dữ liệu không hợp lệ: {}", e)))?;

    if !(form.amount > 0.0) {
        return Err(AppError::BadRequest("Số tiền phải lớn hơn 0".to_string()));
    }

    let url = vnpay_build_url(
        &client,
        form.amount,
        form.bank_code,
        form.order_info,
        form.order_type,
        &user.id,
    )?;

    Ok(Json(ApiResponse::ok(serde_json::json!({ "paymentUrl": url }))))
}

pub async fn process_donation(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Json(form): Json<DonationForm>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let user = authenticated_user(user)?;

    if !(form.amount > 0.0) {
        return Err(AppError::BadRequest("Số tiền quyên góp phải lớn hơn 0".to_string()));
    }

    let donor_id = if form.is_anonymous.unwrap_or(false) {
        None
    } else {
        Some(user.id.clone())
    };

    let transaction_id = form.transaction_id.unwrap_or_else(|| {
        format!(
            "TXN-{}-{:04}",
            Utc::now().timestamp_millis(),
            TXN_SEQUENCE.fetch_add(1, Ordering::SeqCst) % 10000
        )
    });

    let mut tx = match pool.db().begin().await {
        Ok(tx) => tx,
        Err(e) => return Err(AppError::from(e)),
    };

    let campaign = crate::db::query(DB_LOCK_CAMPAIGN)
        .bind(&form.campaign_id)
        .fetch_optional(&mut *tx)
        .await
        .map_err(AppError::from)?;

    if campaign.is_none() {
        let _ = tx.rollback().await;
        return Err(AppError::NotFound("Chiến dịch quyên góp không tồn tại".to_string()));
    }
    let campaign = campaign.unwrap();
    let status = crate::db::opt_text(&campaign, "status");
    if status.as_deref() != Some("active") {
        let _ = tx.rollback().await;
        return Err(AppError::BadRequest(
            "Chiến dịch này đã đóng hoặc đã kết thúc!".to_string(),
        ));
    }

    let amount_text = format!("{:.2}", form.amount);

    // A donation is recorded as a *pending commitment* until a payment is
    // verified. It is only marked confirmed by the VNPay return handler (HMAC +
    // response code + amount checked against the pending row) or by an admin
    // confirming an offline transfer. The campaign total is deliberately NOT
    // incremented here, so an unverified "I donated" click cannot inflate a
    // campaign's progress.
    crate::db::query(DB_INSERT_DONATION)
        .bind(&form.campaign_id)
        .bind(donor_id.as_deref())
        .bind(&amount_text)
        .bind(form.payment_method.as_deref().unwrap_or("bank_transfer"))
        .bind("pending")
        .bind(&transaction_id)
        .bind(form.is_anonymous.unwrap_or(false))
        .execute(&mut *tx)
        .await
        .map_err(to_app_error)?;

    tx.commit().await.map_err(AppError::from)?;

    let receipt_tail: String = {
        let cleaned: String = transaction_id
            .chars()
            .filter(|c| c.is_ascii_alphanumeric())
            .collect();
        let len = cleaned.len();
        let start = len.saturating_sub(8);
        cleaned[start..].to_uppercase()
    };
    let receipt_code = format!("EDU-{}", receipt_tail);

    fn to_number(v: Option<f64>) -> Value {
        v.and_then(|x| serde_json::Number::from_f64(x).map(Value::Number))
            .unwrap_or(Value::Null)
    }

    let response = serde_json::json!({
        "status": "pending",
        "payment_status": "pending",
        "message": "Đã ghi nhận cam kết quyên góp. Khoản đóng góp sẽ được cộng vào chiến dịch sau khi thanh toán được xác nhận.",
        "transaction_id": transaction_id,
        "receipt_code": receipt_code,
        "amount": to_number(Some(form.amount)),
        "campaign": serde_json::json!({
            "id": crate::db::opt_text(&campaign, "id").unwrap_or_default(),
            "title": crate::db::opt_text(&campaign, "title").unwrap_or_default(),
            "current_amount": to_number(crate::db::opt_num(&campaign, "current_amount")),
            "target_amount": to_number(crate::db::opt_num(&campaign, "target_amount")),
        }),
    });

    Ok(Json(ApiResponse::ok(response)))
}

/// Grant a pending donation (and its campaign total) once a payment is proven.
/// Idempotent: a row that is no longer `pending` is left untouched.
async fn confirm_pending_donation(
    pool: &DbPool,
    donation_id: &str,
    status_value: &str,
) -> Result<Option<Value>, AppError> {
    let mut tx = match pool.db().begin().await {
        Ok(tx) => tx,
        Err(e) => return Err(AppError::from(e)),
    };
    let confirmed = crate::db::query(DB_CONFIRM_DONATION_BY_ID)
        .bind(status_value)
        .bind(donation_id)
        .fetch_optional(&mut *tx)
        .await
        .map_err(to_app_error)?;

    let confirmed = match confirmed {
        Some(row) => row,
        None => {
            let _ = tx.rollback().await;
            return Ok(None);
        }
    };

    let campaign_id = crate::db::opt_text(&confirmed, "campaign_id").unwrap_or_default();
    let amount = crate::db::opt_num(&confirmed, "amount").unwrap_or(0.0);
    crate::db::query(DB_INCREMENT_AMOUNT)
        .bind(format!("{:.2}", amount))
        .bind(&campaign_id)
        .execute(&mut *tx)
        .await
        .map_err(to_app_error)?;
    let updated = crate::db::query(DB_UPDATED_CAMPAIGN)
        .bind(&campaign_id)
        .fetch_one(&mut *tx)
        .await
        .map_err(to_app_error)?;
    tx.commit().await.map_err(AppError::from)?;

    Ok(Some(serde_json::json!({
        "donation_id": donation_id,
        "payment_status": status_value,
        "campaign_id": campaign_id,
        "campaign": {
            "id": crate::db::opt_text(&updated, "id").unwrap_or_default(),
            "title": crate::db::opt_text(&updated, "title").unwrap_or_default(),
            "current_amount": crate::db::opt_num(&updated, "current_amount"),
            "target_amount": crate::db::opt_num(&updated, "target_amount"),
        },
    })))
}

/// Confirm one pending donation selected by its transaction id (offline/bank
/// transfers). Same atomic inc + idempotency as the id-keyed path.
async fn confirm_pending_by_transaction(
    pool: &DbPool,
    transaction_id: &str,
) -> Result<Option<Value>, AppError> {
    let mut tx = match pool.db().begin().await {
        Ok(tx) => tx,
        Err(e) => return Err(AppError::from(e)),
    };
    let confirmed = crate::db::query(DB_CONFIRM_DONATION_BY_TXN)
        .bind("confirmed")
        .bind(transaction_id)
        .fetch_optional(&mut *tx)
        .await
        .map_err(to_app_error)?;

    let confirmed = match confirmed {
        Some(row) => row,
        None => {
            let _ = tx.rollback().await;
            return Ok(None);
        }
    };
    let campaign_id = crate::db::opt_text(&confirmed, "campaign_id").unwrap_or_default();
    let amount = crate::db::opt_num(&confirmed, "amount").unwrap_or(0.0);
    crate::db::query(DB_INCREMENT_AMOUNT)
        .bind(format!("{:.2}", amount))
        .bind(&campaign_id)
        .execute(&mut *tx)
        .await
        .map_err(to_app_error)?;
    let updated = crate::db::query(DB_UPDATED_CAMPAIGN)
        .bind(&campaign_id)
        .fetch_one(&mut *tx)
        .await
        .map_err(to_app_error)?;
    tx.commit().await.map_err(AppError::from)?;

    Ok(Some(serde_json::json!({
        "transaction_id": transaction_id,
        "payment_status": "confirmed",
        "campaign_id": campaign_id,
        "campaign": {
            "id": crate::db::opt_text(&updated, "id").unwrap_or_default(),
            "title": crate::db::opt_text(&updated, "title").unwrap_or_default(),
            "current_amount": crate::db::opt_num(&updated, "current_amount"),
            "target_amount": crate::db::opt_num(&updated, "target_amount"),
        },
    })))
}

/// VNPay redirect/IPN target. Verifies the HMAC signature, the response code and
/// that the paid amount equals the pending commitment, then confirms it.
pub async fn vnpay_return(
    State(pool): State<DbPool>,
    req: Request<Body>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let query = req.uri().query().unwrap_or("");
    let mut params: BTreeMap<String, String> = BTreeMap::new();
    for pair in query.split('&') {
        let mut parts = pair.splitn(2, '=');
        let key = decode_component(parts.next().unwrap_or(""));
        let value = decode_component(parts.next().unwrap_or(""));
        if !key.is_empty() {
            params.insert(key, value);
        }
    }

    let received_hash = params
        .get("vnp_SecureHash")
        .cloned()
        .unwrap_or_default()
        .to_lowercase();
    if received_hash.is_empty() {
        return Err(AppError::BadRequest("Thiếu chữ ký VNPay.".to_string()));
    }

    let signed: Vec<(String, String)> = params
        .iter()
        .filter(|(k, _)| k.as_str() != "vnp_SecureHash" && k.as_str() != "vnp_SecureHashType")
        .map(|(k, v)| (k.clone(), v.clone()))
        .collect();
    let sign_data = signed
        .iter()
        .map(|(k, v)| format!("{}={}", k, vnp_encode(v)))
        .collect::<Vec<_>>()
        .join("&");
    let expected = vnp_hmac(VNP_HASH_SECRET.as_str(), &sign_data)?;
    if !constant_time_eq_hex(&expected, &received_hash) {
        return Err(AppError::BadRequest("Chữ ký VNPay không hợp lệ.".to_string()));
    }

    let response_code = params.get("vnp_ResponseCode").cloned().unwrap_or_default();
    let transaction_status = params.get("vnp_TransactionStatus").cloned().unwrap_or_default();
    let txn_ref = params.get("vnp_TxnRef").cloned().unwrap_or_default();
    let paid_amount: f64 = params
        .get("vnp_Amount")
        .and_then(|v| v.parse::<f64>().ok())
        .map(|v| v / 100.0)
        .unwrap_or(0.0);

    if txn_ref.is_empty() {
        return Err(AppError::BadRequest("Thiếu mã giao dịch VNPay.".to_string()));
    }

    if response_code != "00" || (!transaction_status.is_empty() && transaction_status != "00") {
        return Ok(Json(ApiResponse::ok(serde_json::json!({
            "transaction_id": txn_ref,
            "payment_status": "failed",
            "message": "Thanh toán không thành công hoặc đã bị huỷ.",
        }))));
    }

    let pending = crate::db::query(DB_PENDING_DONATION_BY_TXN)
        .bind(&txn_ref)
        .fetch_optional(pool.db())
        .await
        .map_err(AppError::from)?;
    let pending = match pending {
        Some(row) => row,
        None => {
            return Err(AppError::NotFound(
                "Không tìm thấy khoản cam kết cho giao dịch này.".to_string(),
            ))
        }
    };
    let expected_amount = crate::db::opt_num(&pending, "amount").unwrap_or(0.0);
    if (expected_amount - paid_amount).abs() > 1.0 {
        return Err(AppError::BadRequest(
            "Số tiền thanh toán không khớp với khoản cam kết.".to_string(),
        ));
    }

    match confirm_pending_donation(&pool, &pending_id(&pending), "confirmed").await? {
        Some(result) => Ok(Json(ApiResponse::ok(result))),
        None => Ok(Json(ApiResponse::ok(serde_json::json!({
            "transaction_id": txn_ref,
            "payment_status": "already_processed",
            "message": "Giao dịch đã được xử lý trước đó.",
        })))),
    }
}

/// Admin confirmation for offline/bank transfers that never hit the VNPay
/// callback (cash, direct bank transfer). Idempotent.
pub async fn admin_confirm_donation(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Path(transaction_id): Path<String>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let user = authenticated_user(user)?;
    crate::common::auth::ensure_admin(&user)?;

    match confirm_pending_by_transaction(&pool, &transaction_id).await? {
        Some(result) => Ok(Json(ApiResponse::ok(result))),
        None => {
            let existing = crate::db::query(DB_DONATION_BY_TXN)
                .bind(&transaction_id)
                .fetch_optional(pool.db())
                .await
                .map_err(AppError::from)?;
            match existing {
                Some(row) => Ok(Json(ApiResponse::ok(serde_json::json!({
                    "transaction_id": transaction_id,
                    "payment_status": crate::db::opt_text(&row, "payment_status").unwrap_or_default(),
                    "message": "Khoản đóng góp không còn ở trạng thái chờ; không thay đổi.",
                })))),
                None => Err(AppError::NotFound(
                    "Không tìm thấy khoản đóng góp với mã giao dịch này.".to_string(),
                )),
            }
        }
    }
}

fn pending_id(row: &sqlx::postgres::PgRow) -> String {
    crate::db::opt_text(row, "id").unwrap_or_default()
}

/// Constant-time comparison of two lowercase hex strings.
fn constant_time_eq_hex(a: &str, b: &str) -> bool {
    let a = a.as_bytes();
    let b = b.as_bytes();
    if a.len() != b.len() {
        return false;
    }
    let mut diff = 0u8;
    for (x, y) in a.iter().zip(b.iter()) {
        diff |= x ^ y;
    }
    diff == 0
}

/// Decode `%XX` and `+` from a query-string component.
fn decode_component(raw: &str) -> String {
    let bytes = raw.as_bytes();
    let mut out: Vec<u8> = Vec::with_capacity(bytes.len());
    let mut i = 0;
    while i < bytes.len() {
        match bytes[i] {
            b'+' => {
                out.push(b' ');
                i += 1;
            }
            b'%' if i + 2 < bytes.len() => {
                let hex = std::str::from_utf8(&bytes[i + 1..i + 3]).unwrap_or("");
                if let Ok(value) = u8::from_str_radix(hex, 16) {
                    out.push(value);
                    i += 3;
                } else {
                    out.push(bytes[i]);
                    i += 1;
                }
            }
            other => {
                out.push(other);
                i += 1;
            }
        }
    }
    String::from_utf8_lossy(&out).to_string()
}
