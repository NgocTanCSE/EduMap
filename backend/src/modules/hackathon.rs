// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

use crate::common::auth::{authenticated_user, AuthUser};
use crate::common::error::AppError;
use crate::common::response::ApiResponse;
use crate::db::pool::DbPool;
use axum::extract::{Extension, Path, State};
use axum::Json;
use chrono::Utc;
use serde::Deserialize;
use serde_json::Value;
use sqlx::PgPool;

const DB_HACKATHONS: &str = r#"
    SELECT CAST("id" AS TEXT) AS "id", "title", "description",
           CAST("start_date" AS TEXT) AS "start_date",
           CAST("end_date" AS TEXT) AS "end_date",
           "status", CAST("created_at" AS TEXT) AS "created_at"
    FROM "hackathons"
    ORDER BY "start_date" DESC
"#;

const DB_HACKATHON_BY_ID: &str = r#"
    SELECT CAST("id" AS TEXT) AS "id", "title", "description",
           CAST("start_date" AS TEXT) AS "start_date",
           CAST("end_date" AS TEXT) AS "end_date",
           "status", CAST("created_at" AS TEXT) AS "created_at"
    FROM "hackathons"
    WHERE "id"::text = $1
"#;

const DB_VALID_MEMBER_EMAILS: &str = r#"
    SELECT "email" FROM "users" WHERE "email" = ANY($1)
"#;

const DB_EXISTING_TEAM_LEADER: &str = r#"
    SELECT 1 FROM "hackathon_teams"
    WHERE "hackathon_id"::text = $1 AND "leader_id"::text = $2
"#;

const DB_REGISTER_TEAM: &str = r#"
    INSERT INTO "hackathon_teams"
        ("team_name", "hackathon_id", "leader_id", "members", "status", "created_at")
    VALUES ($1,$2::uuid,$3::uuid,$4,'registered',NOW())
    RETURNING CAST("id" AS TEXT) AS "id", "team_name", "hackathon_id", "leader_id", "members", "status",
            CAST("created_at" AS TEXT) AS "created_at"
"#;

const DB_INSERT_TEAM_INVITE: &str = r#"
    INSERT INTO "hackathon_team_invites" ("team_id", "email", "status", "created_at")
    SELECT $1::uuid, $2, 'pending', NOW()
    WHERE NOT EXISTS (
        SELECT 1 FROM "hackathon_team_invites"
        WHERE "team_id" = $1::uuid AND lower("email") = lower($2)
    )
"#;

/// Trim, lowercase, drop blanks and duplicates. Emails only need to be
/// syntactically plausible — a missing account becomes an invite, not a
/// registration blocker.
fn normalize_member_emails(raw: &[String]) -> Result<Vec<String>, AppError> {
    let mut out: Vec<String> = Vec::new();
    for candidate in raw {
        let email = candidate.trim().to_lowercase();
        if email.is_empty() {
            continue;
        }
        let valid = email.len() <= 254
            && email.matches('@').count() == 1
            && !email.contains(' ')
            && email.split('@').next().map(|s| !s.is_empty()).unwrap_or(false)
            && email.split('@').nth(1).map(|d| d.contains('.') && !d.starts_with('.')).unwrap_or(false);
        if !valid {
            return Err(AppError::BadRequest(format!(
                "Email thành viên không hợp lệ: {email}"
            )));
        }
        if !out.contains(&email) {
            out.push(email);
        }
    }
    Ok(out)
}

const DB_TEAM_BY_ID_AND_LEADER: &str = r#"
    SELECT CAST("id" AS TEXT) AS "id", "team_name", "hackathon_id", "leader_id", "members",
           "repo_url", "demo_video", CAST("score" AS DOUBLE PRECISION) AS "score", "feedback", "status",
           CAST("created_at" AS TEXT) AS "created_at"
    FROM "hackathon_teams"
    WHERE "id"::text = $1 AND "leader_id"::text = $2
"#;

const DB_TEAM_BY_ID: &str = r#"
    SELECT CAST("id" AS TEXT) AS "id", "team_name", "hackathon_id", "leader_id", "members",
           "repo_url", "demo_video", CAST("score" AS DOUBLE PRECISION) AS "score", "feedback", "status",
           CAST("created_at" AS TEXT) AS "created_at"
    FROM "hackathon_teams"
    WHERE "id"::text = $1
