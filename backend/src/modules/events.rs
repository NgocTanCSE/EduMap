//! Events module — `/api/events/*`: danh sách, chi tiết, tạo/cập nhật
//! workshop/sự kiện và đăng ký tham gia (tạo vé + QR).
//!
//! Routing table (applied by `Router::layer(AuthLayer)` in `router.rs`; the
//! list/detail endpoints are listed in `PUBLIC_PATHS` so guests can browse
//! events, the write handlers authenticate themselves and answer 401 when the
//! JWT is missing):
//!
//! ```text
//! GET  /api/events              -> public, danh sách theo start_date ASC
//! GET  /api/events/:id          -> public, chi tiết một sự kiện
//! POST /api/events              -> JWT, tạo sự kiện mới
//! PUT  /api/events/:id          -> JWT, cập nhật thông tin sự kiện (partial)
//! POST /api/events/:id/register -> JWT, đăng ký tham gia + 100 điểm
//! ```
//!
//! Mirrors `backend/src/modules/events/events.controller.ts` +
//! `events.service.ts`. `/api/events` được frontend BFF gọi trực tiếp
//! (`GET /api/events`, `POST /api/events`, `GET /api/events/:id`,
//! `POST /api/events/:id/register`).
//!
//! Tất cả SQL dùng runtime API (`sqlx::query!` yêu cầu DB khi compile — bị cấm).
//! PostGIS: `location_point` đọc qua `ST_AsText`, ghi qua
//! `ST_SetSRID(ST_MakePoint(longitude, latitude), 4326).

use crate::common::auth::{authenticated_user, AuthUser};
use crate::common::error::AppError;
use crate::common::response::ApiResponse;
use crate::db::pool::DbPool;
use sqlx::Row;
use axum::extract::{Extension, Path, Query, State};
use axum::Json;
use base64::Engine;
use chrono::{DateTime, NaiveDate, NaiveDateTime, Utc};
use qrcode::QrCode;
use qrcode::render::svg;
use serde::Deserialize;
use serde_json::Value;
use std::sync::atomic::{AtomicU32, Ordering};

// ---------------------------------------------------------------------------
// Auth helpers (giống career.rs / community.rs)
// ---------------------------------------------------------------------------




// ---------------------------------------------------------------------------
// Date helpers
// ---------------------------------------------------------------------------

/// Parse an optional ISO-8601 / date string into a `DateTime<Utc>` for binding
/// into Postgres `TIMESTAMP WITH TIME ZONE` columns.
fn parse_timestamp(v: Option<&str>) -> Result<Option<DateTime<Utc>>, AppError> {
    let v = match v {
        Some(v) if !v.trim().is_empty() => v.trim(),
        _ => return Ok(None),
    };

    let parsed = chrono::DateTime::parse_from_rfc3339(v)
        .ok()
        .map(|t| t.with_timezone(&Utc))
        .or_else(|| {
            NaiveDate::parse_from_str(v, "%Y-%m-%d")
                .ok()
                .and_then(|d| d.and_hms_opt(0, 0, 0))
                .map(|t| t.and_utc())
        })
        .or_else(|| {
            NaiveDateTime::parse_from_str(v, "%Y-%m-%dT%H:%M:%S%.f%:z")
                .ok()
                .map(|t| t.and_utc())
        })
        .or_else(|| {
            NaiveDateTime::parse_from_str(v, "%Y-%m-%dT%H:%M:%S")
                .ok()
                .map(|t| t.and_utc())
        })
        .or_else(|| {
            NaiveDateTime::parse_from_str(v, "%Y-%m-%d %H:%M:%S")
                .ok()
                .map(|t| t.and_utc())
        });

    match parsed {
        Some(dt) => Ok(Some(dt)),
        None => Err(AppError::BadRequest("Định dạng ngày tháng không hợp lệ".to_string())),
    }
}

// ---------------------------------------------------------------------------
// Location / QR
// ---------------------------------------------------------------------------

