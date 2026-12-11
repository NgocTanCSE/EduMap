// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

use crate::common::auth::{authenticated_user, AuthUser};
use crate::common::error::AppError;
use crate::common::response::ApiResponse;
use crate::db::pool::DbPool;
use crate::modules::proxy::{proxy_get_aiservice_response, proxy_to_ai_service};
use axum::body::Body;
use sqlx::Row;
use axum::extract::{Extension, Path, Query, State};
use axum::http::Response;
use axum::Json;
use serde::Deserialize;
use serde_json::Value;
use tracing::error;
use std::collections::HashMap;

#[derive(Debug, Deserialize)]
pub struct NeedListQuery {
    #[serde(default)]
    page: Option<i64>,
    #[serde(default)]
    limit: Option<i64>,
    category: Option<String>,
    status: Option<String>,
    urgency: Option<String>,
    location: Option<String>,
}

#[derive(Debug, Deserialize)]
pub struct SponsorListQuery {
    #[serde(default)]
    page: Option<i64>,
    #[serde(default)]
    limit: Option<i64>,
    focus_area: Option<String>,
    location: Option<String>,
    is_verified: Option<String>,
}

#[derive(Debug, Deserialize)]
pub struct RankQuery {
    region: Option<String>,
    category: Option<String>,
    max_results: Option<i64>,
    max_cost: Option<f64>,
}

#[derive(Debug, Deserialize)]
pub struct CachedRankQuery {
    refresh: Option<String>,
}

#[derive(Debug, Deserialize)]
pub struct CreateNeedForm {
    title: String,
    description: Option<String>,
    category: String,
    urgency: Option<String>,
    cost_estimate: Option<f64>,
    location: Option<String>,
    tags: Option<Vec<String>>,
    apply_url: Option<String>,
}

#[derive(Debug, Deserialize)]
pub struct UpdateNeedStatusForm {
    pub status: String,
}

#[allow(dead_code)]
#[derive(Debug, Deserialize)]
pub struct CreateSponsorForm {
    name: String,
    description: Option<String>,
    focus_areas: Vec<String>,
    budget_amount: Option<f64>,
    budget_currency: Option<String>,
    location: Option<String>,
    website_url: Option<String>,
    contact_email: Option<String>,
    is_verified: Option<bool>,
    status: Option<String>,
}

#[allow(dead_code)]
#[derive(Debug, Clone)]
struct CandidatePair {
    need_id: String,
    sponsor_id: String,
    need: Value,
    sponsor: Value,
    category_match: bool,
    match_score: f64,
}

fn json_tags(raw: Option<String>) -> Value {
    match raw {
        Some(s) if !s.trim().is_empty() => {
            serde_json::from_str::<Value>(&s).unwrap_or(Value::String(s))
        }
        _ => Value::Array(vec![]),
    }
}

fn json_tags_text(tags: Option<&Vec<String>>) -> Option<String> {
    match tags {
        Some(tags) => serde_json::to_string(tags).ok(),
        None => None,
    }
}

fn json_array_contains(value: &Value, needle: &str) -> bool {
    match value {
        Value::Array(items) => items.iter().any(|item| item.as_str() == Some(needle)),
        _ => false,
    }
}

fn vtext(v: &Value, key: &str) -> String {
    v.get(key).and_then(|v| v.as_str()).unwrap_or("").to_string()
}

fn vnum(v: &Value, key: &str) -> f64 {
    v.get(key).and_then(|v| v.as_f64()).unwrap_or(0.0)
}

fn vbool(v: &Value, key: &str) -> bool {
    v.get(key).and_then(|v| v.as_bool()).unwrap_or(false)
}

const DB_SELECT_NEEDS: &str = r#"
    SELECT id, title, description, category, urgency, CAST(cost_estimate AS DOUBLE PRECISION) AS cost_estimate, location,
           status, tags, apply_url, provenance, created_by,
           CAST(created_at AS TEXT) AS created_at
    FROM sponsor_needs
    WHERE deleted_at IS NULL AND status != 'closed'
"#;