"#;

const DB_SUBMIT_TEAM: &str = r#"
    UPDATE "hackathon_teams"
    SET "repo_url" = $1, "demo_video" = $2, "status" = 'submitted'
    WHERE "id"::text = $3 AND "leader_id"::text = $4
    RETURNING CAST("id" AS TEXT) AS "id", "team_name", "repo_url", "demo_video",
            CAST("created_at" AS TEXT) AS "submitted_at", "status"
"#;

const DB_JUDGE_TEAM: &str = r#"
    UPDATE "hackathon_teams"
    SET "score" = $1, "feedback" = $2, "status" = 'judged'
    WHERE "id"::text = $3 AND "status" = 'submitted'
    RETURNING CAST("id" AS TEXT) AS "id", "team_name", CAST("score" AS DOUBLE PRECISION) AS "score", "feedback", "status"
"#;

const DB_TEAM_JUDGE_CONTEXT: &str = r#"
    SELECT t.id::text AS team_id, t.leader_id::text AS leader_id,
           COALESCE(to_jsonb(h)->>'organizer_id', NULL) AS organizer_id
    FROM "hackathon_teams" t
    LEFT JOIN "hackathons" h ON h.id::text = t.hackathon_id::text
    WHERE t.id::text = $1
"#;

/// Judging is restricted to staff and the contest organizer. Previously any
/// signed-in student could POST a score for any team.
async fn ensure_can_judge(pool: &PgPool, team_id: &str, user: &AuthUser) -> Result<(), AppError> {
    if matches!(user.role.as_str(), "admin" | "moderator" | "super_admin") {
        return Ok(());
    }
    let row = crate::db::query(DB_TEAM_JUDGE_CONTEXT)
        .bind(team_id)
        .fetch_optional(pool)
        .await
        .map_err(AppError::from)?;
    let row = row.ok_or_else(|| AppError::NotFound("Không tìm thấy đội thi.".to_string()))?;
    let organizer = crate::db::opt_text(&row, "organizer_id").unwrap_or_default();
    if organizer.is_empty() || organizer != user.id {
        return Err(AppError::Forbidden(
            "Chỉ ban tổ chức cuộc thi hoặc quản trị viên được chấm điểm.".to_string(),
        ));
    }
    Ok(())
}

fn hackathon_to_json(row: &sqlx::postgres::PgRow) -> Value {
    serde_json::json!({
        "id": crate::db::text(&row, "id"),
        "title": crate::db::opt_text(&row, "title").unwrap_or_default(),
        "description": crate::db::opt_text(&row, "description").unwrap_or_default(),
        "start_date": crate::db::opt_text(&row, "start_date"),
        "end_date": crate::db::opt_text(&row, "end_date"),
        "status": crate::db::opt_text(&row, "status").unwrap_or_else(|| "upcoming".to_string()),
        "created_at": crate::db::opt_text(&row, "created_at").unwrap_or_default(),
    })
}

fn team_to_json(row: &sqlx::postgres::PgRow) -> Value {
    serde_json::json!({
        "id": crate::db::text(&row, "id"),
        "team_name": crate::db::opt_text(&row, "team_name").unwrap_or_default(),
        "hackathon_id": crate::db::opt_text(&row, "hackathon_id").unwrap_or_default(),
        "leader_id": crate::db::opt_text(&row, "leader_id").unwrap_or_default(),
        "members": crate::db::text_list(&row, "members"),
        "repo_url": crate::db::opt_text(&row, "repo_url"),
        "demo_video": crate::db::opt_text(&row, "demo_video"),
        "status": crate::db::opt_text(&row, "status").unwrap_or_else(|| "registered".to_string()),
        "score": crate::db::opt_num(&row, "score"),
        "feedback": crate::db::opt_text(&row, "feedback"),
        "created_at": crate::db::opt_text(&row, "created_at").unwrap_or_default(),
    })
}