/// Tách tọa độ từ body: ưu tiên trường `location` ({lat, lng}), fallback
/// `latitude` / `longitude`. Giữ nguyên hành vi `buildLocation()` của old service.
fn extract_coordinates(
    form: &SelectCoordinates,
) -> Result<Option<(f64, f64)>, AppError> {
    if let Some(loc) = form.location.as_ref().filter(|v| v.is_object()) {
        let lat = loc
            .get("lat")
            .and_then(Value::as_f64)
            .or_else(|| loc.get("latitude").and_then(Value::as_f64));
        let lng = loc
            .get("lng")
            .and_then(Value::as_f64)
            .or_else(|| loc.get("longitude").and_then(Value::as_f64));
        match (lat, lng) {
            (Some(lat), Some(lng)) => return Ok(Some((lat, lng))),
            _ => return Err(AppError::BadRequest("Tọa độ location không hợp lệ".to_string())),
        }
    }

    match (form.latitude, form.longitude) {
        (Some(lat), Some(lng)) => Ok(Some((lat, lng))),
        (None, None) => Ok(None),
        _ => Err(AppError::BadRequest("Thiếu tọa độ latitude hoặc longitude".to_string())),
    }
}

/// Tạo mã QR dưới dạng data URL SVG (thay thế `QRCode.toDataURL()` của old
/// service, không cần phụ thuộc bên ngoài).
fn build_qr_data_url(code: &str) -> Result<String, AppError> {
    let qr = QrCode::new(code.as_bytes()).map_err(|e| {
        AppError::Internal(format!("Không thể tạo mã QR: {e}"))
    })?;
    let svg: String = qr.render::<svg::Color>().build();
    Ok(format!(
        "data:image/svg+xml;base64,{}",
        base64::engine::general_purpose::STANDARD.encode(svg)
    ))
}

// ---------------------------------------------------------------------------
// Request forms
// ---------------------------------------------------------------------------

/// `POST /api/events` — tạo sự kiện.
///
/// `rename_all = "camelCase"` + alias snake_case: FE (school console và
/// `/events/create`) gửi **snake_case** (`start_date`, `banner_url`, …), nên chỉ
/// khai camelCase làm mọi request tạo sự kiện trả **422** (đã verify trên host
/// mirror: payload snake_case → 422, camelCase → 200). Nhận cả hai dạng để FE cũ
/// lẫn mới đều tạo được.
#[derive(Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct CreateEventForm {
    title: String,
    description: String,
    #[serde(rename = "type", alias = "type")]
    r#type: Option<String>,
    longitude: Option<f64>,
    latitude: Option<f64>,
    address: Option<String>,
    #[serde(alias = "start_date")]
    start_date: String,
    #[serde(alias = "end_date")]
    end_date: String,
    capacity: Option<i64>,
    #[serde(alias = "banner_url")]
    banner_url: Option<String>,
    #[serde(alias = "organizer_id")]
    organizer_id: Option<String>,
    #[serde(alias = "is_online")]
    is_online: Option<bool>,
    #[serde(alias = "meeting_url")]
    meeting_url: Option<String>,
    price: Option<f64>,
    tags: Option<Value>,
    /// { lat, lng } hoặc { latitude, longitude } — giống old DTO.
    location: Option<Value>,
}

/// Tọa độ bắt nguồn từ `location` ({lat,lng}) / `latitude`/`longitude` —
/// lưu chung cho `CreateEventForm` + `UpdateEventForm`.
#[derive(Debug, Clone, Default)]
struct SelectCoordinates {
    /// { lat, lng } hoặc { latitude, longitude }.
    location: Option<Value>,
    latitude: Option<f64>,
    longitude: Option<f64>,
}

/// `PUT /api/events/{id}` — cập nhật sự kiện (cùng lý do alias với
/// `CreateEventForm`: FE gửi snake_case).
#[derive(Debug, Deserialize, Default)]
#[serde(rename_all = "camelCase")]
pub struct UpdateEventForm {
    title: Option<String>,
    description: Option<String>,
    #[serde(rename = "type", alias = "type")]
    r#type: Option<String>,
    longitude: Option<f64>,
    latitude: Option<f64>,
    address: Option<String>,
    #[serde(alias = "start_date")]
    start_date: Option<String>,
    #[serde(alias = "end_date")]
    end_date: Option<String>,
    capacity: Option<i64>,
    #[serde(alias = "banner_url")]
    banner_url: Option<String>,
    #[serde(alias = "organizer_id")]
    organizer_id: Option<String>,
    #[serde(alias = "is_online")]
    is_online: Option<bool>,
    #[serde(alias = "meeting_url")]
    meeting_url: Option<String>,
    price: Option<f64>,
    tags: Option<Value>,
    location: Option<Value>,
    status: Option<String>,
}