const DB_SELECT_NEEDS_OPEN: &str = r#"
    SELECT id, title, description, category, urgency, CAST(cost_estimate AS DOUBLE PRECISION) AS cost_estimate, location,
            status, tags, apply_url, provenance, created_by,
            CAST(created_at AS TEXT) AS created_at
    FROM sponsor_needs
    WHERE deleted_at IS NULL AND status = 'open'
"#;

const DB_COUNT_NEEDS: &str = r#"
    SELECT COUNT(*) FROM sponsor_needs
    WHERE deleted_at IS NULL AND status != 'closed'
"#;

const DB_SELECT_NEED_BY_ID: &str = r#"
    SELECT id, title, description, category, urgency, CAST(cost_estimate AS DOUBLE PRECISION) AS cost_estimate, location,
           status, tags, apply_url, provenance, created_by,
           CAST(created_at AS TEXT) AS created_at
    FROM sponsor_needs
    WHERE id::text = $1 AND deleted_at IS NULL
"#;

const DB_UPDATE_NEED_STATUS: &str = r#"
    UPDATE sponsor_needs
    SET status = $1, updated_at = NOW()
    WHERE id::text = $2 AND deleted_at IS NULL
    RETURNING id, title, status, CAST(updated_at AS TEXT) AS updated_at
"#;

const DB_INSERT_NEED: &str = r#"
    INSERT INTO sponsor_needs
        (title, description, category, urgency, cost_estimate, location,
         tags, apply_url, created_by, status, created_at, updated_at)
    VALUES ($1,$2,$3,$4,$5,$6,$7::jsonb,$8,$9::uuid,'open',NOW(),NOW())
    RETURNING id, title, description, category, urgency, CAST(cost_estimate AS DOUBLE PRECISION) AS cost_estimate, location,
              status, tags, apply_url, provenance, created_by,
              CAST(created_at AS TEXT) AS created_at
"#;

const DB_SELECT_SPONSORS: &str = r#"
    SELECT id, name, description, focus_areas, CAST(budget_amount AS DOUBLE PRECISION) AS budget_amount, budget_currency,
           location, status, is_verified, created_by,
           CAST(created_at AS TEXT) AS created_at
    FROM sponsor_profiles
    WHERE status = 'active'
"#;

const DB_COUNT_SPONSORS: &str = r#"
    SELECT COUNT(*) FROM sponsor_profiles WHERE status = 'active'
"#;

const DB_SELECT_SPONSOR_BY_ID: &str = r#"
    SELECT id, name, description, focus_areas, CAST(budget_amount AS DOUBLE PRECISION) AS budget_amount, budget_currency,
           location, status, is_verified, created_by,
           CAST(created_at AS TEXT) AS created_at
    FROM sponsor_profiles
    WHERE id::text = $1
"#;

const DB_INSERT_SPONSOR: &str = r#"
    INSERT INTO sponsor_profiles
        (name, description, focus_areas, budget_amount, budget_currency, location,
         website_url, contact_email, created_by, status, is_verified,
         created_at, updated_at)
    VALUES ($1,$2,$3::jsonb,$4,$5,$6,$7,$8,$9::uuid,'active',$10,NOW(),NOW())
    RETURNING id, name, description, focus_areas, CAST(budget_amount AS DOUBLE PRECISION) AS budget_amount, budget_currency,
              location, status, is_verified, created_by,
              CAST(created_at AS TEXT) AS created_at
"#;

fn where_clauses_need(q: &NeedListQuery) -> Vec<String> {
    let mut filters: Vec<String> = Vec::new();

    if let Some(category) = q.category.as_ref().filter(|v| !v.trim().is_empty()) {
        filters.push(format!(
            "LOWER(category) = '{}'",
            category.trim().to_lowercase().replace('\'', "''")
        ));
    }

    if let Some(status) = q.status.as_ref().filter(|v| !v.trim().is_empty()) {
        filters.push(format!(
            "LOWER(status) = '{}'",
            status.trim().to_lowercase().replace('\'', "''")
        ));
    }

    if let Some(urgency) = q.urgency.as_ref().filter(|v| !v.trim().is_empty()) {
        filters.push(format!(
            "LOWER(urgency) = '{}'",
            urgency.trim().to_lowercase().replace('\'', "''")
        ));
    }

    if let Some(location) = q.location.as_ref().filter(|v| !v.trim().is_empty()) {
        let loc = format!("%{}%", location.trim()).replace('\'', "''");
        filters.push(format!("LOWER(location) LIKE LOWER('{}')", loc));
    }

    filters
}

