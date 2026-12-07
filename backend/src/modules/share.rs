//! Share module — `/api/share/*`: chia sẻ sách/tài liệu/học cụ và yêu cầu
//! mượn (borrow requests).
//!
//! Mirrors `backend/src/modules/share/share.controller.ts` +
//! `share.service.ts`. Endpoint đọc là công khai; các write handler tự kiểm
//! JWT. Tên/mô tả được làm sạch trước khi ghi DB (tương đương
//! `SanitizeService.clean`).

use crate::common::auth::{AuthUser, authenticated_user};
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
pub struct ItemsQuery {
    pub category: Option<String>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct CreateItem {
    pub name: String,
    pub category: Option<String>,
    pub description: Option<String>,
    pub lat: Option<f64>,
    pub lng: Option<f64>,
    pub address: Option<String>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct UpdateItem {
    pub name: Option<String>,
    pub category: Option<String>,
    pub description: Option<String>,
    pub status: Option<String>,
    pub lat: Option<f64>,
    pub lng: Option<f64>,
    pub address: Option<String>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct BorrowRequest {
    pub message: Option<String>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct UpdateRequestStatus {
    pub status: String,
}

// ---------------------------------------------------------------------------
// SQL
// ---------------------------------------------------------------------------

const DB_ITEMS: &str = r#"
SELECT id, name, category, description, status,
       CAST(lat AS DOUBLE PRECISION) AS "lat", CAST(lng AS DOUBLE PRECISION) AS "lng", address, owner_id,
       CAST(created_at AS TEXT) AS created_at,
       CAST(updated_at AS TEXT) AS updated_at
FROM shared_items
WHERE status = 'available'
"#;

const DB_ITEM_BY_ID: &str = r#"SELECT id, owner_id FROM shared_items WHERE id::text = $1"#;

const DB_ITEM_FULL: &str = r#"
SELECT id, name, category, description, status,
       CAST(lat AS DOUBLE PRECISION) AS "lat", CAST(lng AS DOUBLE PRECISION) AS "lng", address, owner_id,
       CAST(created_at AS TEXT) AS created_at,
       CAST(updated_at AS TEXT) AS updated_at
FROM shared_items WHERE id::text = $1
"#;

const DB_UPDATE_ITEM: &str = r#"
UPDATE shared_items SET name = $1, category = $2, description = $3,
    status = $4, lat = $5, lng = $6, address = $7, updated_at = NOW()
WHERE id::text = $8 AND owner_id::text = $9
"#;

const DB_DELETE_ITEM: &str = r#"DELETE FROM shared_items WHERE id::text = $1 AND owner_id::text = $2"#;

const DB_INSERT_ITEM: &str = r#"
INSERT INTO shared_items (name, category, description, status, owner_id,
    lat, lng, address, created_at, updated_at)
VALUES ($1,$2,$3,'available',$4::uuid,$5,$6,$7,NOW(),NOW())
RETURNING id
"#;

const DB_MY_REQUESTS: &str = r#"
SELECT br.id::text AS id, br.item_id::text AS item_id, br.message, br.status,
       br.requester_id::text AS requester_id,
       si.name AS item_name, si.category, si.owner_id::text AS owner_id,
       CAST(br.created_at AS TEXT) AS created_at
FROM borrow_requests br
JOIN shared_items si ON si.id::text = br.item_id::text
WHERE br.requester_id::text = $1
ORDER BY br.created_at DESC
"#;

const DB_INSERT_REQUEST: &str = r#"
INSERT INTO borrow_requests (item_id, requester_id, message, status)
VALUES ($1::uuid, $2::uuid, $3, 'pending')
RETURNING id::text AS id
"#;

// Yêu cầu mượn gửi TỚI các tài nguyên của người dùng hiện tại (chủ đồ),
// khác với `/share/me/requests` (yêu cầu do chính mình gửi đi).
const DB_INCOMING_REQUESTS: &str = r#"
SELECT br.id::text AS id, br.item_id::text AS item_id, br.message, br.status,
       br.requester_id::text AS requester_id,
       si.name AS item_name, si.category, si.owner_id::text AS owner_id,
       u.full_name AS requester_name,
       CAST(br.created_at AS TEXT) AS created_at
FROM borrow_requests br
JOIN shared_items si ON si.id::text = br.item_id::text
LEFT JOIN users u ON u.id::text = br.requester_id::text
WHERE si.owner_id::text = $1
ORDER BY br.created_at DESC
"#;

// Cập nhật trạng thái yêu cầu mượn — chỉ chủ sở hữu item mới được làm, nên
// UPDATE join qua `shared_items` để kiểm quyền ngay trong câu lệnh.
const DB_UPDATE_REQUEST_STATUS: &str = r#"
UPDATE borrow_requests br
SET status = $1, updated_at = NOW()
FROM shared_items si
WHERE br.id::text = $2
  AND si.id::text = br.item_id::text
  AND si.owner_id::text = $3
RETURNING br.id::text AS id, br.item_id::text AS item_id, br.requester_id::text AS requester_id, br.status
"#;

const DB_PENDING_REQUEST: &str = r#"
SELECT id FROM borrow_requests
WHERE item_id::text = $1 AND requester_id::text = $2
  AND status IN ('pending', 'approved')
LIMIT 1
"#;

// Postgres không cho `ORDER BY ... LIMIT` trong UPDATE trực tiếp — dùng subquery
// chọn yêu cầu đang hoạt động sớm nhất của tài nguyên. Chỉ chủ sở hữu gọi được
// (handler kiểm quyền trước), nên không cần lọc theo requester.
const DB_RETURN_REQUEST: &str = r#"
UPDATE borrow_requests SET status = 'returned', updated_at = NOW()
WHERE id::text = (
    SELECT id::text FROM borrow_requests
    WHERE item_id::text = $1
      AND status IN ('pending', 'approved')
    ORDER BY created_at ASC
    LIMIT 1
)
RETURNING id::text AS id, item_id::text AS item_id, requester_id::text AS requester_id
"#;

// Cho mượn: tài nguyên chuyển sang 'reserved' để không ai khác xin mượn nữa.
const DB_RESERVE_ITEM: &str = r#"
UPDATE shared_items SET status = 'reserved', updated_at = NOW()
WHERE id::text = $1 AND owner_id::text = $2 AND status = 'available'
"#;

// Nhận lại: tài nguyên về 'available'.
const DB_RELEASE_ITEM: &str = r#"
UPDATE shared_items SET status = 'available', updated_at = NOW()
WHERE id::text = $1 AND owner_id::text = $2 AND status = 'reserved'
"#;

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

/// Làm sạch chuỗi trước khi ghi DB: cắt khoảng trắng thừa và loại bỏ các
// thẻ HTML thô (tương đương `SanitizeService.clean`).
fn clean(value: &str) -> String {
    let stripped = value.replace(|c: char| c < ' ', " ");
    let no_html = stripped.replace(['<', '>'], " ");
    no_html.split_whitespace().collect::<Vec<_>>().join(" ")
}

fn sql_text(value: &str) -> String {
    value.replace('\'', "''")
}

// ---------------------------------------------------------------------------
// Handlers
// ---------------------------------------------------------------------------

/// `GET /api/share/items?category=` — danh sách tài nguyên có sẵn.
pub async fn get_items(
    State(pool): State<DbPool>,
    Query(q): Query<ItemsQuery>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let mut sql = DB_ITEMS.to_string();
    if let Some(cat) = q.category.as_ref().filter(|v| !v.is_empty()) {
        sql = sql.replace(
            "WHERE status = 'available'",
            &format!("WHERE status = 'available' AND category = '{}'", sql_text(cat)),
        );
    }

    let rows = crate::db::query(&sql)
        .fetch_all(pool.db())
        .await
        .map_err(|e| AppError::Internal(format!("failed to read shared items: {e}")))?;

    let items: Vec<Value> = rows
        .into_iter()
        .map(|row| {
            serde_json::json!({
                "id": crate::db::text(&row, "id"),
                "name": crate::db::opt_text(&row, "name"),
                "category": crate::db::opt_text(&row, "category"),
                "description": crate::db::opt_text(&row, "description"),
                "status": crate::db::opt_text(&row, "status"),
                "lat": crate::db::opt_num(&row, "lat"),
                "lng": crate::db::opt_num(&row, "lng"),
                "address": crate::db::opt_text(&row, "address"),
                "ownerId": crate::db::opt_text(&row, "owner_id"),
                "createdAt": crate::db::opt_text(&row, "created_at"),
                "updatedAt": crate::db::opt_text(&row, "updated_at"),
            })
        })
        .collect();

    Ok(Json(ApiResponse::ok(serde_json::json!({ "items": items, "total": items.len() as i64 }))))
}

/// `POST /api/share/items` — đăng tải tài nguyên mới.
pub async fn create_item(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Json(body): Json<CreateItem>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let user = authenticated_user(user)?;
    let name = clean(&body.name);
    if name.is_empty() {
        return Err(AppError::BadRequest("Tên tài liệu/học cụ không hợp lệ".to_string()));
    }

    let row = crate::db::query(DB_INSERT_ITEM)
        .bind(&name)
        .bind(body.category.as_deref().unwrap_or("book"))
        .bind(body.description.as_deref().map(|d| clean(d)).as_deref().unwrap_or(""))
        .bind(user.id.as_str())
        .bind(body.lat)
        .bind(body.lng)
        .bind(body.address.as_deref().unwrap_or(""))
        .fetch_one(pool.db())
        .await
        .map_err(|e| AppError::Internal(format!("failed to create shared item: {e}")))?;

    Ok(Json(ApiResponse::ok(serde_json::json!({ "id": crate::db::text(&row, "id") }))))
}

/// `GET /api/share/items/{id}` — chi tiết một tài nguyên (công khai).
pub async fn get_item(
    State(pool): State<DbPool>,
    Path(id): Path<String>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let row = crate::db::query(DB_ITEM_FULL)
        .bind(id.as_str())
        .fetch_optional(pool.db())
        .await
        .map_err(|e| AppError::Internal(format!("failed to read shared item: {e}")))?;

    let item = match row {
        Some(r) => r,
        None => return Err(AppError::NotFound("Tài nguyên không tồn tại".to_string())),
    };

    Ok(Json(ApiResponse::ok(serde_json::json!({
        "id": crate::db::text(&item, "id"),
        "name": crate::db::opt_text(&item, "name"),
        "category": crate::db::opt_text(&item, "category"),
        "description": crate::db::opt_text(&item, "description"),
        "status": crate::db::opt_text(&item, "status"),
        "lat": crate::db::opt_num(&item, "lat"),
        "lng": crate::db::opt_num(&item, "lng"),
        "address": crate::db::opt_text(&item, "address"),
        "ownerId": crate::db::opt_text(&item, "owner_id"),
        "createdAt": crate::db::opt_text(&item, "created_at"),
        "updatedAt": crate::db::opt_text(&item, "updated_at"),
    }))))
}

/// `PUT /api/share/items/{id}` — chủ sở hữu cập nhật thông tin tài nguyên.
pub async fn update_item(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Path(id): Path<String>,
    Json(body): Json<UpdateItem>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let user = authenticated_user(user)?;

    let owner = crate::db::query("SELECT owner_id FROM shared_items WHERE id::text = $1")
        .bind(id.as_str())
        .fetch_optional(pool.db())
        .await
        .map_err(|e| AppError::Internal(format!("failed to read shared item: {e}")))?;

    let owner = match owner {
        Some(r) => crate::db::text(&r, "owner_id"),
        None => return Err(AppError::NotFound("Tài nguyên không tồn tại".to_string())),
    };

    if owner != user.id {
        return Err(AppError::Forbidden("Chỉ chủ sở hữu mới có thể chỉnh sửa tài nguyên.".to_string()));
    }

    let name = body.name.as_deref().map(clean).filter(|s| !s.is_empty());
    let rows = crate::db::query(DB_UPDATE_ITEM)
        .bind(name.unwrap_or_default())
        .bind(body.category.as_deref().unwrap_or("book"))
        .bind(body.description.as_deref().map(clean).as_deref().unwrap_or(""))
        .bind(body.status.as_deref().unwrap_or("available"))
        .bind(body.lat)
        .bind(body.lng)
        .bind(body.address.as_deref().unwrap_or(""))
        .bind(id.as_str())
        .bind(user.id.as_str())
        .execute(pool.db())
        .await
        .map_err(|e| AppError::Internal(format!("failed to update shared item: {e}")))?;

    Ok(Json(ApiResponse::ok(serde_json::json!({ "updated": rows.rows_affected() > 0 }))))
}

/// `DELETE /api/share/items/{id}` — chủ sở hữu xóa tài nguyên.
pub async fn delete_item(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Path(id): Path<String>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let user = authenticated_user(user)?;

    let rows = crate::db::query(DB_DELETE_ITEM)
        .bind(id.as_str())
        .bind(user.id.as_str())
        .execute(pool.db())
        .await
        .map_err(|e| AppError::Internal(format!("failed to delete shared item: {e}")))?;

    Ok(Json(ApiResponse::ok(serde_json::json!({ "deleted": rows.rows_affected() > 0 }))))
}

/// `GET /api/share/me/requests` — danh sách yêu cầu mượn của người dùng.
pub async fn get_my_requests(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let user = authenticated_user(user)?;

    let rows = crate::db::query(DB_MY_REQUESTS)
        .bind(user.id.as_str())
        .fetch_all(pool.db())
        .await
        .map_err(|e| AppError::Internal(format!("failed to read borrow requests: {e}")))?;

    let items: Vec<Value> = rows
        .into_iter()
        .map(|row| {
            serde_json::json!({
                "id": crate::db::text(&row, "id"),
                "itemId": crate::db::opt_text(&row, "item_id"),
                "itemName": crate::db::opt_text(&row, "item_name"),
                "category": crate::db::opt_text(&row, "category"),
                "message": crate::db::opt_text(&row, "message"),
                "status": crate::db::opt_text(&row, "status"),
                "requesterId": crate::db::opt_text(&row, "requester_id"),
                "ownerId": crate::db::opt_text(&row, "owner_id"),
                "createdAt": crate::db::opt_text(&row, "created_at"),
            })
        })
        .collect();

    Ok(Json(ApiResponse::ok(serde_json::json!({ "items": items, "total": items.len() as i64 }))))
}

/// `POST /api/share/items/:id/request` — gửi yêu cầu mượn.
pub async fn request_item(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Path(id): Path<String>,
    Json(body): Json<BorrowRequest>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let user = authenticated_user(user)?;

    let item = crate::db::query(DB_ITEM_BY_ID)
        .bind(id.as_str())
        .fetch_optional(pool.db())
        .await
        .map_err(|e| AppError::Internal(format!("failed to read shared item: {e}")))?;

    let item = match item {
        Some(r) => r,
        None => return Err(AppError::NotFound("Tài nguyên không tồn tại".to_string())),
    };

    if crate::db::text(&item, "owner_id") == user.id {
        return Err(AppError::BadRequest("Không thể mượn chính tài nguyên của mình.".to_string()));
    }

    let dup = crate::db::query(DB_PENDING_REQUEST)
        .bind(id.as_str())
        .bind(user.id.as_str())
        .fetch_optional(pool.db())
        .await
        .map_err(|e| AppError::Internal(format!("failed to check pending request: {e}")))?;

    if dup.is_some() {
        return Err(AppError::Conflict("Bạn đã có yêu cầu mượn đang chờ cho tài nguyên này.".to_string()));
    }

    let row = crate::db::query(DB_INSERT_REQUEST)
        .bind(id.as_str())
        .bind(user.id.as_str())
        .bind(body.message.as_deref().unwrap_or(""))
        .fetch_one(pool.db())
        .await
        .map_err(|e| AppError::Internal(format!("failed to create borrow request: {e}")))?;

    Ok(Json(ApiResponse::ok(serde_json::json!({ "id": crate::db::text(&row, "id"), "message": "Yêu cầu mượn đã được gửi." }))))
}

/// `GET /api/share/incoming-requests` — yêu cầu mượn gửi tới tài nguyên của
/// người dùng hiện tại (chủ đồ). Route JWT: handler tự kiểm token.
pub async fn get_incoming_requests(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let user = authenticated_user(user)?;

    let rows = crate::db::query(DB_INCOMING_REQUESTS)
        .bind(user.id.as_str())
        .fetch_all(pool.db())
        .await
        .map_err(|e| AppError::Internal(format!("failed to read incoming requests: {e}")))?;

    let items: Vec<Value> = rows
        .into_iter()
        .map(|row| {
            let requester_name = crate::db::opt_text(&row, "requester_name")
                .filter(|v| !v.trim().is_empty())
                .unwrap_or_else(|| "Người dùng ẩn danh".to_string());
            serde_json::json!({
                "id": crate::db::text(&row, "id"),
                "itemId": crate::db::opt_text(&row, "item_id"),
                "itemName": crate::db::opt_text(&row, "item_name"),
                "category": crate::db::opt_text(&row, "category"),
                "requesterId": crate::db::opt_text(&row, "requester_id"),
                "requesterName": requester_name,
                "message": crate::db::opt_text(&row, "message"),
                "status": crate::db::opt_text(&row, "status"),
                "createdAt": crate::db::opt_text(&row, "created_at"),
            })
        })
        .collect();

    Ok(Json(ApiResponse::ok(serde_json::json!({ "items": items, "total": items.len() as i64 }))))
}

/// `PATCH /api/share/requests/{id}/status` — chủ sở hữu item duyệt (`approved`)
/// hoặc từ chối (`rejected`) một yêu cầu mượn.
pub async fn update_request_status(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Path(id): Path<String>,
    Json(body): Json<UpdateRequestStatus>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let user = authenticated_user(user)?;

    let status = body.status.trim().to_lowercase();
    if status != "approved" && status != "rejected" {
        return Err(AppError::BadRequest(
            "Trạng thái không hợp lệ. Chỉ chấp nhận 'approved' hoặc 'rejected'.".to_string(),
        ));
    }

    let updated = crate::db::query(DB_UPDATE_REQUEST_STATUS)
        .bind(&status)
        .bind(id.as_str())
        .bind(user.id.as_str())
        .fetch_optional(pool.db())
        .await
        .map_err(|e| AppError::Internal(format!("failed to update borrow request: {e}")))?;

    let updated = match updated {
        Some(row) => row,
        None => {
            return Err(AppError::Forbidden(
                "Không tìm thấy yêu cầu mượn thuộc tài nguyên của bạn.".to_string(),
            ))
        }
    };

    let message = if status == "approved" {
        "Đã duyệt yêu cầu mượn."
    } else {
        "Đã từ chối yêu cầu mượn."
    };

    // Duyệt → đánh dấu tài nguyên đang được cho mượn. Từ chối → không đổi.
    if status == "approved" {
        if let Some(item_id) = crate::db::opt_text(&updated, "item_id") {
            if let Err(e) = crate::db::query(DB_RESERVE_ITEM)
                .bind(&item_id)
                .bind(user.id.as_str())
                .execute(pool.db())
                .await
            {
                tracing::warn!("Không đánh dấu 'reserved' cho shared_item {item_id}: {e}");
            }
        }
    }

    Ok(Json(ApiResponse::ok(serde_json::json!({
        "id": crate::db::text(&updated, "id"),
        "itemId": crate::db::opt_text(&updated, "item_id"),
        "status": crate::db::opt_text(&updated, "status").unwrap_or(status),
        "message": message,
    }))))
}

/// `POST /api/share/items/:id/return` — đánh dấu một yêu cầu mượn là đã trả.
/// Chỉ chủ sở hữu tài nguyên gọi được.
pub async fn return_item(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Path(id): Path<String>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let user = authenticated_user(user)?;

    let item = crate::db::query(DB_ITEM_BY_ID)
        .bind(id.as_str())
        .fetch_optional(pool.db())
        .await
        .map_err(|e| AppError::Internal(format!("failed to read shared item: {e}")))?;

    let item = match item {
        Some(r) => r,
        None => return Err(AppError::NotFound("Tài nguyên không tồn tại".to_string())),
    };

    if crate::db::text(&item, "owner_id") != user.id {
        return Err(AppError::Forbidden("Chỉ chủ sở hữu mới có thể xác nhận nhận lại.".to_string()));
    }

    let updated = crate::db::query(DB_RETURN_REQUEST)
        .bind(id.as_str())
        .fetch_optional(pool.db())
        .await
        .map_err(|e| AppError::Internal(format!("failed to return item: {e}")))?;

    let returned = updated.is_some();
    if returned {
        if let Err(e) = crate::db::query(DB_RELEASE_ITEM)
            .bind(id.as_str())
            .bind(user.id.as_str())
            .execute(pool.db())
            .await
        {
            tracing::warn!("Không trả shared_item {id} về 'available': {e}");
        }
    }
    let requester_id = updated
        .as_ref()
        .and_then(|row| crate::db::opt_text(row, "requester_id"));

    Ok(Json(ApiResponse::ok(serde_json::json!({
        "returned": returned,
        "requesterId": requester_id,
        "message": if returned {
            "Đã xác nhận nhận lại tài nguyên."
        } else {
            "Không có yêu cầu mượn đang chờ cho tài nguyên này."
        },
    }))))
}