// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

use crate::common::auth::{authenticated_user, AuthUser};
use crate::common::error::AppError;
use crate::common::response::ApiResponse;
use crate::db::pool::DbPool;
use axum::extract::{Extension, State};
use axum::Json;
use serde::Deserialize;
use serde_json::Value;

const DB_CHALLENGES: &str = r#"
    SELECT CAST("gc"."id" AS TEXT) AS "id", "gc"."title", "gc"."description",
           "gc"."points_reward", "gc"."status",
           CAST("gc"."lat" AS DOUBLE PRECISION) AS "lat",
           CAST("gc"."lng" AS DOUBLE PRECISION) AS "lng", "gc"."address",
           CAST("gc"."created_at" AS TEXT) AS "created_at",
           COUNT("gca"."id") AS "participant_count"
    FROM "green_challenges" AS "gc"
    LEFT JOIN "green_challenge_activities" AS "gca"
           ON "gca"."challenge_id" = "gc"."id"
    WHERE "gc"."status" = 'active'
    GROUP BY "gc"."id", "gc"."title", "gc"."description", "gc"."points_reward",
             "gc"."status", "gc"."lat", "gc"."lng", "gc"."address",
             "gc"."created_at"
    ORDER BY "gc"."created_at" DESC
    "#;

const DB_LOG_ACTIVITY: &str = r#"
    INSERT INTO "green_challenge_activities"
        ("user_id", "challenge_id", "carbon_saved_kg", "points_earned", "created_at")
    VALUES ($1::uuid,$2::uuid,$3::numeric,$4,NOW())
    RETURNING CAST("id" AS TEXT) AS "id", "user_id", CAST("challenge_id" AS TEXT) AS "challenge_id",
            CAST("carbon_saved_kg" AS DOUBLE PRECISION) AS "carbon_saved_kg", "points_earned",
            CAST("created_at" AS TEXT) AS "created_at"
"#;

const DB_CREATE_CHALLENGE: &str = r#"
    INSERT INTO "green_challenges"
        ("title", "description", "points_reward", "status", "created_by", "created_at")
    VALUES ($1,$2,$3,'active',$4::uuid,NOW())
    RETURNING CAST("id" AS TEXT) AS "id", "title", "points_reward", CAST("created_at" AS TEXT) AS "created_at"
"#;

fn challenge_to_json(row: &sqlx::postgres::PgRow) -> Value {
    let points: i64 = crate::db::opt_int(&row, "points_reward").unwrap_or(0);
    serde_json::json!({
        "id": crate::db::opt_text(&row, "id").unwrap_or_default(),
        "title": crate::db::opt_text(&row, "title").unwrap_or_default(),
        "description": crate::db::opt_text(&row, "description").unwrap_or_default(),
        "points": points,
        "carbon_saved_kg": (points as f64) * 0.5,
        "participants_count": crate::db::opt_int(&row, "participant_count").unwrap_or(0),
        "image_url": Value::Null,
        "status": crate::db::opt_text(&row, "status").unwrap_or_else(|| "active".to_string()),
        "lat": crate::db::opt_num(&row, "lat"),
        "lng": crate::db::opt_num(&row, "lng"),
        "address": crate::db::opt_text(&row, "address"),
        "created_at": crate::db::opt_text(&row, "created_at").unwrap_or_default(),
    })
}

fn impact_to_json(row: &sqlx::postgres::PgRow) -> Value {
    let points: i64 = crate::db::opt_int(&row, "points_reward").unwrap_or(0);
    serde_json::json!({
        "id": crate::db::opt_text(&row, "id").unwrap_or_default(),
        "initiative": crate::db::opt_text(&row, "title").unwrap_or_default(),
        "carbonSavedKg": (points as f64) * 0.5,
        "date": crate::db::opt_text(&row, "created_at")
            .unwrap_or_default()
            .split('T')
            .next()
            .unwrap_or(""),
    })
}

#[derive(Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ActivityForm {
    #[serde(alias = "challengeId")]
    challenge_id: String,
    #[serde(alias = "carbonSavedKg")]
    carbon_saved_kg: Option<f64>,
}

#[derive(Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ImpactForm {
    initiative: String,
    carbon_saved_kg: Option<f64>,
}

pub async fn get_all_impacts(State(pool): State<DbPool>) -> Result<Json<ApiResponse<Value>>, AppError> {
    let rows = crate::db::query(DB_CHALLENGES)
        .fetch_all(pool.db())
        .await
        .map_err(AppError::from)?;

    let impacts: Vec<Value> = rows.iter().map(impact_to_json).collect();
    Ok(Json(ApiResponse::ok(serde_json::Value::Array(impacts))))
}

pub async fn get_challenges(State(pool): State<DbPool>) -> Result<Json<ApiResponse<Value>>, AppError> {
    let rows = crate::db::query(DB_CHALLENGES)
        .fetch_all(pool.db())
        .await
        .map_err(AppError::from)?;

    let challenges: Vec<Value> = rows.iter().map(challenge_to_json).collect();
    Ok(Json(ApiResponse::ok(serde_json::Value::Array(challenges))))
}

pub async fn log_activity(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Json(body): Json<ActivityForm>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let user = authenticated_user(user)?;

    if uuid::Uuid::parse_str(&body.challenge_id).is_err() {
        return Err(AppError::BadRequest(
            "Mã thử thách không hợp lệ.".to_string(),
        ));
    }
    let exists = crate::db::query("SELECT 1 FROM green_challenges WHERE id::text = $1")
        .bind(&body.challenge_id)
        .fetch_optional(pool.db())
        .await
        .map_err(AppError::from)?;
    if exists.is_none() {
        return Err(AppError::NotFound(
            "Thử thách không tồn tại.".to_string(),
        ));
    }

    let carbon = body.carbon_saved_kg.unwrap_or(0.0);
    let points = (carbon * 2.0).round() as i64;

    let row = crate::db::query(DB_LOG_ACTIVITY)
        .bind(&user.id)
        .bind(&body.challenge_id)
        .bind(&carbon)
        .bind(&points)
        .fetch_one(pool.db())
        .await
        .map_err(AppError::from)?;

    Ok(Json(ApiResponse::ok(serde_json::json!({
        "id": crate::db::text(&row, "id"),
        "user_id": crate::db::text(&row, "user_id"),
        "challenge_id": crate::db::text(&row, "challenge_id"),
        "carbon_saved_kg": crate::db::opt_num(&row, "carbon_saved_kg").unwrap_or(0.0),
        "points_earned": crate::db::opt_int(&row, "points_earned").unwrap_or(0),
        "created_at": crate::db::text(&row, "created_at"),
    }))))
}

pub async fn add_impact(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Json(body): Json<ImpactForm>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let user = authenticated_user(user)?;

    let initiative = body.initiative.trim();
    if initiative.is_empty() {
        return Err(AppError::BadRequest("Tên impact/thử thách không được rỗng".to_string()));
    }

    let points = (body.carbon_saved_kg.unwrap_or(0.0) * 2.0).round() as i64;

    let row = crate::db::query(DB_CREATE_CHALLENGE)
        .bind(initiative)
        .bind("")
        .bind(&points)
        .bind(&user.id)
        .fetch_one(pool.db())
        .await
        .map_err(AppError::from)?;

    Ok(Json(ApiResponse::ok(impact_to_json(&row))))
}