fn where_clauses_sponsor(q: &SponsorListQuery) -> Vec<String> {
    let mut filters: Vec<String> = Vec::new();

    if let Some(focus_area) = q.focus_area.as_ref().filter(|v| !v.trim().is_empty()) {
        let fa = format!("%{}%", focus_area.trim().to_lowercase()).replace('\'', "''");

        filters.push(format!(
            "LOWER(focus_areas::text) LIKE LOWER('{}')",
            fa
        ));
    }

    if let Some(location) = q.location.as_ref().filter(|v| !v.trim().is_empty()) {
        let loc = format!("%{}%", location.trim()).replace('\'', "''");
        filters.push(format!("LOWER(location) LIKE LOWER('{}')", loc));
    }

    if let Some(is_verified) = q.is_verified.as_ref().filter(|v| !v.trim().is_empty()) {
        let verified = is_verified.trim().to_lowercase() == "true";
        filters.push(format!("is_verified = {}", if verified { "true" } else { "false" }));
    }

    filters
}

pub async fn get_needs(
    State(pool): State<DbPool>,
    Query(q): Query<NeedListQuery>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let limit = q.limit.unwrap_or(20).clamp(1, 50);
    let page = q.page.unwrap_or(1).max(1);
    let offset = (page - 1) * limit;
    let where_clause = where_clauses_need(&q);
    let where_clause = if where_clause.is_empty() {
        String::new()
    } else {
        format!(" AND ({})", where_clause.join(" AND "))
    };

    let count_sql = format!("{}{}", DB_COUNT_NEEDS, where_clause);
    let total: i64 = crate::db::query(&count_sql)
        .fetch_one(pool.db())
        .await
        .map_err(AppError::from)?
        .get::<i64, usize>(0);

    let list_sql = format!("{}{}", DB_SELECT_NEEDS, where_clause);
    let list_sql = format!("{} ORDER BY created_at DESC LIMIT $1 OFFSET $2", list_sql);
    let rows = crate::db::query(&list_sql)
        .bind(&limit)
        .bind(&offset)
        .fetch_all(pool.db())
        .await
        .map_err(AppError::from)?;

    Ok(Json(ApiResponse::ok(serde_json::json!({
        "items": rows.iter().map(need_to_json).collect::<Vec<_>>(),
        "meta": {
            "page": page,
            "limit": limit,
            "total": total,
            "totalPages": (((total as f64) / (limit as f64)).ceil() as i64).max(1),
        },
    }))))
}

pub async fn get_need_by_id(
    State(pool): State<DbPool>,
    Path(id): Path<String>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let row = crate::db::query(DB_SELECT_NEED_BY_ID)
        .bind(&id)
        .fetch_optional(pool.db())
        .await
        .map_err(AppError::from)?;
    match row {
        Some(row) => Ok(Json(ApiResponse::ok(need_to_json(&row)))),
        None => Err(AppError::NotFound("Nhu cầu không tồn tại.".to_string())),
    }
}

pub async fn create_need(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Json(form): Json<CreateNeedForm>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let user = authenticated_user(user)?;

    if form.title.trim().is_empty() || form.category.trim().is_empty() {
        return Err(AppError::BadRequest(
            "Tiêu đề và danh mục là bắt buộc.".to_string(),
        ));
    }

    let tags = json_tags_text(form.tags.as_ref());
    let inserted = crate::db::query(DB_INSERT_NEED)
        .bind(&form.title)
        .bind(&form.description)
        .bind(&form.category)
        .bind(form.urgency.as_deref().unwrap_or("medium"))
        .bind(&form.cost_estimate.unwrap_or(0.0))
        .bind(&form.location)
        .bind(tags.as_deref())
        .bind(&form.apply_url)
        .bind(&user.id)
        .fetch_one(pool.db())
        .await
        .map_err(AppError::from)?;

    Ok(Json(ApiResponse::ok(serde_json::json!({
        "need": need_to_json(&inserted),
    }))))
}