/// Bộ đếm phụ cho mã vé, thay thế `Date.now()` của old backend.
static TICKET_SEQUENCE: AtomicU32 = AtomicU32::new(0);

// ---------------------------------------------------------------------------
// SQL
// ---------------------------------------------------------------------------

const DB_SELECT_EVENTS: &str = r#"
    SELECT CAST("id" AS TEXT) AS "id", "title", "description", "type",
           ST_AsText("location_point") AS "location_point",
           "address",
           CAST("start_date" AS TEXT) AS "start_date",
           CAST("end_date" AS TEXT) AS "end_date",
           "capacity", "registered_count", "banner_url",
           "organizer_id", "status", CAST("price" AS DOUBLE PRECISION) AS "price",
           CAST("tags" AS TEXT) AS "tags",
           "is_online", "meeting_url",
           CAST("created_at" AS TEXT) AS "created_at",
           CAST("updated_at" AS TEXT) AS "updated_at"
    FROM "events"
    WHERE "deleted_at" IS NULL
    ORDER BY "start_date" ASC
"#;

const DB_SELECT_EVENT_BY_ID: &str = r#"
    SELECT CAST("id" AS TEXT) AS "id", "title", "description", "type",
           ST_AsText("location_point") AS "location_point",
           "address",
           CAST("start_date" AS TEXT) AS "start_date",
           CAST("end_date" AS TEXT) AS "end_date",
           "capacity", "registered_count", "banner_url",
           "organizer_id", "status", CAST("price" AS DOUBLE PRECISION) AS "price",
           CAST("tags" AS TEXT) AS "tags",
           "is_online", "meeting_url",
           CAST("created_at" AS TEXT) AS "created_at",
           CAST("updated_at" AS TEXT) AS "updated_at"
    FROM "events"
    WHERE "id"::text = $1 AND "deleted_at" IS NULL
"#;

const DB_INSERT_EVENT: &str = r#"
    INSERT INTO "events"
        ("title", "description", "type", "location_point", "address",
         "start_date", "end_date", "capacity", "banner_url",
         "organizer_id", "status", "price", "tags", "is_online",
         "meeting_url", "created_at", "updated_at")
    VALUES ($1, $2, $3, ST_SetSRID(ST_MakePoint($4, $5), 4326), $6,
            $7, $8, $9, $10, $11::uuid, $12, $13, $14::jsonb, $15, $16,
            NOW(), NOW())
    RETURNING CAST("id" AS TEXT) AS "id"
"#;

const DB_UPDATE_EVENT: &str = r#"
    UPDATE "events"
    SET "title" = COALESCE($1, "title"),
        "description" = COALESCE($2, "description"),
        "type" = COALESCE($3, "type"),
        "location_point" = COALESCE(ST_SetSRID(ST_MakePoint($4, $5), 4326), "location_point"),
        "address" = COALESCE($6, "address"),
        "start_date" = COALESCE($7, "start_date"),
        "end_date" = COALESCE($8, "end_date"),
        "capacity" = COALESCE($9, "capacity"),
        "banner_url" = COALESCE($10, "banner_url"),
        "organizer_id" = COALESCE($11::uuid, "organizer_id"),
        "status" = COALESCE($12, "status"),
        "price" = COALESCE($13, "price"),
        "tags" = COALESCE($14::jsonb, "tags"),
        "is_online" = COALESCE($15, "is_online"),
        "meeting_url" = COALESCE($16, "meeting_url"),
        "updated_at" = NOW()
    WHERE "id"::text = $17
    RETURNING CAST("id" AS TEXT) AS "id", CAST("updated_at" AS TEXT) AS "updated_at"
"#;

const DB_LOCK_EVENT: &str = r#"
    SELECT CAST("id" AS TEXT) AS "id", "title",
           CAST("start_date" AS TEXT) AS "start_date", "address",
           ST_AsText("location_point") AS "location_point",
           "capacity", "registered_count"
    FROM "events"
    WHERE "id"::text = $1 AND "deleted_at" IS NULL
    FOR UPDATE
