// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

use crate::common::auth::{optional_user, AuthUser};
use crate::common::error::AppError;
use crate::common::response::ApiResponse;
use crate::db::pool::DbPool;
use axum::extract::{Extension, Query, State};
use axum::Json;
use serde::Deserialize;
use serde_json::Value;

#[derive(Debug, Clone, Deserialize)]
pub struct TrackEventBody {
    pub event_type: String,
    pub metadata: Option<Value>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct StatsQuery {}

#[derive(Debug, Clone, Deserialize)]
pub struct EducationStatsQuery {
    pub year: Option<i64>,
    pub region: Option<String>,
}

const DB_INSERT_EVENT: &str = r#"
INSERT INTO user_events (user_id, event_type, metadata, created_at)
VALUES ($1::uuid,$2,$3::jsonb,NOW())
RETURNING id::text AS id, user_id::text AS user_id, event_type, created_at::text AS created_at
"#;

const DB_GLOBAL_STATS: &str = r#"
SELECT
    (SELECT COUNT(*) FROM users) AS total_users,
    (SELECT COUNT(*) FROM locations) AS total_locations,
    (SELECT COUNT(*) FROM learning_materials) AS total_materials
"#;

const DB_EDUCATION_STATS: &str = r#"
SELECT id, region, province, district, metric_type, metric_value, year, source,
       CAST(created_at AS TEXT) AS created_at
FROM education_stats
WHERE TRUE
ORDER BY year DESC, region, metric_type
"#;

fn sql_text(value: &str) -> String {
    value.replace('\'', "''")
}

pub async fn track_event(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Json(body): Json<TrackEventBody>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let user_id = optional_user(user)
        .ok()
        .flatten()
        .map(|u| u.id)
        .or_else(|| {
            body.metadata.as_ref().and_then(|m| {
                m.get("userId")
                    .cloned()
                    .and_then(|v| v.as_str().map(|s| s.to_string()))
            })
        });

    let row = crate::db::query(DB_INSERT_EVENT)
        .bind(user_id.as_deref())
        .bind(&body.event_type)
        .bind(body.metadata.as_ref().map(|m| m.to_string()).unwrap_or_default())
        .fetch_one(pool.db())
        .await
        .map_err(|e| AppError::Internal(format!("failed to track event: {e}")))?;

    let result = serde_json::json!({
        "tracked": true,
        "event_type": body.event_type,
        "user_id": crate::db::opt_text(&row, "user_id"),
        "id": crate::db::text(&row, "id"),
    });
    Ok(Json(ApiResponse::ok(result)))
}

pub async fn get_stats(
    State(pool): State<DbPool>,
    _query: Query<StatsQuery>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let row = crate::db::query(DB_GLOBAL_STATS)
        .fetch_one(pool.db())
        .await
        .map_err(|e| AppError::Internal(format!("failed to read global stats: {e}")))?;

    let result = serde_json::json!({
        "total_users": crate::db::int(&row, "total_users"),
        "total_locations": crate::db::int(&row, "total_locations"),
        "total_materials": crate::db::int(&row, "total_materials"),
        "system_ready": "100%",
    });
    Ok(Json(ApiResponse::ok(result)))
}

pub async fn get_education_stats(
    State(pool): State<DbPool>,
    Query(q): Query<EducationStatsQuery>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let filters: Vec<String> = vec![
        q.year.map(|y| format!("year = {y}")),
        q.region.as_ref().map(|r| format!("region = '{}'", sql_text(r))),
    ]
    .into_iter()
    .filter(|v| v.is_some())
    .map(|v| v.unwrap())
    .collect();

    let mut sql = DB_EDUCATION_STATS.to_string();
    if !filters.is_empty() {
        sql = sql.replace("WHERE TRUE", &format!("WHERE {}", filters.join(" AND ")));
    }

    let rows = crate::db::query(&sql)
        .fetch_all(pool.db())
        .await
        .map_err(|e| AppError::Internal(format!("failed to read education stats: {e}")))?;

    let items: Vec<Value> = rows
        .into_iter()
        .map(|row| {
            serde_json::json!({
                "id": crate::db::int(&row, "id"),
                "region": crate::db::opt_text(&row, "region"),
                "province": crate::db::opt_text(&row, "province"),
                "district": crate::db::opt_text(&row, "district"),
                "metric_type": crate::db::opt_text(&row, "metric_type"),
                "metric_value": crate::db::opt_text(&row, "metric_value")
                    .and_then(|s| s.parse::<f64>().ok()),
                "year": crate::db::opt_int(&row, "year"),
                "source": crate::db::opt_text(&row, "source"),
                "created_at": crate::db::opt_text(&row, "created_at"),
            })
        })
        .collect();

    Ok(Json(ApiResponse::ok(serde_json::json!({
        "items": items,
        "total": items.len() as i64,
    }))))
}