pub async fn delete_need(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Path(id): Path<String>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let user = authenticated_user(user)?;

    let row = crate::db::query(DB_SELECT_NEED_BY_ID)
        .bind(&id)
        .fetch_optional(pool.db())
        .await
        .map_err(AppError::from)?
        .ok_or_else(|| AppError::NotFound("Nhu cầu không tồn tại.".to_string()))?;

    let is_staff = matches!(user.role.as_str(), "admin" | "moderator");
    if !is_staff {
        let creator = crate::db::opt_text(&row, "created_by");
        if creator.as_deref() != Some(user.id.as_str()) {
            return Err(AppError::Forbidden(
                "Bạn chỉ có thể xoá nhu cầu do mình tạo.".to_string(),
            ));
        }
    }

    crate::db::query("UPDATE sponsor_needs SET deleted_at = NOW(), updated_at = NOW() WHERE id::text = $1")
        .bind(&id)
        .execute(pool.db())
        .await
        .map_err(AppError::from)?;

    Ok(Json(ApiResponse::ok(serde_json::json!({
        "id": id,
        "message": "Đã xoá nhu cầu.",
    }))))
}

pub async fn update_need_status(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Path(id): Path<String>,
    Json(form): Json<UpdateNeedStatusForm>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let user = authenticated_user(user)?;

    let status = form.status.trim().to_lowercase();
    if !matches!(status.as_str(), "open" | "matched" | "funded" | "closed") {
        return Err(AppError::BadRequest(
            "Trạng thái không hợp lệ (open | matched | funded | closed).".to_string(),
        ));
    }

    let row = crate::db::query(DB_SELECT_NEED_BY_ID)
        .bind(&id)
        .fetch_optional(pool.db())
        .await
        .map_err(AppError::from)?
        .ok_or_else(|| AppError::NotFound("Nhu cầu không tồn tại.".to_string()))?;

    let is_staff = matches!(user.role.as_str(), "admin" | "moderator");
    if !is_staff {
        let creator = crate::db::opt_text(&row, "created_by");
        if creator.as_deref() != Some(user.id.as_str()) {
            return Err(AppError::Forbidden(
                "Bạn chỉ có thể đổi trạng thái nhu cầu do mình tạo.".to_string(),
            ));
        }
    }

    let updated = crate::db::query(DB_UPDATE_NEED_STATUS)
        .bind(&status)
        .bind(&id)
        .fetch_one(pool.db())
        .await
        .map_err(AppError::from)?;

    Ok(Json(ApiResponse::ok(serde_json::json!({
        "id": crate::db::text(&updated, "id"),
        "title": crate::db::text(&updated, "title"),
        "status": crate::db::text(&updated, "status"),
        "updated_at": crate::db::text(&updated, "updated_at"),
        "message": "Đã cập nhật trạng thái nhu cầu.",
    }))))
}

pub async fn get_sponsors(
    State(pool): State<DbPool>,
    Query(q): Query<SponsorListQuery>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let limit = q.limit.unwrap_or(20).clamp(1, 50);
    let page = q.page.unwrap_or(1).max(1);
    let offset = (page - 1) * limit;
    let where_clause = where_clauses_sponsor(&q);
    let where_clause = if where_clause.is_empty() {
        String::new()
    } else {
        format!(" AND ({})", where_clause.join(" AND "))
    };

    let count_sql = format!("{}{}", DB_COUNT_SPONSORS, where_clause);
    let total: i64 = crate::db::query(&count_sql)
        .fetch_one(pool.db())
        .await
        .map_err(AppError::from)?
        .get::<i64, usize>(0);

    let list_sql = format!("{}{}", DB_SELECT_SPONSORS, where_clause);
    let list_sql = format!("{} ORDER BY budget_amount DESC LIMIT $1 OFFSET $2", list_sql);
    let rows = crate::db::query(&list_sql)
        .bind(&limit)
        .bind(&offset)
        .fetch_all(pool.db())
        .await
        .map_err(AppError::from)?;

    Ok(Json(ApiResponse::ok(serde_json::json!({
        "items": rows.iter().map(sponsor_to_json).collect::<Vec<_>>(),
        "meta": {
            "page": page,
            "limit": limit,
            "total": total,
            "totalPages": (((total as f64) / (limit as f64)).ceil() as i64).max(1),
        },
    }))))
}