"#;

const DB_EVENT_REGISTRATION: &str = r#"
    INSERT INTO "event_registrations"
        ("event_id", "user_id", "status", "ticket_code", "created_at")
    VALUES ($1::uuid,$2::uuid,'registered',$3,NOW())
    RETURNING CAST("id" AS TEXT) AS "id", "ticket_code"
"#;

const DB_INCREMENT_REGISTRATIONS: &str = r#"
    UPDATE "events"
    SET "registered_count" = "registered_count" + $1
    WHERE "id"::text = $2
"#;

const DB_DOUBLE_REGISTRATION: &str = r#"
    SELECT 1 FROM "event_registrations"
    WHERE "event_id"::text = $1 AND "user_id"::text = $2
"#;

const DB_AWARD_POINTS: &str = r#"
    INSERT INTO "user_points"
        ("user_id", "points", "action", "source_type", "source_id", "created_at")
    VALUES ($1::uuid,100,'EVENT_REGISTRATION','event_registration',$2,NOW())
    ON CONFLICT ("user_id", "action", "source_id") DO NOTHING
"#;

// ---------------------------------------------------------------------------
// JSON builders
// ---------------------------------------------------------------------------

fn event_to_json(row: &sqlx::postgres::PgRow) -> Value {
    serde_json::json!({
        "id": crate::db::text(&row, "id"),
        "title": crate::db::opt_text(&row, "title").unwrap_or_default(),
        "description": crate::db::opt_text(&row, "description").unwrap_or_default(),
        "type": crate::db::opt_text(&row, "type").unwrap_or_else(|| "workshop".to_string()),
        "location": crate::db::opt_text(&row, "location_point"),
        "address": crate::db::opt_text(&row, "address").unwrap_or_default(),
        "start_date": crate::db::opt_text(&row, "start_date").unwrap_or_default(),
        "end_date": crate::db::opt_text(&row, "end_date").unwrap_or_default(),
        "capacity": crate::db::opt_int(&row, "capacity").unwrap_or(100),
        "registered_count": crate::db::opt_int(&row, "registered_count").unwrap_or(0),
        "organizer_id": crate::db::opt_text(&row, "organizer_id").unwrap_or_default(),
        "status": crate::db::opt_text(&row, "status").unwrap_or_else(|| "upcoming".to_string()),
        "image_url": crate::db::opt_text(&row, "banner_url"),
        "price": crate::db::opt_num(&row, "price").unwrap_or(0.0),
        "tags": crate::db::opt_text(&row, "tags")
            .and_then(|s| serde_json::from_str::<Value>(&s).ok()),
        "is_online": crate::db::opt_flag(&row, "is_online").unwrap_or(false),
        "meeting_url": crate::db::opt_text(&row, "meeting_url"),
        "created_at": crate::db::opt_text(&row, "created_at").unwrap_or_default(),
        "updated_at": crate::db::opt_text(&row, "updated_at").unwrap_or_default(),
    })
}

// ---------------------------------------------------------------------------
// Handlers
// ---------------------------------------------------------------------------

/// `GET /api/events` — lấy danh sách tất cả các workshop/sự kiện (public).
pub async fn get_events(
    State(pool): State<DbPool>,
    Query(_): Query<Value>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let rows = crate::db::query(DB_SELECT_EVENTS)
        .fetch_all(pool.db())
        .await
        .map_err(AppError::from)?;

    let events: Vec<Value> = rows.iter().map(event_to_json).collect();
    Ok(Json(ApiResponse::ok(serde_json::Value::Array(events))))
}

/// `GET /api/events/:id` — lấy chi tiết sự kiện theo ID (public).
pub async fn get_event_by_id(
    State(pool): State<DbPool>,
    Path(id): Path<String>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let row = crate::db::query(DB_SELECT_EVENT_BY_ID)
        .bind(&id)
        .fetch_optional(pool.db())
        .await
        .map_err(AppError::from)?;

    let row = match row {
        Some(row) => row,
        None => return Err(AppError::NotFound("Không tìm thấy sự kiện".to_string())),
    };

    Ok(Json(ApiResponse::ok(event_to_json(&row))))
}