#[derive(Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct RegisterTeamForm {
    #[serde(alias = "hackathon_id")]
    hackathon_id: String,
    #[serde(alias = "team_name")]
    team_name: String,
    #[serde(default)]
    members: Vec<String>,
}

#[derive(Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SubmitProjectForm {
    #[serde(alias = "repo_url", default)]
    repo_url: String,
    #[serde(alias = "demo_video", default)]
    demo_video: String,
}

#[derive(Debug, Deserialize)]
#[allow(dead_code)]
struct ScoreItem {
    criteria: String,
    score: f64,
}

#[derive(Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct JudgeProjectForm {
    scores: Vec<ScoreItem>,
    feedback: Option<String>,
}

pub async fn get_hackathons(State(pool): State<DbPool>) -> Result<Json<ApiResponse<Value>>, AppError> {
    let rows = crate::db::query(DB_HACKATHONS)
        .fetch_all(pool.db())
        .await
        .map_err(AppError::from)?;

    let hackathons: Vec<Value> = rows.iter().map(hackathon_to_json).collect();
    Ok(Json(ApiResponse::ok(serde_json::Value::Array(hackathons))))
}

pub async fn get_hackathon_by_id(
    State(pool): State<DbPool>,
    Path(id): Path<String>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let row = crate::db::query(DB_HACKATHON_BY_ID)
        .bind(&id)
        .fetch_optional(pool.db())
        .await
        .map_err(AppError::from)?;

    let row = match row {
        Some(row) => row,
        None => return Err(AppError::NotFound("Không tìm thấy cuộc thi Hackathon".to_string())),
    };

    Ok(Json(ApiResponse::ok(hackathon_to_json(&row))))
}

pub async fn register_team(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Json(body): Json<RegisterTeamForm>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let user = authenticated_user(user)?;

    let hackathon = crate::db::query(DB_HACKATHON_BY_ID)
        .bind(&body.hackathon_id)
        .fetch_optional(pool.db())
        .await
        .map_err(AppError::from)?;

    let hackathon = match hackathon {
        Some(row) => row,
        None => return Err(AppError::NotFound("Không tìm thấy cuộc thi Hackathon".to_string())),
    };

    let status = crate::db::opt_text(&hackathon, "status");
    if status.as_deref() == Some("completed") {
        return Err(AppError::BadRequest(
            "Cuộc thi này đã kết thúc, không thể đăng ký thêm.".to_string(),
        ));
    }

    let team_name = body.team_name.trim();
    if team_name.is_empty() {
        return Err(AppError::BadRequest("Tên đội thi không được rỗng".to_string()));
    }

    let members = normalize_member_emails(&body.members)?;
    if members.len() < 2 || members.len() > 4 {
        return Err(AppError::BadRequest(
            "Đội thi gồm trưởng nhóm và 2–4 thành viên. Hãy nhập từ 2 đến 4 email đồng đội.".to_string(),
        ));
    }

    // Emails that already have an account join the team directly; the rest
    // become pending invites instead of blocking the registration (a demo DB
    // has no classmates pre-registered).
    let known: Vec<String> = crate::db::query(DB_VALID_MEMBER_EMAILS)
        .bind(&members)
        .fetch_all(pool.db())
        .await
        .map_err(AppError::from)?
        .into_iter()
        .map(|row| crate::db::text(&row, "email"))
        .collect();
    let invited: Vec<String> = members
        .iter()
        .filter(|m| !known.contains(*m))
        .cloned()
        .collect();

    let existing = crate::db::query(DB_EXISTING_TEAM_LEADER)
        .bind(&body.hackathon_id)
        .bind(&user.id)
        .fetch_optional(pool.db())
        .await
        .map_err(AppError::from)?
        .is_some();

    if existing {
        return Err(AppError::BadRequest(
            "Bạn đã là trưởng nhóm của một đội thi trong cuộc thi này rồi.".to_string(),
        ));
    }

    let row = crate::db::query(DB_REGISTER_TEAM)
        .bind(team_name)
        .bind(&body.hackathon_id)
        .bind(&user.id)
        .bind(&members)
        .fetch_one(pool.db())
        .await
        .map_err(AppError::from)?;

    let team_id = crate::db::text(&row, "id");
    for email in &invited {
        let _ = crate::db::query(DB_INSERT_TEAM_INVITE)
            .bind(&team_id)
            .bind(email)
            .execute(pool.db())
            .await;
    }

    let mut payload = team_to_json(&row);
    if let Some(obj) = payload.as_object_mut() {
        obj.insert("invited".to_string(), serde_json::json!(invited));
    }
    Ok(Json(ApiResponse::ok(payload)))
}

