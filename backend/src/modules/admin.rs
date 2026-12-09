//! Admin module — `/api/admin/*`: dashboard stats, user management (list,
//! detail, status changes, soft-delete/restore), pending content review,
//! data-quality report, question-gaps report and auto-scheduler health.
//!
//! Mirrors `backend/src/modules/admin/admin.controller.ts` +
//! `admin.service.ts`. Every route requires the `admin`/`moderator` role
//! (`@Roles(ADMIN, MODERATOR)` in the old backend) — the `AuthLayer` inserts
//! an `AuthUser` and this module checks the role itself.
//!
//! All SQL uses the runtime API (`query!` requires a live DB at compile time).

use crate::common::auth::{authenticated_user, AuthUser};
use crate::common::error::AppError;
use crate::common::response::ApiResponse;
use crate::db::pool::DbPool;
use crate::modules::proxy::{proxy_get_aiservice, proxy_to_ai_service};
use sqlx::Row;
use axum::extract::{Extension, Path, Query, State};
use axum::Json;
use serde::{Deserialize, Serialize};


// ---------------------------------------------------------------------------
// SQL statements
// ---------------------------------------------------------------------------

/// `GET /api/admin/dashboard` — the summary stats (all counters in one query).
const DB_SELECT_STATS: &str = r#"
    SELECT (SELECT COUNT(*) FROM users) AS total_users,
           (SELECT COUNT(*) FROM donation_campaigns WHERE status = 'active') AS active_campaigns,
           (SELECT COUNT(*) FROM scholarships WHERE deleted_at IS NULL) AS total_scholarships,
           (SELECT COUNT(*) FROM events WHERE status = 'upcoming') AS upcoming_events,
           (SELECT COUNT(*) FROM users WHERE status = 'pending') AS pending_user_verifications,
           (SELECT COUNT(*) FROM donation_campaigns WHERE status = 'pending') AS pending_campaign_approvals,
           (SELECT COUNT(*) FROM scholarships WHERE status = 'pending') AS pending_scholarship_approvals,
           (SELECT COUNT(*) FROM events WHERE status = 'pending') AS pending_event_approvals
"#;

/// `SELECT id, email, full_name, role, status, created_at, last_login,
/// updated_at` from the users table (no filters, no order): used by the user
/// list and the per-user filters.
const DB_SELECT_USER: &str = r#"
    SELECT id, email, full_name, role::text AS role, status::text AS status,
           CAST(created_at AS TEXT) AS created_at,
           CAST(last_login AS TEXT) AS last_login
    FROM users
    WHERE deleted_at IS NULL
"#;

const DB_SELECT_USER_BY_ID: &str = r#"
    SELECT id, email, full_name, role::text AS role, status::text AS status,
           CAST(created_at AS TEXT) AS created_at,
           CAST(last_login AS TEXT) AS last_login,
           CAST(updated_at AS TEXT) AS updated_at
    FROM users WHERE id::text = $1
"#;

const DB_SELECT_PENDING_EVENT: &str = r#"
    SELECT id, title, address, CAST(start_date AS TEXT) AS start_date,
           CAST(end_date AS TEXT) AS end_date
    FROM events WHERE status = 'pending'
"#;

const DB_SELECT_PENDING_CAMPAIGN: &str = r#"
    SELECT id, title, address, CAST(start_date AS TEXT) AS start_date
    FROM donation_campaigns WHERE status = 'pending'
"#;

const DB_SELECT_PENDING_SCHOLARSHIP: &str = r#"
    SELECT id, title, provider, CAST(deadline AS TEXT) AS deadline
    FROM scholarships WHERE status = 'pending'
"#;

const DB_UPDATE_USER_STATUS: &str = r#"
    UPDATE users SET status = $1, updated_at = NOW()
    WHERE id::text = $2
    RETURNING id, status::text AS status, CAST(updated_at AS TEXT) AS updated_at
"#;

const DB_UPDATE_USER_ROLE: &str = r#"
    UPDATE users SET role = $1::user_role_enum, updated_at = NOW()
    WHERE id::text = $2
    RETURNING id, email, full_name, role::text AS role, status::text AS status,
              CAST(updated_at AS TEXT) AS updated_at
"#;

const DB_SOFT_DELETE_USER: &str = r#"
    UPDATE users SET deleted_at = NOW(), updated_at = NOW()
    WHERE id::text = $1
    RETURNING id, CAST(deleted_at AS TEXT) AS deleted_at