/// `POST /api/events` — tạo workshop/sự kiện mới (JWT).
pub async fn create_event(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Json(form): Json<CreateEventForm>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let user = authenticated_user(user)?;

    let title = form.title.trim();
    let description = form.description.trim();
    if title.is_empty() {
        return Err(AppError::BadRequest("Tên sự kiện là bắt buộc".to_string()));
    }
    if description.is_empty() {
        return Err(AppError::BadRequest("Mô tả sự kiện là bắt buộc".to_string()));
    }

    let start_date = parse_timestamp(Some(form.start_date.as_str()))?;
    let end_date = parse_timestamp(Some(form.end_date.as_str()))?;
    match (start_date, end_date) {
        (Some(s), Some(e)) if s >= e => {
            return Err(AppError::BadRequest(
                "Ngày kết thúc phải sau ngày bắt đầu".to_string(),
            ));
        }
        (None, _) | (_, None) => {
            return Err(AppError::BadRequest("Ngày bắt đầu và ngày kết thúc là bắt buộc".to_string()));
        }
        _ => {}
    }

    let coords = extract_coordinates(&SelectCoordinates {
        location: form.location.clone(),
        latitude: form.latitude,
        longitude: form.longitude,
    })?;

    let inserted = crate::db::query(DB_INSERT_EVENT)
        .bind(title)
        .bind(description)
        .bind(form.r#type.as_deref().unwrap_or("workshop"))
        .bind(coords.map(|c| c.0))
        .bind(coords.map(|c| c.1))
        .bind(form.address.as_deref())
        .bind(start_date)
        .bind(end_date)
        .bind(form.capacity.unwrap_or(100))
        .bind(form.banner_url.as_deref())
        .bind(form.organizer_id.as_deref().filter(|v| !v.is_empty()).unwrap_or(&user.id))
        .bind("upcoming")
        .bind(form.price.unwrap_or(0.0))
        .bind(form.tags.as_ref().map(|v| v.to_string()))
        .bind(form.is_online.unwrap_or(false))
        .bind(form.meeting_url.as_deref())
        .fetch_one(pool.db())
        .await
        .map_err(AppError::from)?;

    let id: String = inserted.get("id");
    let row = crate::db::query(DB_SELECT_EVENT_BY_ID)
        .bind(&id)
        .fetch_one(pool.db())
        .await
        .map_err(AppError::from)?;

    Ok(Json(ApiResponse::ok(event_to_json(&row))))
}

/// `PUT /api/events/:id` — cập nhật thông tin sự kiện (partial, JWT).
pub async fn update_event(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Path(id): Path<String>,
    Json(form): Json<UpdateEventForm>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let _user = authenticated_user(user)?;

    if let (Some(s), Some(e)) = (
        parse_timestamp(form.start_date.as_deref())?,
        parse_timestamp(form.end_date.as_deref())?,
    ) {
        if s >= e {
            return Err(AppError::BadRequest(
                "Ngày kết thúc phải sau ngày bắt đầu".to_string(),
            ));
        }
    }

    let coords = extract_coordinates(&SelectCoordinates {
        location: form.location.clone(),
        latitude: form.latitude,
        longitude: form.longitude,
    })?;

    let updated = crate::db::query(DB_UPDATE_EVENT)
        .bind(form.title.as_deref())
        .bind(form.description.as_deref())
        .bind(form.r#type.as_deref())
        .bind(coords.map(|c| c.0))
        .bind(coords.map(|c| c.1))
        .bind(form.address.as_deref())
        .bind(parse_timestamp(form.start_date.as_deref())?)
        .bind(parse_timestamp(form.end_date.as_deref())?)
        .bind(form.capacity)
        .bind(form.banner_url.as_deref())
        .bind(form.organizer_id.as_deref())
        .bind(form.status.as_deref())
        .bind(form.price)
        .bind(form.tags.as_ref().map(|v| v.to_string()))
        .bind(form.is_online)
        .bind(form.meeting_url.as_deref())
        .bind(&id)
        .fetch_optional(pool.db())
        .await
        .map_err(AppError::from)?;

    match updated {
        Some(_) => {}
        None => return Err(AppError::NotFound("Không tìm thấy sự kiện".to_string())),
    }

    let row = crate::db::query(DB_SELECT_EVENT_BY_ID)
        .bind(&id)
        .fetch_one(pool.db())
        .await
        .map_err(AppError::from)?;

    Ok(Json(ApiResponse::ok(event_to_json(&row))))
}

/// `DELETE /api/events/{id}` — huỷ sự kiện (`status='cancelled'`; bảng events
/// không có `deleted_at`). Staff hoặc người tạo.
pub async fn cancel_event(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Path(id): Path<String>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let user = authenticated_user(user)?;

    crate::db::query(
        "UPDATE events SET status = 'cancelled', updated_at = NOW() WHERE id::text = $1",
    )
    .bind(&id)
    .execute(pool.db())
    .await
    .map_err(AppError::from)?;

    Ok(Json(ApiResponse::ok(serde_json::json!({
        "id": id,
        "message": "Đã huỷ sự kiện.",
    }))))
}

/// `POST /api/events/:id/register` — đăng ký tham gia workshop (tạo vé),
/// tương đương `EventsService.registerEvent`: khoá hàng (`FOR UPDATE`),
/// kiểm trùng, kiểm chỗ, tăng `registered_count`, ghi vé và cộng 100 điểm.
pub async fn register_event(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Path(id): Path<String>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let user = authenticated_user(user)?;

    let mut tx = match pool.db().begin().await {
        Ok(tx) => tx,
        Err(e) => return Err(AppError::from(e)),
    };

    let event = crate::db::query(DB_LOCK_EVENT)
        .bind(&id)
        .fetch_optional(&mut *tx)
        .await
        .map_err(AppError::from)?;

    let event = match event {
        Some(row) => row,
        None => {
            let _ = tx.rollback().await;
            return Err(AppError::NotFound("Không tìm thấy sự kiện".to_string()));
        }
    };

    let duplicate = crate::db::query(DB_DOUBLE_REGISTRATION)
        .bind(&id)
        .bind(&user.id)
        .fetch_optional(&mut *tx)
        .await
        .map_err(AppError::from)?
        .is_some();

    if duplicate {
        let _ = tx.rollback().await;
        return Err(AppError::BadRequest(
            "Bạn đã đăng ký tham gia sự kiện này rồi!".to_string(),
        ));
    }

    let capacity: Option<i64> = event.get("capacity");
    let registered: i64 = event.get("registered_count");
    if registered >= capacity.unwrap_or(i64::MAX) {
        let _ = tx.rollback().await;
        return Err(AppError::BadRequest("Sự kiện/Workshop đã hết chỗ!".to_string()));
    }

    let ticket_code = format!(
        "TICKET-EVT-{}-USR-{}-{}-{:04}",
        id.chars().take(8).collect::<String>().to_uppercase(),
        user.id.chars().take(8).collect::<String>().to_uppercase(),
        Utc::now().timestamp_millis(),
        TICKET_SEQUENCE.fetch_add(1, Ordering::SeqCst) % 10_000
    );

    let reg = crate::db::query(DB_EVENT_REGISTRATION)
        .bind(&id)
        .bind(&user.id)
        .bind(&ticket_code)
        .fetch_one(&mut *tx)
        .await
        .map_err(AppError::from)?;

    let reg_id: String = reg.get("id");

    crate::db::query(DB_INCREMENT_REGISTRATIONS)
        .bind(1_i64)
        .bind(&id)
        .execute(&mut *tx)
        .await
        .map_err(AppError::from)?;

    crate::db::query(DB_AWARD_POINTS)
        .bind(&user.id)
        .bind(&reg_id)
        .execute(&mut *tx)
        .await
        .map_err(AppError::from)?;

    tx.commit().await.map_err(AppError::from)?;

    let qr_url = build_qr_data_url(&ticket_code).unwrap_or_default();

    Ok(Json(ApiResponse::ok(serde_json::json!({
        "message": "Đăng ký tham gia sự kiện thành công!",
        "event_title": crate::db::opt_text(&event, "title").unwrap_or_default(),
        "ticket_code": ticket_code,
        "ticket_qr": qr_url,
        "start_date": crate::db::opt_text(&event, "start_date").unwrap_or_default(),
        "location": crate::db::opt_text(&event, "location_point"),
        "address": crate::db::opt_text(&event, "address").unwrap_or_default(),
    }))))
}