pub async fn get_sponsor_by_id(
    State(pool): State<DbPool>,
    Path(id): Path<String>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let row = crate::db::query(DB_SELECT_SPONSOR_BY_ID)
        .bind(&id)
        .fetch_optional(pool.db())
        .await
        .map_err(AppError::from)?;
    match row {
        Some(row) => Ok(Json(ApiResponse::ok(sponsor_to_json(&row)))),
        None => Err(AppError::NotFound("Nhà tài trợ không tồn tại.".to_string())),
    }
}

pub async fn create_sponsor(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Json(form): Json<CreateSponsorForm>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let user = authenticated_user(user)?;

    if form.name.trim().is_empty() {
        return Err(AppError::BadRequest(
            "Tên nhà tài trợ là bắt buộc.".to_string(),
        ));
    }

    let focus_areas = json_tags_text(Some(&form.focus_areas));
    let inserted = crate::db::query(DB_INSERT_SPONSOR)
        .bind(&form.name)
        .bind(&form.description)
        .bind(focus_areas.as_deref())
        .bind(&form.budget_amount.unwrap_or(0.0))
        .bind(&form.budget_currency.unwrap_or("VND".to_string()))
        .bind(&form.location)
        .bind(&form.website_url)
        .bind(&form.contact_email)
        .bind(&user.id)
        .bind(&form.is_verified.unwrap_or(false))
        .fetch_one(pool.db())
        .await
        .map_err(AppError::from)?;

    Ok(Json(ApiResponse::ok(serde_json::json!({
        "sponsor": sponsor_to_json(&inserted),
    }))))
}

fn need_to_json(row: &sqlx::postgres::PgRow) -> Value {
    serde_json::json!({
        "id": crate::db::text(&row, "id"),
        "title": crate::db::text(&row, "title"),
        "description": crate::db::opt_text(&row, "description"),
        "category": crate::db::text(&row, "category"),
        "urgency": crate::db::text(&row, "urgency"),
        "cost_estimate": crate::db::num(&row, "cost_estimate"),
        "location": crate::db::opt_text(&row, "location"),
        "status": crate::db::text(&row, "status"),
        "tags": json_tags(crate::db::opt_text(&row, "tags")),
        "apply_url": crate::db::opt_text(&row, "apply_url"),
        "provenance": crate::db::opt_text(&row, "provenance"),
        "created_by": crate::db::opt_text(&row, "created_by"),
        "created_at": crate::db::text(&row, "created_at"),
    })
}

fn sponsor_to_json(row: &sqlx::postgres::PgRow) -> Value {
    serde_json::json!({
        "id": crate::db::text(&row, "id"),
        "name": crate::db::text(&row, "name"),
        "description": crate::db::opt_text(&row, "description"),
        "focus_areas": json_tags(crate::db::opt_text(&row, "focus_areas")),
        "budget_amount": crate::db::num(&row, "budget_amount"),
        "budget_currency": crate::db::text(&row, "budget_currency"),
        "location": crate::db::opt_text(&row, "location"),
        "status": crate::db::text(&row, "status"),
        "is_verified": crate::db::flag(&row, "is_verified"),
        "created_by": crate::db::opt_text(&row, "created_by"),
        "created_at": crate::db::text(&row, "created_at"),
    })
}

