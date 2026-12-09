//! STEM module — `/api/stem/*`: phòng lab STEM, tìm lab gần nhất (PostGIS),
//! đăng ký lab mới và đặt lịch mượn thiết bị.
//!
//! Mirrors `backend/src/modules/stem/stem.controller.ts` + `stem.service.ts`.
//! Endpoint đọc là public; `POST /stem/labs`, `POST /stem/labs/:id/book` và
//! các endpoint `bookings/*` tự kiểm JWT.
//!
//! - `location_point` là `GEOGRAPHY(POINT)` → dùng `ST_DWithin`/`ST_MakePoint`
//!   như trong `map.rs`.
//! - Lịch mượn thiết bị ghi thật vào bảng `stem_lab_bookings` (migration
//!   `add_stem_lab_bookings.sql`). Trước đây lịch chỉ giữ trong bộ nhớ nên
//!   container restart là mất sạch và người dùng không xem lại được.
//! - Chống trùng theo `lab + equipment_name + khung giờ` (mọi người dùng),
//!   không còn giới hạn trong cùng một người dùng.

use crate::common::auth::{ensure_admin, authenticated_user, AuthUser};
use crate::common::error::AppError;
use crate::common::response::ApiResponse;
use crate::db::pool::DbPool;
use axum::extract::{Extension, Path, Query, State};
use axum::Json;
use serde::Deserialize;
use serde_json::Value;

// ---------------------------------------------------------------------------
// DTO
// ---------------------------------------------------------------------------