pub async fn submit_project(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Path(team_id): Path<String>,
    Json(body): Json<SubmitProjectForm>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let user = authenticated_user(user)?;

    let row = crate::db::query(DB_SUBMIT_TEAM)
        .bind(&body.repo_url)
        .bind(&body.demo_video)
        .bind(&team_id)
        .bind(&user.id)
        .fetch_optional(pool.db())
        .await
        .map_err(AppError::from)?;

    let row = match row {
        Some(row) => row,
        None => {
            let team = crate::db::query(DB_TEAM_BY_ID_AND_LEADER)
                .bind(&team_id)
                .bind(&user.id)
                .fetch_optional(pool.db())
                .await
                .map_err(AppError::from)?;
            if team.is_none() {
                return Err(AppError::NotFound(
                    "Không tìm thấy đội thi tương ứng hoặc bạn không phải là Trưởng nhóm".to_string(),
                ));
            }
            return Err(AppError::BadRequest(
                "Đội thi chưa nộp bài, không thể nộp thêm.".to_string(),
            ));
        }
    };

    Ok(Json(ApiResponse::ok(serde_json::json!({
        "success": true,
        "message": "Nộp bài dự thi thành công! Vui lòng chờ Ban giám khảo chấm điểm.",
        "submission": {
            "team_name": crate::db::opt_text(&row, "team_name").unwrap_or_default(),
            "repo_url": crate::db::opt_text(&row, "repo_url"),
            "demo_video": crate::db::opt_text(&row, "demo_video"),
            "submitted_at": crate::db::opt_text(&row, "submitted_at")
                .unwrap_or_else(|| Utc::now().to_rfc3339()),
        },
    }))))
}

pub async fn judge_project(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Path(team_id): Path<String>,
    Json(body): Json<JudgeProjectForm>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let user = authenticated_user(user)?;
    ensure_can_judge(pool.db(), &team_id, &user).await?;

    if body.scores.is_empty() {
        return Err(AppError::BadRequest("Cần ít nhất một tiêu chí chấm điểm".to_string()));
    }
    if body.scores.iter().any(|s| !(0.0..=100.0).contains(&s.score)) {
        return Err(AppError::BadRequest(
            "Mỗi tiêu chí phải nằm trong khoảng 0–100 điểm.".to_string(),
        ));
    }

    let total_score: f64 = body.scores.iter().map(|s| s.score).sum();
    let feedback = body.feedback.as_deref().unwrap_or("Chấm điểm bởi Hội đồng Ban Giám Khảo");

    let row = crate::db::query(DB_JUDGE_TEAM)
        .bind(&total_score)
        .bind(feedback)
        .bind(&team_id)
        .fetch_optional(pool.db())
        .await
        .map_err(AppError::from)?;

    let row = match row {
        Some(row) => row,
        None => {
            let team = crate::db::query(DB_TEAM_BY_ID)
                .bind(&team_id)
                .fetch_optional(pool.db())
                .await
                .map_err(AppError::from)?;
            if team.is_none() {
                return Err(AppError::NotFound(
                    "Không tìm thấy đội thi dự thi để chấm điểm".to_string(),
                ));
            }
            return Err(AppError::BadRequest(
                "Đội thi chưa nộp bài, không thể chấm điểm.".to_string(),
            ));
        }
    };

    Ok(Json(ApiResponse::ok(serde_json::json!({
        "success": true,
        "message": "Chấm điểm dự án thành công!",
        "team_name": crate::db::opt_text(&row, "team_name").unwrap_or_default(),
        "total_score": total_score,
        "feedback": crate::db::opt_text(&row, "feedback").unwrap_or_else(|| feedback.to_string()),
        "status": "judged",
    }))))
}