"#;

const DB_RESTORE_USER: &str = r#"
    UPDATE users SET deleted_at = NULL, updated_at = NOW()
    WHERE id::text = $1
    RETURNING id, CAST(deleted_at AS TEXT) AS deleted_at
"#;

const DB_INSERT_AUDIT_LOG: &str = r#"
    INSERT INTO audit_logs (user_id, action, resource, resource_id, old_data, new_data)
    VALUES ($1::uuid,$2,$3,$4::uuid,$5::jsonb,$6::jsonb)
"#;

// ---------------------------------------------------------------------------
// Request / response shapes
// ---------------------------------------------------------------------------

#[derive(Debug, Clone, Deserialize)]
pub struct AdminUserQuery {
    pub page: Option<i64>,
    pub limit: Option<i64>,
    pub search: Option<String>,
    pub role: Option<String>,
    pub status: Option<String>,
}

#[derive(Debug, Clone, Serialize)]
pub struct AdminStats {
    pub total_users: i64,
    pub active_campaigns: i64,
    pub pending_verifications: i64,
    pub total_scholarships: i64,
    pub upcoming_events: i64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct UpdateUserStatusForm {
    pub status: String,
    pub reason: Option<String>,
}

/// `PATCH /api/admin/users/{id}` — đổi vai trò (và/hoặc trạng thái) một người
/// dùng. Hành động nhạy cảm: FE phải confirm trước khi gửi.
#[derive(Debug, Clone, Deserialize)]
pub struct UpdateUserForm {
    pub role: Option<String>,
    pub status: Option<String>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct QuestionGapsQuery {
    pub limit: Option<i64>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct ContentQuery {
    pub r#type: String,
}

/// `PATCH /api/admin/content/{type}/{id}` — duyệt / từ chối nội dung chờ duyệt.
#[derive(Debug, Clone, Deserialize)]
pub struct ContentStatusForm {
    pub status: String,
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

/// Escape a fragment of user text so it cannot break the SQL mask (single
/// quotes double up; the mask is a literal-escaped string, never a bind).
fn esc_sql(v: &str) -> String {
    v.replace('\'', "''")
}

/// Filter a users-list query (search / role / status) into an `WHERE ... AND
/// ...` mask that is appended to `DB_SELECT_USER` — the filters are compiled
/// into the SQL text (never `.bind()` in a loop).
fn filter_clause(fields: &AdminUserQuery) -> String {
    let mut masks: Vec<String> = Vec::new();

    if let Some(search) = fields.search.as_ref().filter(|v| !v.trim().is_empty()) {
        let s = esc_sql(search);
        masks.push(format!("(LOWER(email) LIKE LOWER('%{}%') OR LOWER(full_name) LIKE LOWER('%{}%'))", s, s));
    }
    if let Some(role) = fields.role.as_ref().filter(|v| !v.trim().is_empty()) {
        masks.push(format!("role = '{}'", esc_sql(role)));
    }
    if let Some(status) = fields.status.as_ref().filter(|v| !v.trim().is_empty()) {
        masks.push(format!("status = '{}'", esc_sql(status)));
    }

    // `DB_SELECT_USER` already restricts to `deleted_at IS NULL`; this clause
    // is appended after the derived table (`FROM (...) u <here>`), so it must
    // be a full `WHERE ...` (or empty) — never a bare `AND ...`.
    let clause = masks.join(" AND ");
    if clause.is_empty() { String::new() } else { format!("WHERE {}", clause) }
}

// ---------------------------------------------------------------------------
// Admin dashboard
// ---------------------------------------------------------------------------

/// `GET /api/admin/dashboard` — the admin dashboard statistics.
pub async fn get_stats(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
) -> Result<Json<ApiResponse<AdminStats>>, AppError> {
    let user = authenticated_user(user)?;
    crate::common::auth::require_admin_db(pool.db(), &user).await?;
    let row = crate::db::query(DB_SELECT_STATS)
        .fetch_one(pool.db())
        .await
        .map_err(AppError::from)?;

    let pending_verifications = crate::db::int(&row, "pending_user_verifications")
        + crate::db::int(&row, "pending_campaign_approvals")
        + crate::db::int(&row, "pending_scholarship_approvals")
        + crate::db::int(&row, "pending_event_approvals");

    Ok(Json(ApiResponse::ok(AdminStats {
        total_users: crate::db::int(&row, "total_users"),
        active_campaigns: crate::db::int(&row, "active_campaigns"),
        pending_verifications,
        total_scholarships: crate::db::int(&row, "total_scholarships"),
        upcoming_events: crate::db::int(&row, "upcoming_events"),
    })))
}

// ---------------------------------------------------------------------------
// User management (list / detail / status / soft-delete / restore)
// ---------------------------------------------------------------------------

/// `GET /api/admin/users` — the user list with search + role + status filters
/// and pagination (the old backend's `AdminService.findAllUsers()`).
pub async fn get_users(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Query(q): Query<AdminUserQuery>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let user = authenticated_user(user)?;
    crate::common::auth::require_admin_db(pool.db(), &user).await?;
    let page = q.page.unwrap_or(1).max(1);
    let limit = q.limit.unwrap_or(10).clamp(1, 100);
    let offset = (page - 1) * limit;

    // The user list for the frontend shows active rows only.
    let where_clause = filter_clause(&q);

    let list_sql = format!(
        "SELECT * FROM ({}) u {} ORDER BY created_at DESC LIMIT $1 OFFSET $2",
        DB_SELECT_USER,
        where_clause,
    );

    let total_sql = format!(
        "SELECT COUNT(*) AS total FROM ({}) u {}",
        DB_SELECT_USER, where_clause
    );

    let total_row = crate::db::query(total_sql.as_str())
        .fetch_one(pool.db())
        .await
        .map_err(AppError::from)?;
    let total = crate::db::int(&total_row, "total");

    let rows = crate::db::query(&list_sql)
        .bind(&limit)
        .bind(&offset)
        .fetch_all(pool.db())
        .await
        .map_err(AppError::from)?;

    let users: Vec<serde_json::Value> = rows
        .iter()
        .map(|row| serde_json::json!({
            "id": crate::db::text(&row, "id"),
            "email": crate::db::text(&row, "email"),
            "full_name": crate::db::opt_text(&row, "full_name"),
            "role": crate::db::text(&row, "role"),
            "status": crate::db::text(&row, "status"),
            "created_at": crate::db::text(&row, "created_at"),
            "last_login": crate::db::opt_text(&row, "last_login"),
        }))
        .collect();

    Ok(Json(ApiResponse::ok(serde_json::json!({
        "items": users,
        "meta": {
            "total": total,
            "page": page,
            "limit": limit,
            "total_pages": ((total + limit - 1) / limit).max(1),
        },
    }))))
}

/// `GET /api/admin/users/:id` — the user detail (old backend `findOneUser`).
pub async fn get_user_by_id(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Path(id): Path<String>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let user = authenticated_user(user)?;
    crate::common::auth::require_admin_db(pool.db(), &user).await?;
    let row = crate::db::query(DB_SELECT_USER_BY_ID)
        .bind(&id)
        .fetch_optional(pool.db())
        .await
        .map_err(AppError::from)?;

    match row {
        Some(row) => Ok(Json(ApiResponse::ok(serde_json::json!({
            "id": crate::db::text(&row, "id"),
            "email": crate::db::text(&row, "email"),
            "full_name": crate::db::opt_text(&row, "full_name"),
            "role": crate::db::text(&row, "role"),
            "status": crate::db::text(&row, "status"),
            "created_at": crate::db::text(&row, "created_at"),
            "last_login": crate::db::opt_text(&row, "last_login"),
            "updated_at": crate::db::opt_text(&row, "updated_at"),
        })))),
        None => Err(AppError::NotFound(format!(
            "Không tìm thấy người dùng."
        ))),
    }
}

/// `PUT /api/admin/users/:id/status` — ban / unban a user (`admin`, `moderator`
/// only, old backend `updateUserStatus`).
#[axum::debug_handler]
pub async fn update_user_status(
    State(pool): State<DbPool>,
    Path(id): Path<String>,
    user: Option<Extension<AuthUser>>,
    Json(form): Json<UpdateUserStatusForm>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let user = authenticated_user(user)?;
    crate::common::auth::require_admin_db(pool.db(), &user).await?;

    let valid_status = matches!(form.status.as_str(), "active" | "inactive" | "banned" | "pending");
    if !valid_status {
        return Err(AppError::BadRequest(
            "Trạng thái không hợp lệ (active, inactive, banned, pending)".to_string(),
        ));
    }

    let row = crate::db::query(DB_UPDATE_USER_STATUS)
        .bind(&form.status)
        .bind(&id)
        .fetch_one(pool.db())
        .await
        .map_err(AppError::from)?;

    log_user_action(&pool, &user, "UPDATE_USER_STATUS", &id, form.status.as_str(), form.reason.as_deref())
        .await
        .map_err(AppError::from)?;

    Ok(Json(ApiResponse::ok(serde_json::json!({
        "id": crate::db::text(&row, "id"),
        "status": crate::db::text(&row, "status"),
        "updated_at": crate::db::text(&row, "updated_at"),
    }))))
}

/// Đọc danh sách vai trò thực tế từ `user_role_enum` trên DB đang chạy.
///
/// Production có lúc đã chạy `consolidate_user_roles.sql` (6 vai trò) và có lúc
/// chưa (12 vai trò), nên không thể hard-code một danh sách — kiểm theo enum thật
/// để trả 400 rõ ràng thay vì 500 `invalid input value for enum`.
async fn allowed_roles(pool: &sqlx::PgPool) -> Result<Vec<String>, AppError> {
    let rows = crate::db::query(
        "SELECT e.enumlabel::text AS label FROM pg_enum e \
         JOIN pg_type t ON t.oid = e.enumtypid \
         WHERE t.typname = 'user_role_enum' ORDER BY e.enumsortorder",
    )
    .fetch_all(pool)
    .await
    .map_err(AppError::from)?;
    let roles = rows
        .iter()
        .map(|row| crate::db::text(row, "label"))
        .filter(|label| !label.is_empty())
        .collect::<Vec<_>>();
    if roles.is_empty() {
        // Không đọc được enum (quyền hạn chế?) → dùng bộ mặc định an toàn.
        Ok(vec![
            "student".to_string(),
            "teacher".to_string(),
            "mentor".to_string(),
            "volunteer".to_string(),
            "sponsor".to_string(),
            "moderator".to_string(),
            "admin".to_string(),
            "guest".to_string(),
        ])
    } else {
        Ok(roles)
    }
}

/// `GET /api/admin/user-roles` — danh sách vai trò thực tế đang có trong
/// `user_role_enum`, để trang quản lý người dùng dựng select đúng (production có
/// thể đã chạy `consolidate_user_roles.sql` — 6 vai trò — hoặc chưa — 12 vai trò).
pub async fn list_user_roles(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let user = authenticated_user(user)?;
    crate::common::auth::require_admin_db(pool.db(), &user).await?;
    let roles = allowed_roles(pool.db()).await?;
    Ok(Json(ApiResponse::ok(serde_json::json!({ "roles": roles }))))
}

/// `PATCH /api/admin/users/{id}` — đổi vai trò và/hoặc trạng thái người dùng
/// (admin/moderator). Tập vai trò khớp `user_role_enum` của schema.
#[axum::debug_handler]
pub async fn update_user(
    State(pool): State<DbPool>,
    Path(id): Path<String>,
    user: Option<Extension<AuthUser>>,
    Json(form): Json<UpdateUserForm>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let user = authenticated_user(user)?;
    crate::common::auth::require_admin_db(pool.db(), &user).await?;

    let role = form
        .role
        .as_deref()
        .map(|r| r.trim().to_lowercase())
        .filter(|r| !r.is_empty());

    if let Some(role) = role.as_deref() {
        let valid_roles = allowed_roles(pool.db()).await?;
        if !valid_roles.iter().any(|r| r == role) {
            return Err(AppError::BadRequest(format!(
                "Vai trò không hợp lệ: {role}"
            )));
        }
    }

    let row = match role {
        Some(role) => {
            let row = crate::db::query(DB_UPDATE_USER_ROLE)
                .bind(&role)
                .bind(&id)
                .fetch_optional(pool.db())
                .await
                .map_err(AppError::from)?
                .ok_or_else(|| AppError::NotFound("Không tìm thấy người dùng.".to_string()))?;
            let new_role = crate::db::text(&row, "role");
            log_user_action(&pool, &user, "UPDATE_USER_ROLE", &id, &new_role, None)
                .await
                .map_err(AppError::from)?;
            row
        }
        None => crate::db::query(DB_SELECT_USER_BY_ID)
            .bind(&id)
            .fetch_optional(pool.db())
            .await
            .map_err(AppError::from)?
            .ok_or_else(|| AppError::NotFound("Không tìm thấy người dùng.".to_string()))?,
    };

    // Đổi status (nếu gửi kèm) qua đúng đường ban/unban đã có.
    if let Some(status) = form.status.as_deref().filter(|s| !s.trim().is_empty()) {
        let status = status.trim().to_lowercase();
        if !matches!(status.as_str(), "active" | "inactive" | "banned" | "pending") {
            return Err(AppError::BadRequest(
                "Trạng thái không hợp lệ (active, inactive, banned, pending)".to_string(),
            ));
        }
        crate::db::query(DB_UPDATE_USER_STATUS)
            .bind(&status)
            .bind(&id)
            .execute(pool.db())
            .await
            .map_err(AppError::from)?;
        log_user_action(&pool, &user, "UPDATE_USER_STATUS", &id, &status, None)
            .await
            .map_err(AppError::from)?;
    }

    Ok(Json(ApiResponse::ok(serde_json::json!({
        "id": crate::db::text(&row, "id"),
        "email": crate::db::text(&row, "email"),
        "full_name": crate::db::opt_text(&row, "full_name"),
        "role": crate::db::text(&row, "role"),
        "status": if let Some(status) = form.status.as_deref().filter(|s| !s.trim().is_empty()) {
            serde_json::Value::String(status.trim().to_lowercase())
        } else {
            serde_json::Value::String(crate::db::text(&row, "status"))
        },
        "message": "Đã cập nhật người dùng.",
    }))))
}

/// `DELETE /api/admin/users/:id` — soft delete the user (old backend
/// `softDeleteUser`).
pub async fn soft_delete_user(
    State(pool): State<DbPool>,
    Path(id): Path<String>,
    user: Option<Extension<AuthUser>>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let user = authenticated_user(user)?;
    crate::common::auth::require_admin_db(pool.db(), &user).await?;

    let deleted = crate::db::query(DB_SOFT_DELETE_USER)
        .bind(&id)
        .fetch_one(pool.db())
        .await
        .map_err(AppError::from)?;

    log_user_action(&pool, &user, "SOFT_DELETE_USER", &id, "deleted", None)
        .await
        .map_err(AppError::from)?;

    Ok(Json(ApiResponse::ok(serde_json::json!({
        "message": "Xả mềm người dùng thành công.",
        "id": crate::db::text(&deleted, "id"),
    }))))
}

/// `POST /api/admin/users/:id/restore` — restore a soft-deleted user (old
/// backend `restoreUser`).
pub async fn restore_user(
    State(pool): State<DbPool>,
    Path(id): Path<String>,
    user: Option<Extension<AuthUser>>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let user = authenticated_user(user)?;
    crate::common::auth::require_admin_db(pool.db(), &user).await?;

    let restored = crate::db::query(DB_RESTORE_USER)
        .bind(&id)
        .fetch_one(pool.db())
        .await
        .map_err(AppError::from)?;

    log_user_action(&pool, &user, "RESTORE_USER", &id, "active", None)
        .await
        .map_err(AppError::from)?;

    Ok(Json(ApiResponse::ok(serde_json::json!({
        "message": "Khôi phục người dùng thành công.",
        "id": crate::db::text(&restored, "id"),
    }))))
}

/// Log an admin management action (the old `AuditLogService.log`).
async fn log_user_action(
    pool: &DbPool,
    user: &AuthUser,
    action: &str,
    resource_id: &str,
    status: &str,
    reason: Option<&str>,
) -> Result<(), AppError> {
    let resource = "user";
    let old_data = serde_json::json!({});
    let new_data = serde_json::json!({ "action": action, "status": status, "reason": reason });

    crate::db::query(DB_INSERT_AUDIT_LOG)
        .bind(&user.id)
        .bind(action)
        .bind(resource)
        .bind(&resource_id)
        .bind(&old_data)
        .bind(&new_data)
        .execute(pool.db())
        .await
        .map_err(AppError::from)?;

    Ok(())
}

// ---------------------------------------------------------------------------
// Content review (pending items)
// ---------------------------------------------------------------------------

/// `GET /api/admin/content/pending?type=` — the pending content list (`event`,
/// `campaign`, `scholarship`).
pub async fn get_pending_content(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Query(q): Query<ContentQuery>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let user = authenticated_user(user)?;
    crate::common::auth::require_admin_db(pool.db(), &user).await?;
    let (items, total) = match q.r#type.as_str() {
        "event" => {
            let rows = crate::db::query(DB_SELECT_PENDING_EVENT)
                .fetch_all(pool.db())
                .await
                .map_err(AppError::from)?;
            let total = rows.len() as i64;
            let items: Vec<serde_json::Value> = rows
                .iter()
                .map(|row| serde_json::json!({
                    "id": crate::db::text(&row, "id"),
                    "title": crate::db::text(&row, "title"),
                    "address": crate::db::opt_text(&row, "address"),
                    "start_date": crate::db::opt_text(&row, "start_date"),
                    "end_date": crate::db::opt_text(&row, "end_date"),
                }))
                .collect();
            (items, total)
        }
        "campaign" => {
            let rows = crate::db::query(DB_SELECT_PENDING_CAMPAIGN)
                .fetch_all(pool.db())
                .await
                .map_err(AppError::from)?;
            let total = rows.len() as i64;
            let items: Vec<serde_json::Value> = rows
                .iter()
                .map(|row| serde_json::json!({
                    "id": crate::db::text(&row, "id"),
                    "title": crate::db::text(&row, "title"),
                    "address": crate::db::opt_text(&row, "address"),
                    "start_date": crate::db::opt_text(&row, "start_date"),
                }))
                .collect();
            (items, total)
        }
        "scholarship" => {
            let rows = crate::db::query(DB_SELECT_PENDING_SCHOLARSHIP)
                .fetch_all(pool.db())
                .await
                .map_err(AppError::from)?;
            let total = rows.len() as i64;
            let items: Vec<serde_json::Value> = rows
                .iter()
                .map(|row| serde_json::json!({
                    "id": crate::db::text(&row, "id"),
                    "title": crate::db::text(&row, "title"),
                    "provider": crate::db::opt_text(&row, "provider"),
                    "deadline": crate::db::opt_text(&row, "deadline"),
                }))
                .collect();
            (items, total)
        }
        _ => return Err(AppError::BadRequest("Loại nội dung không hợp lệ.".to_string())),
    };

    Ok(Json(ApiResponse::ok(serde_json::json!({
        "type": q.r#type,
        "items": items,
        "count": total,
    }))))
}

/// `PATCH /api/admin/content/{type}/{id}` — duyệt (`active`) hoặc từ chối
/// (`rejected`) một mục đang chờ duyệt: event | campaign | scholarship.
pub async fn update_content_status(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Path((kind, id)): Path<(String, String)>,
    Json(form): Json<ContentStatusForm>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let user = authenticated_user(user)?;
    crate::common::auth::require_admin_db(pool.db(), &user).await?;

    let status = match form.status.as_str() {
        "active" | "approved" | "published" => "active",
        "rejected" | "declined" => "rejected",
        "pending" => "pending",
        _ => {
            return Err(AppError::BadRequest(
                "Trạng thái không hợp lệ (active | rejected | pending).".to_string(),
            ))
        }
    };

    let (table, title_col) = match kind.as_str() {
        "event" => ("events", "title"),
        "campaign" => ("donation_campaigns", "title"),
        "scholarship" => ("scholarships", "title"),
        _ => {
            return Err(AppError::BadRequest(
                "Loại nội dung không hợp lệ (event | campaign | scholarship).".to_string(),
            ))
        }
    };

    let sql = format!(
        "UPDATE {} SET status = $1, updated_at = NOW() WHERE id::text = $2 RETURNING id::text AS id, {} AS title",
        table, title_col
    );

    let row = crate::db::query(&sql)
        .bind(status)
        .bind(&id)
        .fetch_optional(pool.db())
        .await
        .map_err(AppError::from)?
        .ok_or_else(|| AppError::NotFound("Nội dung không tồn tại.".to_string()))?;

    Ok(Json(ApiResponse::ok(serde_json::json!({
        "id": crate::db::text(&row, "id"),
        "title": crate::db::text(&row, "title"),
        "type": kind,
        "status": status,
        "message": if status == "active" { "Đã duyệt nội dung." } else { "Đã cập nhật trạng thái." },
    }))))
}

// ---------------------------------------------------------------------------
// AI reports (it delegates to the ai-service; the response is passed through)
// ---------------------------------------------------------------------------

/// `POST /api/admin/data-quality/report` — proxy to the ai-service
/// `dataQualityReport` (`POST /api/ai/data/quality/report`).
pub async fn data_quality_report(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Json(body): Json<serde_json::Value>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let user = authenticated_user(user)?;
    crate::common::auth::require_admin_db(pool.db(), &user).await?;

    let report = proxy_to_ai_service("/api/ai/data/quality/report", body).await?;

    Ok(Json(ApiResponse::ok(report)))
}

/// `GET /api/admin/question-gaps` — proxy to the ai-service
/// `GET /api/ai/analytics/question-gaps`.
pub async fn get_question_gaps(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Query(q): Query<QuestionGapsQuery>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let user = authenticated_user(user)?;
    crate::common::auth::require_admin_db(pool.db(), &user).await?;

    let path = if q.limit.is_some() {
        format!("/api/ai/analytics/question-gaps?limit={}", q.limit.unwrap_or(10000))
    } else {
        "/api/ai/analytics/question-gaps".to_string()
    };

    let gaps = proxy_get_aiservice(&path).await?;

    Ok(Json(ApiResponse::ok(gaps)))
}

/// \(

/// `GET /api/admin/auto-scheduler/health` — proxy to the ai-service
/// `GET /api/ai/auto/health`.
pub async fn get_auto_scheduler_health(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let user = authenticated_user(user)?;
    crate::common::auth::require_admin_db(pool.db(), &user).await?;
    let health = proxy_get_aiservice("/api/ai/auto/health").await?;

    Ok(Json(ApiResponse::ok(health)))
}

/// `POST /api/admin/crawl-map` — the map crawler is still handled by the NestJS
/// module until the Rust `crawler` module is ported; return a degraded ack so
/// the Frontend never sees a 502. (`/api/admin/crawl-map` is also a maintenance
/// endpoint: it runs `crawlerService.crawlNationwide()` on demand.)
pub async fn crawl_map(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let user = authenticated_user(user)?;
    crate::common::auth::require_admin_db(pool.db(), &user).await?;

    Ok(Json(ApiResponse::ok(serde_json::json!({
        "message": "Crawl is handled by the crawler module (degraded).",
        "degraded": true,
    }))))
}
// ---------------------------------------------------------------------------
// Analytics (real counts + provenance)
// ---------------------------------------------------------------------------

const DB_ANALYTICS_CONTENT_COUNTS: &str = r#"
SELECT
    (SELECT COUNT(*) FROM users WHERE deleted_at IS NULL)                   AS users,
    (SELECT COUNT(*) FROM map_points WHERE deleted_at IS NULL)              AS map_points,
    (SELECT COUNT(*) FROM locations)                                       AS locations,
    (SELECT COUNT(*) FROM scholarships WHERE deleted_at IS NULL)            AS scholarships,
    (SELECT COUNT(*) FROM events)                                          AS events,
    (SELECT COUNT(*) FROM donation_campaigns)                              AS campaigns,
    (SELECT COUNT(*) FROM donations)                                       AS donations,
    (SELECT COUNT(*) FROM posts)                                           AS posts,
    (SELECT COUNT(*) FROM learning_materials WHERE deleted_at IS NULL)      AS materials,
    (SELECT COUNT(*) FROM internships)                                     AS internships,
    (SELECT COUNT(*) FROM jobs)                                            AS jobs,
    (SELECT COUNT(*) FROM opportunities)                                    AS opportunities
"#;

const DB_ANALYTICS_POI_BY_CATEGORY: &str = r#"
SELECT COALESCE(type_id, 0) AS type_id, COUNT(*) AS c
FROM map_points WHERE deleted_at IS NULL
GROUP BY COALESCE(type_id, 0) ORDER BY c DESC
"#;

const DB_ANALYTICS_SOURCE_COVERAGE: &str = r#"
SELECT
    (SELECT COUNT(*) FROM map_points WHERE deleted_at IS NULL) AS poi_total,
    (SELECT COUNT(*) FROM map_points WHERE deleted_at IS NULL
       AND to_jsonb(map_points)->>'source_url' IS NOT NULL) AS poi_sourced,
    (SELECT COUNT(*) FROM locations) AS loc_total,
    (SELECT COUNT(*) FROM locations WHERE source_url IS NOT NULL) AS loc_sourced,
    (SELECT COUNT(*) FROM scholarships WHERE deleted_at IS NULL) AS sch_total,
    (SELECT COUNT(*) FROM scholarships WHERE deleted_at IS NULL
       AND source_url IS NOT NULL) AS sch_sourced,
    (SELECT COUNT(*) FROM education_stats) AS edu_total,
    (SELECT COUNT(*) FROM education_stats WHERE source IS NOT NULL AND source <> '') AS edu_sourced
"#;

const DB_ANALYTICS_DAILY: &str = r#"
SELECT CAST(created_at AS DATE)::text AS day, COUNT(*) AS c
FROM (
    SELECT created_at FROM posts
    UNION ALL
    SELECT created_at FROM donations
    UNION ALL
    SELECT created_at FROM learning_materials
) t
WHERE created_at >= NOW() - INTERVAL '30 days'
GROUP BY 1 ORDER BY 1
"#;

const DB_ANALYTICS_ROLES: &str = r#"
SELECT role::text AS role, COUNT(*) AS c FROM users
WHERE deleted_at IS NULL GROUP BY 1 ORDER BY c DESC
"#;

/// `GET /api/admin/analytics` — thống kê vận hành từ dữ liệu THẬT.
/// Mỗi nhóm trả kèm provenance: bao nhiêu bản ghi có nguồn / tổng.
pub async fn get_analytics(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let user = authenticated_user(user)?;
    crate::common::auth::require_admin_db(pool.db(), &user).await?;

    let counts = crate::db::query(DB_ANALYTICS_CONTENT_COUNTS)
        .fetch_one(pool.db())
        .await
        .map_err(AppError::from)?;

    let coverage = crate::db::query(DB_ANALYTICS_SOURCE_COVERAGE)
        .fetch_one(pool.db())
        .await
        .map_err(AppError::from)?;

    let poi_rows = crate::db::query(DB_ANALYTICS_POI_BY_CATEGORY)
        .fetch_all(pool.db())
        .await
        .map_err(AppError::from)?;

    let role_rows = crate::db::query(DB_ANALYTICS_ROLES)
        .fetch_all(pool.db())
        .await
        .map_err(AppError::from)?;

    let daily_rows = crate::db::query(DB_ANALYTICS_DAILY)
        .fetch_all(pool.db())
        .await
        .unwrap_or_default();

    let categories: Vec<serde_json::Value> = poi_rows
        .iter()
        .map(|row| serde_json::json!({
            "type_id": crate::db::int(&row, "type_id"),
            "count": crate::db::int(&row, "c"),
        }))
        .collect();

    let roles: Vec<serde_json::Value> = role_rows
        .iter()
        .map(|row| serde_json::json!({
            "role": crate::db::text(&row, "role"),
            "count": crate::db::int(&row, "c"),
        }))
        .collect();

    let daily: Vec<serde_json::Value> = daily_rows
        .iter()
        .map(|row| serde_json::json!({
            "day": crate::db::opt_text(&row, "day"),
            "count": crate::db::int(&row, "c"),
        }))
        .collect();

    Ok(Json(ApiResponse::ok(serde_json::json!({
        "content": {
            "users": crate::db::int(&counts, "users"),
            "map_points": crate::db::int(&counts, "map_points"),
            "locations": crate::db::int(&counts, "locations"),
            "scholarships": crate::db::int(&counts, "scholarships"),
            "events": crate::db::int(&counts, "events"),
            "campaigns": crate::db::int(&counts, "campaigns"),
            "donations": crate::db::int(&counts, "donations"),
            "posts": crate::db::int(&counts, "posts"),
            "materials": crate::db::int(&counts, "materials"),
            "internships": crate::db::int(&counts, "internships"),
            "jobs": crate::db::int(&counts, "jobs"),
            "opportunities": crate::db::int(&counts, "opportunities"),
        },
        "provenance": {
            "poi": { "sourced": crate::db::int(&coverage, "poi_sourced"), "total": crate::db::int(&coverage, "poi_total") },
            "locations": { "sourced": crate::db::int(&coverage, "loc_sourced"), "total": crate::db::int(&coverage, "loc_total") },
            "scholarships": { "sourced": crate::db::int(&coverage, "sch_sourced"), "total": crate::db::int(&coverage, "sch_total") },
            "education_stats": { "sourced": crate::db::int(&coverage, "edu_sourced"), "total": crate::db::int(&coverage, "edu_total") },
        },
        "categories": categories,
        "roles": roles,
        "daily": daily,
    }))))
}