#[derive(Debug, Clone, Deserialize)]
pub struct NearbyQuery {
    pub lat: f64,
    pub lng: f64,
    pub radius: Option<f64>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct RegisterLab {
    pub name: String,
    pub school_id: Option<String>,
    pub description: Option<String>,
    pub location_point_text: Option<String>,
    pub capacity: Option<i64>,
    pub booking_available: Option<bool>,
    pub photos: Option<Value>,
    pub contact: Option<String>,
    pub equipment: Option<Vec<String>>,
    pub latitude: Option<f64>,
    pub longitude: Option<f64>,
}

/// Body của `POST /api/stem/labs/:id/book`.
///
/// FE gửi camelCase (`equipmentName`, `startTime`, `endTime`); alias nhận thêm
/// snake_case để client khác (script, curl) không bị 422.
#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct BookLab {
    #[serde(alias = "equipment_name")]
    pub equipment_name: String,
    #[serde(alias = "start_time")]
    pub start_time: String,
    #[serde(alias = "end_time")]
    pub end_time: String,
    pub note: Option<String>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct BookingStatusForm {
    pub status: String,
}

// ---------------------------------------------------------------------------
// SQL
// ---------------------------------------------------------------------------

const DB_LABS: &str = r#"
SELECT id, name, school_id, CAST(location_point AS TEXT) AS location_point,
       description, equipment, location_point_text, capacity,
       booking_available, photos, contact,
       CAST(created_at AS TEXT) AS created_at,
       CAST(updated_at AS TEXT) AS updated_at
FROM stem_labs
WHERE booking_available IS NOT FALSE
ORDER BY created_at DESC
"#;

const DB_NEARBY: &str = r#"
SELECT id, name, school_id, CAST(location_point AS TEXT) AS location_point,
       description, equipment, location_point_text, capacity,
       booking_available, photos, contact,
       CAST(created_at AS TEXT) AS created_at,
       CAST(updated_at AS TEXT) AS updated_at,
       ST_Distance(location_point, ST_MakePoint($1, $2)::geography) AS distance_m
FROM stem_labs
WHERE ST_DWithin(
    location_point,
    ST_MakePoint($1, $2)::geography,
    $3::float8
)
ORDER BY distance_m ASC, created_at DESC
"#;

const DB_LAB_BY_ID: &str = r#"
SELECT id, name, school_id, CAST(location_point AS TEXT) AS location_point,
       description, equipment, location_point_text, capacity,
       booking_available, photos, contact,
       CAST(created_at AS TEXT) AS created_at,
       CAST(updated_at AS TEXT) AS updated_at
FROM stem_labs WHERE id::text = $1
"#;

/// Chống trùng thật: bất kỳ lịch nào (của bất kỳ người dùng) cho cùng lab +
/// cùng thiết bị đang chồng khung giờ và chưa bị huỷ.
const DB_BOOKING_OVERLAP: &str = r#"
SELECT 1 FROM stem_lab_bookings
WHERE lab_id::text = $1
  AND equipment_name = $2
  AND status <> 'cancelled'
  AND start_time < $4
  AND end_time > $3
LIMIT 1
"#;

const DB_INSERT_BOOKING: &str = r#"
INSERT INTO stem_lab_bookings (lab_id, user_id, equipment_name, start_time,
                               end_time, status, note, created_at, updated_at)
VALUES ($1::uuid,$2::uuid,$3,$4::timestamptz,$5::timestamptz,'pending',$6,NOW(),NOW())
RETURNING id, lab_id, user_id, equipment_name,
          CAST(start_time AS TEXT) AS start_time,
          CAST(end_time AS TEXT) AS end_time,
          status, note,
          CAST(created_at AS TEXT) AS created_at,
          CAST(updated_at AS TEXT) AS updated_at
"#;

const DB_MY_BOOKINGS: &str = r#"
SELECT b.id, b.lab_id, b.user_id, b.equipment_name,
       CAST(b.start_time AS TEXT) AS start_time,
       CAST(b.end_time AS TEXT) AS end_time,
       b.status, b.note,
       CAST(b.created_at AS TEXT) AS created_at,
       CAST(b.updated_at AS TEXT) AS updated_at,
       l.name AS lab_name
FROM stem_lab_bookings b
LEFT JOIN stem_labs l ON l.id::text = b.lab_id::text
WHERE b.user_id::text = $1
ORDER BY b.start_time DESC
"#;

const DB_BOOKING_BY_ID: &str = r#"
SELECT b.id, b.lab_id, b.user_id, b.equipment_name,
       CAST(b.start_time AS TEXT) AS start_time,
       CAST(b.end_time AS TEXT) AS end_time,
       b.status, b.note,
       CAST(b.created_at AS TEXT) AS created_at,
       CAST(b.updated_at AS TEXT) AS updated_at,
       l.name AS lab_name
FROM stem_lab_bookings b
LEFT JOIN stem_labs l ON l.id::text = b.lab_id::text
WHERE b.id::text = $1
"#;

const DB_UPDATE_BOOKING_STATUS: &str = r#"
UPDATE stem_lab_bookings SET status = $1, updated_at = NOW()
WHERE id::text = $2
RETURNING id, lab_id, user_id, equipment_name,
          CAST(start_time AS TEXT) AS start_time,
          CAST(end_time AS TEXT) AS end_time,
          status, note,
          CAST(created_at AS TEXT) AS created_at,
          CAST(updated_at AS TEXT) AS updated_at
"#;

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

fn equipment_value(equip: Option<Vec<String>>) -> Value {
    equip.map(|v| serde_json::Value::Array(
        v.into_iter().map(|s| serde_json::Value::String(s)).collect()
    )).unwrap_or(serde_json::Value::Array(Vec::new()))
}

/// Parse một mốc thời gian ISO-8601 (`2026-12-08T09:00:00.000Z`) thành UTC.
fn parse_ts(s: &str) -> Result<chrono::DateTime<chrono::Utc>, AppError> {
    let v = s.trim();
    chrono::DateTime::parse_from_rfc3339(v)
        .ok()
        .map(|t| t.with_timezone(&chrono::Utc))
        .or_else(|| {
            chrono::NaiveDateTime::parse_from_str(v, "%Y-%m-%dT%H:%M:%S")
                .ok()
                .map(|t| t.and_utc())
        })
        .or_else(|| {
            chrono::NaiveDateTime::parse_from_str(v, "%Y-%m-%d %H:%M:%S")
                .ok()
                .map(|t| t.and_utc())
        })
        .ok_or_else(|| {
            AppError::BadRequest(
                "startTime/endTime phải là thời gian hợp lệ (ISO-8601).".to_string(),
            )
        })
}

/// Mã ngắn dễ đọc từ UUID: 8 ký tự hex đầu, in hoa.
fn receipt_code(id: &str) -> String {
    let short: String = id
        .chars()
        .filter(|c| *c != '-')
        .take(8)
        .collect::<String>()
        .to_uppercase();
    format!("STEM-{short}")
}

/// Một dòng `stem_lab_bookings` (kèm tên lab) → JSON.
fn booking_to_json(row: &sqlx::postgres::PgRow) -> Value {
    let id = crate::db::text(&row, "id");
    let code = receipt_code(&id);
    serde_json::json!({
        "id": id,
        "bookingId": id,
        "booking_id": id,
        "receiptCode": code,
        "receipt_code": code,
        "labId": crate::db::text(&row, "lab_id"),
        "labName": crate::db::opt_text(&row, "lab_name"),
        "userId": crate::db::text(&row, "user_id"),
        "equipmentName": crate::db::text(&row, "equipment_name"),
        "startTime": crate::db::text(&row, "start_time"),
        "endTime": crate::db::text(&row, "end_time"),
        "status": crate::db::text(&row, "status"),
        "note": crate::db::opt_text(&row, "note"),
        "createdAt": crate::db::text(&row, "created_at"),
        "updatedAt": crate::db::text(&row, "updated_at"),
    })
}

/// Trạng thái hợp lệ của một lịch đặt thiết bị.
const BOOKING_STATUSES: [&str; 4] = ["pending", "confirmed", "completed", "cancelled"];

// ---------------------------------------------------------------------------
// Handlers
// ---------------------------------------------------------------------------

/// `GET /api/stem` — thông tin tổng quan module.
pub async fn get_module_info() -> Result<Json<ApiResponse<Value>>, AppError> {
    Ok(Json(ApiResponse::ok(serde_json::json!({
        "module": "stem",
        "description": "Sân chơi STEM — phòng lab và đặt lịch thiết bị",
        "endpoints": vec![
            serde_json::json!({"method": "GET", "path": "/api/stem/labs", "description": "Danh sách phòng lab STEM"}),
            serde_json::json!({"method": "GET", "path": "/api/stem/labs/nearby", "description": "Tìm phòng lab gần nhất"}),
            serde_json::json!({"method": "POST", "path": "/api/stem/labs", "description": "Đăng ký phòng lab mới"}),
            serde_json::json!({"method": "POST", "path": "/api/stem/labs/:id/book", "description": "Đặt lịch mượn thiết bị"}),
            serde_json::json!({"method": "GET", "path": "/api/stem/bookings/me", "description": "Lịch đặt thiết bị của tôi"}),
            serde_json::json!({"method": "PATCH", "path": "/api/stem/bookings/:id/status", "description": "Đổi trạng thái lịch đặt"}),
        ],
    }))))
}

/// `GET /api/stem/labs` — danh sách phòng lab STEM.
pub async fn get_labs(State(pool): State<DbPool>) -> Result<Json<ApiResponse<Value>>, AppError> {
    let rows = crate::db::query(DB_LABS)
        .fetch_all(pool.db())
        .await
        .map_err(|e| AppError::Internal(format!("failed to read stem labs: {e}")))?;

    let items: Vec<Value> = rows.into_iter().map(|row| row_to_lab_json(&row)).collect();
    Ok(Json(ApiResponse::ok(serde_json::json!({ "items": items, "total": items.len() as i64 }))))
}

/// `GET /api/stem/labs/nearby?lat=&lng=&radius=` — tìm lab gần nhất qua PostGIS.
pub async fn get_nearby(
    State(pool): State<DbPool>,
    Query(q): Query<NearbyQuery>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let radius = q.radius.unwrap_or(10_000.0);
    if radius <= 0.0 || radius > 1_000_000.0 {
        return Err(AppError::BadRequest("radius phải nằm trong khoảng (0, 1_000_000] mét.".to_string()));
    }

    let rows = crate::db::query(DB_NEARBY)
        .bind(q.lng)
        .bind(q.lat)
        .bind(radius)
        .fetch_all(pool.db())
        .await
        .map_err(|e| AppError::Internal(format!("failed to read nearby labs: {e}")))?;

    let items: Vec<Value> = rows
        .into_iter()
        .map(|row| {
            let mut v = row_to_lab_json(&row);
            if let Some(distance) = crate::db::opt_num(&row, "distance_m") {
                v.as_object_mut().unwrap().insert("distanceMeters".to_string(), serde_json::Value::Number(
                    serde_json::Number::from_f64(distance).unwrap_or(serde_json::Number::from(0)),
                ));
            }
            v
        })
        .collect();

    Ok(Json(ApiResponse::ok(serde_json::json!({ "items": items, "total": items.len() as i64 }))))
}

/// `POST /api/stem/labs` — đăng ký phòng lab mới.
pub async fn register_lab(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Json(body): Json<RegisterLab>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let _user = authenticated_user(user)?;
    if body.name.trim().is_empty() {
        return Err(AppError::BadRequest("name là bắt buộc.".to_string()));
    }

    let location_sql = match (body.latitude, body.longitude) {
        (Some(lat), Some(lng)) => format!("ST_SetSRID(ST_MakePoint({lng:.6}, {lat:.6}), 4326)::geography"),
        _ => return Err(AppError::BadRequest("latitude và longitude là bắt buộc để đăng ký lab.".to_string())),
    };

    let row = crate::db::query(&format!(
        r#"
INSERT INTO stem_labs (name, school_id, location_point, description, equipment,
    location_point_text, capacity, booking_available, photos, contact,
    created_at, updated_at)
VALUES ($1,$2::uuid,{location_sql},$3,$4::jsonb,$5,$6,$7,$8::jsonb,$9,NOW(),NOW())
RETURNING id
"#,
    ))
    .bind(body.name.trim())
    .bind(body.school_id.as_deref())
    .bind(body.description.as_deref().unwrap_or(""))
    .bind(equipment_value(body.equipment.clone()))
    .bind(body.location_point_text.as_deref().unwrap_or(""))
    .bind(body.capacity.unwrap_or(0))
    .bind(body.booking_available.unwrap_or(true))
    .bind(body.photos.as_ref().cloned().unwrap_or(serde_json::Value::Null))
    .bind(body.contact.as_deref().unwrap_or(""))
    .fetch_one(pool.db())
    .await
    .map_err(|e| AppError::Internal(format!("failed to register stem lab: {e}")))?;

    Ok(Json(ApiResponse::ok(serde_json::json!({ "id": crate::db::text(&row, "id") }))))
}

/// `POST /api/stem/labs/:id/book` — đặt lịch mượn thiết bị, ghi vào DB và
/// chống trùng trên toàn bộ lịch (mọi người dùng) cho cùng lab + thiết bị.
pub async fn book_lab(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Path(id): Path<String>,
    Json(body): Json<BookLab>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let user = authenticated_user(user)?;

    if body.equipment_name.trim().is_empty() {
        return Err(AppError::BadRequest("equipmentName là bắt buộc.".to_string()));
    }

    let lab = crate::db::query(DB_LAB_BY_ID)
        .bind(id.as_str())
        .fetch_optional(pool.db())
        .await
        .map_err(|e| AppError::Internal(format!("failed to read stem lab: {e}")))?;

    let lab = match lab {
        Some(r) => r,
        None => return Err(AppError::NotFound("Phòng lab không tồn tại.".to_string())),
    };

    if !crate::db::flag(&lab, "booking_available") {
        return Err(AppError::Conflict("Phòng lab này hiện không nhận đặt lịch.".to_string()));
    }

    let start = parse_ts(&body.start_time)?;
    let end = parse_ts(&body.end_time)?;
    if end <= start {
        return Err(AppError::BadRequest(
            "startTime và endTime hợp lệ (startTime < endTime) là bắt buộc.".to_string(),
        ));
    }
    if start < chrono::Utc::now() - chrono::Duration::minutes(5) {
        return Err(AppError::BadRequest(
            "Thời gian đặt phải ở hiện tại hoặc tương lai.".to_string(),
        ));
    }

    let equipment = body.equipment_name.trim();

    let conflict = crate::db::query(DB_BOOKING_OVERLAP)
        .bind(id.as_str())
        .bind(equipment)
        .bind(start)
        .bind(end)
        .fetch_optional(pool.db())
        .await
        .map_err(|e| AppError::Internal(format!("failed to check booking overlap: {e}")))?;

    if conflict.is_some() {
        return Err(AppError::Conflict(
            "Thiết bị này đã có người đặt trong khung giờ bạn chọn!".to_string(),
        ));
    }

    let saved = crate::db::query(DB_INSERT_BOOKING)
        .bind(id.as_str())
        .bind(user.id.as_str())
        .bind(equipment)
        .bind(start)
        .bind(end)
        .bind(body.note.as_deref())
        .fetch_one(pool.db())
        .await
        .map_err(|e| AppError::Internal(format!("failed to create stem booking: {e}")))?;

    let mut value = booking_to_json(&saved);
    if let Some(obj) = value.as_object_mut() {
        obj.insert("success".to_string(), serde_json::Value::Bool(true));
        if let Some(name) = crate::db::opt_text(&lab, "name") {
            obj.insert("labName".to_string(), serde_json::Value::String(name));
        }
        obj.insert(
            "message".to_string(),
            serde_json::Value::String(format!(
                "Đặt mượn thiết bị {} thành công từ {} đến {}.",
                equipment,
                start.to_rfc3339(),
                end.to_rfc3339(),
            )),
        );
    }

    Ok(Json(ApiResponse::ok(value)))
}

/// `GET /api/stem/bookings/me` — lịch đặt thiết bị của người dùng hiện tại.
pub async fn get_my_bookings(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let user = authenticated_user(user)?;

    let rows = crate::db::query(DB_MY_BOOKINGS)
        .bind(user.id.as_str())
        .fetch_all(pool.db())
        .await
        .map_err(|e| AppError::Internal(format!("failed to read stem bookings: {e}")))?;

    let bookings: Vec<Value> = rows.iter().map(booking_to_json).collect();
    Ok(Json(ApiResponse::ok(serde_json::json!({
        "total": bookings.len() as i64,
        "bookings": bookings,
    }))))
}

/// `PATCH /api/stem/bookings/:id/status` — đổi trạng thái lịch đặt (người đặt
/// hoặc admin/moderator).
pub async fn update_booking_status(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Path(id): Path<String>,
    Json(form): Json<BookingStatusForm>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let user = authenticated_user(user)?;

    let status = form.status.trim().to_lowercase();
    if !BOOKING_STATUSES.contains(&status.as_str()) {
        return Err(AppError::BadRequest(format!(
            "Trạng thái không hợp lệ. Chỉ nhận: {}.",
            BOOKING_STATUSES.join(", ")
        )));
    }

    let row = crate::db::query(DB_BOOKING_BY_ID)
        .bind(id.as_str())
        .fetch_optional(pool.db())
        .await
        .map_err(|e| AppError::Internal(format!("failed to read stem booking: {e}")))?;

    let row = match row {
        Some(r) => r,
        None => return Err(AppError::NotFound("Không tìm thấy lịch đặt.".to_string())),
    };

    let owner_id = crate::db::text(&row, "user_id");
    if owner_id != user.id {
        ensure_admin(&user)?;
    }

    let updated = crate::db::query(DB_UPDATE_BOOKING_STATUS)
        .bind(&status)
        .bind(id.as_str())
        .fetch_one(pool.db())
        .await
        .map_err(|e| AppError::Internal(format!("failed to update stem booking: {e}")))?;

    Ok(Json(ApiResponse::ok(booking_to_json(&updated))))
}

fn row_to_lab_json(row: &sqlx::postgres::PgRow) -> Value {
    serde_json::json!({
        "id": crate::db::text(&row, "id"),
        "name": crate::db::opt_text(&row, "name"),
        "schoolId": crate::db::opt_text(&row, "school_id"),
        "locationPoint": crate::db::opt_text(&row, "location_point"),
        "description": crate::db::opt_text(&row, "description"),
        "equipment": crate::db::text_list(&row, "equipment"),
        "locationPointText": crate::db::opt_text(&row, "location_point_text"),
        "capacity": crate::db::opt_int(&row, "capacity"),
        "bookingAvailable": crate::db::opt_flag(&row, "booking_available"),
        "photos": crate::db::opt_text(&row, "photos").and_then(|s| serde_json::from_str::<Vec<String>>(&s).ok()),
        "contact": crate::db::opt_text(&row, "contact"),
        "createdAt": crate::db::opt_text(&row, "created_at"),
        "updatedAt": crate::db::opt_text(&row, "updated_at"),
    })
}
