// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

use crate::common::auth::{authenticated_user, AuthUser};
use crate::common::error::AppError;
use crate::common::response::ApiResponse;
use crate::db::pool::DbPool;
use sqlx::Row;
use axum::extract::{Extension, Query, State};
use axum::Json;
use serde::Deserialize;
use serde_json::Value;

const DB_SELECT_LOGS: &str = r#"
    SELECT a.id, a.user_id, a.action, a.resource, a.resource_id,
           a.old_data, a.new_data, a.ip_address, a.user_agent,
           CAST(a.created_at AS TEXT) AS created_at,
           u.full_name AS user_full_name, u.email AS user_email
    FROM audit_logs a
    LEFT JOIN users u ON u.id::text = a.user_id::text
    {where}
    ORDER BY a.created_at DESC
"#;

const DB_COUNT_LOGS: &str = r#"
    SELECT COUNT(*) FROM (
        SELECT a.id
        FROM audit_logs a
        LEFT JOIN users u ON u.id::text = a.user_id::text
        {where}
    ) t
"#;

#[derive(Debug, Clone, Deserialize)]
pub struct AuditLogQuery {
    pub page: Option<i64>,
    pub limit: Option<i64>,
    pub user_id: Option<String>,
    pub action: Option<String>,
    pub resource: Option<String>,
}

fn filter_clause(fields: &AuditLogQuery) -> String {
    let mut masks: Vec<String> = Vec::new();

    if let Some(user_id) = fields.user_id.as_ref().filter(|v| !v.trim().is_empty()) {
        masks.push(format!("a.user_id = '{}'", user_id.replace('\'', "''")));
    }
    if let Some(action) = fields.action.as_ref().filter(|v| !v.trim().is_empty()) {
        masks.push(format!("a.action = '{}'", action.replace('\'', "''")));
    }
    if let Some(resource) = fields.resource.as_ref().filter(|v| !v.trim().is_empty()) {
        masks.push(format!("a.resource = '{}'", resource.replace('\'', "''")));
    }

    let clause = masks.join(" AND ");
    if clause.is_empty() {
        String::new()
    } else {
        format!("WHERE {}", clause)
    }
}

pub async fn get_logs(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Query(q): Query<AuditLogQuery>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let user = authenticated_user(user)?;
    crate::common::auth::ensure_admin(&user)?;

    let page = q.page.unwrap_or(1).max(1);
    let limit = q.limit.unwrap_or(10).clamp(1, 100);
    let offset = (page - 1) * limit;

    let where_clause = filter_clause(&q);

    let list_sql = format!(
        "{} LIMIT $1 OFFSET $2",
        DB_SELECT_LOGS.replace("{where}", &where_clause),
    );

    let total_sql = format!(
        "{}",
        DB_COUNT_LOGS.replace("{where}", &where_clause),
    );

    let total = crate::db::query(total_sql.as_str())
        .fetch_one(pool.db())
        .await
        .map_err(AppError::from)?
        .get::<i64, &str>("count");

    let rows = crate::db::query(&list_sql)
        .bind(&limit)
        .bind(&offset)
        .fetch_all(pool.db())
        .await
        .map_err(AppError::from)?;

    let items: Vec<Value> = rows
        .iter()
        .map(|row| serde_json::json!({
            "id": crate::db::text(&row, "id"),
            "action": crate::db::text(&row, "action"),
            "resource": crate::db::opt_text(&row, "resource"),
            "resource_id": crate::db::opt_text(&row, "resource_id"),
            "old_data": crate::db::json(&row, "old_data"),
            "new_data": crate::db::json(&row, "new_data"),
            "ip_address": crate::db::opt_text(&row, "ip_address"),
            "user_agent": crate::db::opt_text(&row, "user_agent"),
            "created_at": crate::db::text(&row, "created_at"),
            "user": {
                "full_name": crate::db::opt_text(&row, "user_full_name"),
                "email": crate::db::opt_text(&row, "user_email"),
            },
        }))
        .collect();

    Ok(Json(ApiResponse::ok(serde_json::json!({
        "items": items,
        "meta": {
            "total": total,
            "page": page,
            "limit": limit,
            "total_pages": ((total + limit - 1) / limit).max(1),
        },
    }))))
}