pub async fn rank(
    State(pool): State<DbPool>,
    Json(q): Json<RankQuery>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let region = q.region.as_deref().filter(|v| !v.trim().is_empty());
    let category = q.category.as_deref().filter(|v| !v.trim().is_empty());
    let max_results = q.max_results.unwrap_or(15).clamp(1, 15);
    let max_cost = q.max_cost;

    let fetch_limit: i64 = match max_cost {
        Some(c) if c > 0.0 => 200,
        _ => 50,
    };
    let need_rows = crate::db::query(&format!("{} ORDER BY created_at DESC LIMIT $1", DB_SELECT_NEEDS_OPEN))
        .bind(&fetch_limit)
        .fetch_all(pool.db())
        .await
        .map_err(AppError::from)?;

    let sponsor_rows = crate::db::query(&format!(
        "{} ORDER BY budget_amount DESC LIMIT $1",
        DB_SELECT_SPONSORS
    ))
    .bind(&50i64)
    .fetch_all(pool.db())
    .await
    .map_err(AppError::from)?;

    let needs: Vec<Value> = need_rows.iter().map(need_to_json).collect();
    let sponsors: Vec<Value> = sponsor_rows.iter().map(sponsor_to_json).collect();

    let mut pairs: Vec<CandidatePair> = Vec::new();
    for need in &needs {
        let need_id = vtext(need, "id");
        let need_cat = vtext(need, "category").to_lowercase();
        let need_cost = vnum(need, "cost_estimate");
        let need_loc = vtext(need, "location").to_lowercase();

        if let Some(max_cost) = max_cost {
            if need_cost > max_cost {
                continue;
            }
        }
        if let Some(region) = region {
            if !need_loc.is_empty() && !need_loc.contains(region) {
                continue;
            }
        }
        if let Some(category) = category {
            if need_cat != category.to_lowercase() {
                continue;
            }
        }

        for sponsor in &sponsors {
            let budget = vnum(sponsor, "budget_amount");
            if budget < need_cost {
                continue;
            }
            let sponsor_id = vtext(sponsor, "id");
            let spon_loc = vtext(sponsor, "location").to_lowercase();

            let mut category_match = false;
            if !need_cat.is_empty() {

                let focus_areas = sponsor.get("focus_areas").cloned().unwrap_or(Value::Array(vec![]));
                if json_array_contains(&focus_areas, &need_cat) {
                    category_match = true;
                } else {

                    let need_tags = need.get("tags").cloned().unwrap_or(Value::Array(vec![]));
                    if let Some(ts) = need_tags.as_array() {
                        for t in ts {
                            if json_array_contains(&focus_areas, t.as_str().unwrap_or("")) {
                                category_match = true;
                                break;
                            }
                        }
                    }
                }
            }

            let proximity = if !need_loc.is_empty()
                && !spon_loc.is_empty()
                && (need_loc.contains(&spon_loc) || spon_loc.contains(&need_loc))
            {
                30.0
            } else {
                10.0
            };
            let budget_fit = if need_cost > 0.0 {
                f64::min(30.0, (budget / need_cost) * 15.0 + 15.0)
            } else {
                30.0
            };
            let category_score = if category_match { 20.0 } else { 5.0 };
            let urgency_weight = match vtext(need, "urgency").to_lowercase().as_str() {
                "critical" => 4.0,
                "high" => 3.0,
                "medium" => 2.0,
                "low" => 1.0,
                _ => 2.0,
            };
            let urgency_score = urgency_weight / 4.0 * 20.0;
            let verified_score = if vbool(sponsor, "is_verified") { 5.0 } else { 0.0 };
            let total = f64::min(100.0, proximity + budget_fit + category_score
                + urgency_score + verified_score).round();

            pairs.push(CandidatePair {
                need_id: need_id.clone(),
                sponsor_id,
                need: need.clone(),
                sponsor: sponsor.clone(),
                category_match,
                match_score: total,
            });
        }
    }

    let total_needs = needs.len();
    let total_sponsors = sponsors.len();
    let pre_filtered_pairs = pairs.len();

    let cap = (max_results as usize).min(pairs.len());
    let limited_pairs = &pairs[..cap];
    let max_pairs = limited_pairs.len();

    if limited_pairs.is_empty() {
        return Ok(Json(ApiResponse::ok(serde_json::json!({
            "ranked_matches": Vec::<Value>::new(),
            "pre_filter_summary": {
                "total_needs": total_needs,
                "total_sponsors": total_sponsors,
                "pre_filtered_pairs": pre_filtered_pairs,
                "max_pairs": 0,
            },
            "degraded": false,
        }))))
    }

    let pairs_json: Vec<Value> = limited_pairs
        .iter()
        .map(|p| serde_json::json!({
            "need_id": p.need_id,
            "sponsor_id": p.sponsor_id,
            "need": p.need.clone(),
            "sponsor": p.sponsor.clone(),
            "category_match": p.category_match,
        }))
        .collect();

    let payload = serde_json::json!({
        "pairs": pairs_json,
        "region": region,
        "category": category,
        "max_results": max_results,
    });

    let ai_result = match proxy_to_ai_service("/api/ai/impactmatch/rank", payload).await {
        Ok(v) => v,
        Err(e) => {

            error!("impact-match rank ai-service failed: {}", e);
            serde_json::json!({
                "ranked_matches": Vec::<Value>::new(),
                "pre_filter_summary": {
                    "total_needs": total_needs,
                    "total_sponsors": total_sponsors,
                    "pre_filtered_pairs": pre_filtered_pairs,
                    "max_pairs": max_pairs,
                },
                "degraded": true,
                "reason": format!("Dịch vụ AI không khả dụng (impact-match ranking): {}", e),
            })
        }
    };

    let mut ranked: Vec<Value> = Vec::new();
    let mut need_map: HashMap<String, &CandidatePair> = HashMap::new();
    for p in &pairs {
        need_map.insert(format!("{}:{}", p.need_id, p.sponsor_id), p);
    }

    if let Some(matches) = ai_result.get("ranked_matches").and_then(|v| v.as_array()) {
        for m in matches {
            let m_need_id = vtext(m, "need_id");
            let m_sponsor_id = vtext(m, "sponsor_id");
            if let Some(p) = need_map.get(&format!("{}:{}", m_need_id, m_sponsor_id)) {
                ranked.push(serde_json::json!({
                    "need_id": m_need_id,
                    "sponsor_id": m_sponsor_id,
                    "match_score": m.get("match_score").and_then(|v| v.as_f64()).unwrap_or(0.0),
                    "match_reasons": m.get("match_reasons").and_then(|v| v.as_array()).cloned().unwrap_or_default(),
                    "next_steps": m.get("next_steps").and_then(|v| v.as_array()).cloned().unwrap_or_default(),
                    "need": p.need.clone(),
                    "sponsor": p.sponsor.clone(),
                }));
            }
        }
    }

    let degraded = ai_result.get("degraded").and_then(|v| v.as_bool()).unwrap_or(false);
    let reason = ai_result.get("reason").and_then(|v| v.as_str()).map(|s| s.to_string());

    ranked.sort_by(|a, b| f64::partial_cmp(
        &b.get("match_score").and_then(|v| v.as_f64()).unwrap_or(0.0),
        &a.get("match_score").and_then(|v| v.as_f64()).unwrap_or(0.0),
    ).unwrap_or(std::cmp::Ordering::Equal));

    Ok(Json(ApiResponse::ok(serde_json::json!({
        "ranked_matches": ranked,
        "pre_filter_summary": {
            "total_needs": total_needs,
            "total_sponsors": total_sponsors,
            "pre_filtered_pairs": pre_filtered_pairs,
            "max_pairs": max_pairs,
        },
        "degraded": degraded,
        "reason": reason,
    }))))
}

pub async fn get_cached_rankings(
    State(_pool): State<DbPool>,
    Query(q): Query<CachedRankQuery>,
) -> Result<Response<Body>, AppError> {
    let qs = if q.refresh.as_deref() == Some("true") {
        String::from("?refresh=true")
    } else {
        String::new()
    };
    let path = format!("/api/ai/auto/impact-match/rankings{}", qs);
    proxy_get_aiservice_response(path.as_str()).await
}
