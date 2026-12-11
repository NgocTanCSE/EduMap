// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

use crate::common::auth::{authenticated_user, AuthUser};
use crate::common::error::AppError;
use crate::common::response::ApiResponse;
use crate::db::pool::DbPool;
use crate::modules::proxy::proxy_to_ai_service;
use sqlx::Row;
use axum::extract::{Extension, Path, Query, State};
use axum::Json;
use chrono::{NaiveDate, NaiveDateTime};
use serde::{Deserialize, Serialize};
use std::fs;
use std::path::PathBuf;
use tracing::error;

fn uploads_dir() -> PathBuf {
    PathBuf::from("/tmp/edumap-uploads")
}

const DB_SELECT_JOBS: &str = r#"
    SELECT id, title, description, company_name, location, job_type::text AS job_type,
           salary_range,
           CAST(required_skills AS TEXT) AS required_skills,
           experience_level, CAST(application_deadline AS TEXT) AS application_deadline,
           views, status::text AS status, posted_by_user_id, career_path_id,
           CAST(created_at AS TEXT) AS created_at, CAST(updated_at AS TEXT) AS updated_at
    FROM jobs
    WHERE status = 'active'
"#;

const DB_SELECT_JOB_BY_ID: &str = r#"
    SELECT j.id, j.title, j.description, j.company_name, j.location,
           j.job_type::text AS job_type,
           j.salary_range, CAST(j.required_skills AS TEXT) AS required_skills,
           j.experience_level, CAST(j.application_deadline AS TEXT) AS application_deadline,
           j.views, j.status::text AS status, j.posted_by_user_id, j.career_path_id,
           CAST(j.created_at AS TEXT) AS created_at, CAST(j.updated_at AS TEXT) AS updated_at,
           u.full_name AS posted_by_name
    FROM jobs j
    LEFT JOIN users u ON u.id::text = j.posted_by_user_id::text
    WHERE j.id::text = $1
"#;

const DB_SELECT_PATHS: &str = r#"
    SELECT CAST(id AS TEXT) AS id, title, field, description, CAST(roadmap_json AS TEXT) AS roadmap_json,
           CAST(skills_required AS TEXT) AS skills_required, salary_range, demand_level,
           CAST(created_at AS TEXT) AS created_at, CAST(updated_at AS TEXT) AS updated_at
    FROM career_paths
"#;

const DB_SELECT_PATH_BY_ID: &str = r#"
    SELECT id, title, field, description, CAST(roadmap_json AS TEXT) AS roadmap_json,
           CAST(skills_required AS TEXT) AS skills_required, salary_range, demand_level,
           CAST(created_at AS TEXT) AS created_at, CAST(updated_at AS TEXT) AS updated_at
    FROM career_paths
    WHERE id::text = $1
"#;

const DB_SELECT_USER_CAREER: &str = r#"
    SELECT id, user_id, career_path_id, goal_title, description,
           CAST(target_date AS TEXT) AS target_date, status::text AS status,
           CAST(created_at AS TEXT) AS created_at, CAST(updated_at AS TEXT) AS updated_at
    FROM user_careers WHERE user_id::text = $1 ORDER BY created_at DESC
"#;

const DB_SELECT_USER_SKILL: &str = r#"
    SELECT id, user_id, skill_name, proficiency_level::text AS proficiency_level,
           description,
           CAST(created_at AS TEXT) AS created_at, CAST(updated_at AS TEXT) AS updated_at
    FROM user_skills WHERE user_id::text = $1 ORDER BY skill_name ASC
"#;

const DB_SELECT_APPLICATIONS: &str = r#"
    SELECT a.id, a.user_id, a.job_id, a.cover_letter, a.resume_url,
           a.status::text AS status,
           CAST(a.created_at AS TEXT) AS created_at,
           CAST(a.updated_at AS TEXT) AS updated_at,
           job.title AS job_title, job.company_name AS job_company_name,
           job.location AS job_location, CAST(job.application_deadline AS TEXT)
           AS job_deadline
    FROM applications a
    LEFT JOIN jobs job ON job.id::text = a.job_id::text
    WHERE a.user_id::text = $1 ORDER BY a.created_at DESC
"#;

const DB_SELECT_APPLICATION_BY_ID: &str = r#"
    SELECT a.id, a.user_id, a.job_id, a.cover_letter, a.resume_url,
           a.status::text AS status,
           CAST(a.updated_at AS TEXT) AS updated_at,
           CAST(a.created_at AS TEXT) AS created_at,
           job.title AS job_title, job.location AS job_location
    FROM applications a
    LEFT JOIN jobs job ON job.id::text = a.job_id::text
    WHERE a.id::text = $1 AND a.user_id::text = $2
"#;

const DB_INSERT_JOB: &str = r#"
    INSERT INTO jobs (title, description, company_name, location, job_type,
                      salary_range, required_skills, experience_level,
                      application_deadline, posted_by_user_id, career_path_id, status)
    VALUES ($1, $2, $3, $4, $5::job_type_enum, $6, $7::jsonb, $8,
            $9::timestamptz, $10::uuid, $11, $12::job_status_enum)
    RETURNING id, CAST(created_at AS TEXT) AS created_at
"#;

const DB_INSERT_CAREER_PATH: &str = r#"
    INSERT INTO career_paths (title, field, description, skills_required,
                              roadmap_json, salary_range, demand_level)
    VALUES ($1, $2, $3, $4::jsonb, $5::jsonb, $6, $7)
    RETURNING CAST(id AS TEXT) AS id, CAST(created_at AS TEXT) AS created_at
"#;

const DB_UPDATE_JOB: &str = r#"
    UPDATE jobs SET title = COALESCE($1, title),
        description = COALESCE($2, description),
        company_name = COALESCE($3, company_name),
        location = COALESCE($4, location),
        job_type = COALESCE($5::job_type_enum, job_type), salary_range = $6,
        required_skills = $7, experience_level = $8,
        application_deadline = $9::timestamptz,
        status = COALESCE($10::job_status_enum, status),
        updated_at = NOW()
    WHERE id::text = $11 AND posted_by_user_id::text = $12
    RETURNING id, CAST(updated_at AS TEXT) AS updated_at
"#;

const DB_CREATE_USER_CAREER: &str = r#"
    INSERT INTO user_careers (user_id, career_path_id, goal_title, description,
                              target_date, status)
    VALUES ($1::uuid,$2,$3,$4,$5::date,$6::user_career_status_enum)
    RETURNING id, CAST(created_at AS TEXT) AS created_at
"#;

const DB_UPDATE_USER_CAREER: &str = r#"
    UPDATE user_careers SET career_path_id = COALESCE($1, career_path_id),
        goal_title = COALESCE($2, goal_title), description = $3,
        target_date = COALESCE($4::date, target_date),
        status = $5::user_career_status_enum, updated_at = NOW()
    WHERE id::text = $6 AND user_id::text = $7
    RETURNING id, CAST(updated_at AS TEXT) AS updated_at
"#;

const DB_CREATE_USER_SKILL: &str = r#"
    INSERT INTO user_skills (user_id, skill_name, proficiency_level, description)
    VALUES ($1::uuid,$2,$3::skill_proficiency_enum,$4)
    ON CONFLICT (user_id, skill_name) DO UPDATE SET
        proficiency_level = EXCLUDED.proficiency_level,
        description = EXCLUDED.description,
        updated_at = NOW()
    RETURNING id, CAST(created_at AS TEXT) AS created_at
"#;

const DB_UPDATE_USER_SKILL: &str = r#"
    UPDATE user_skills SET proficiency_level = COALESCE($1::skill_proficiency_enum, proficiency_level),
        description = $2, updated_at = NOW()
    WHERE id::text = $3 AND user_id::text = $4
    RETURNING id, CAST(updated_at AS TEXT) AS updated_at
"#;

const DB_INSERT_APPLICATION: &str = r#"
    INSERT INTO applications (user_id, job_id, cover_letter, resume_url, status)
    VALUES ($1::uuid,$2::uuid,$3,$4,$5::application_status_enum)
    RETURNING id, CAST(created_at AS TEXT) AS created_at, CAST(updated_at AS TEXT)
           AS updated_at
"#;

const DB_UPDATE_APPLICATION_STATUS: &str = r#"
    UPDATE applications SET status = $1::application_status_enum, updated_at = NOW()
    WHERE id::text = $2 AND user_id::text = $3
    RETURNING id, CAST(updated_at AS TEXT) AS updated_at
"#;

const DB_INSERT_USER_FILE: &str = r#"
    INSERT INTO user_files (id, user_id, original_name, file_url, mime_type, size_kb, created_at)
    VALUES ($1::uuid,$2::uuid,$3,$4,$5,$6,NOW())
    RETURNING id, original_name, file_url, mime_type, size_kb,
              CAST(created_at AS TEXT) AS created_at
"#;

#[derive(Debug, Clone, Deserialize)]
pub struct SearchJobsQuery {
    pub keyword: Option<String>,
    pub location: Option<String>,
    pub job_type: Option<String>,
    pub experience_level: Option<String>,
    pub salary_range: Option<String>,
    pub career_path_id: Option<String>,
    pub field: Option<String>,
    pub page: Option<String>,
    pub limit: Option<String>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct CreateJobForm {
    pub title: String,
    pub description: String,
    pub company_name: Option<String>,
    pub location: Option<String>,
    pub job_type: Option<String>,
    pub salary_range: Option<String>,
    pub required_skills: Option<String>,
    pub experience_level: Option<String>,
    pub application_deadline: Option<String>,
    pub career_path_id: Option<String>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct UpdateJobForm {
    pub title: Option<String>,
    pub description: Option<String>,
    pub company_name: Option<String>,
    pub location: Option<String>,
    pub job_type: Option<String>,
    pub salary_range: Option<String>,
    pub required_skills: Option<String>,
    pub experience_level: Option<String>,
    pub application_deadline: Option<String>,
    pub status: Option<String>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct CreateCareerPathForm {
    pub title: String,
    pub field: Option<String>,
    pub description: Option<String>,
    pub skills_required: Option<String>,
    pub roadmap_json: Option<String>,
    pub salary_range: Option<String>,
    pub demand_level: Option<String>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct CreateUserCareerForm {
    pub career_path_id: Option<String>,
    pub goal_title: String,
    pub description: Option<String>,
    pub target_date: Option<String>,
    pub status: Option<String>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct UpdateUserCareerForm {
    pub career_path_id: Option<String>,
    pub goal_title: Option<String>,
    pub description: Option<String>,
    pub target_date: Option<String>,
    pub status: Option<String>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct CreateUserSkillForm {
    pub skill_name: String,
    pub proficiency_level: Option<String>,
    pub description: Option<String>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct UpdateUserSkillForm {
    pub proficiency_level: Option<String>,
    pub description: Option<String>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct ApplyJobForm {
    pub job_id: String,
    pub cover_letter: Option<String>,
    pub resume_url: Option<String>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct UpdateApplicationStatusForm {
    pub status: String,
}

#[derive(Debug, Clone, Serialize)]
pub struct Roadmap {
    pub career_id: i64,
    pub career_title: String,
    pub field: Option<String>,
    pub description: Option<String>,
    pub skills_required: Option<serde_json::Value>,
    pub roadmap: Option<serde_json::Value>,
}

fn job_to_json(row: &sqlx::postgres::PgRow) -> serde_json::Value {
    serde_json::json!({
        "id": crate::db::text(&row, "id"),
        "title": crate::db::text(&row, "title"),
        "description": crate::db::text(&row, "description"),
        "company_name": crate::db::opt_text(&row, "company_name"),
        "location": crate::db::opt_text(&row, "location"),
        "job_type": crate::db::text(&row, "job_type"),
        "salary_range": crate::db::opt_text(&row, "salary_range"),
        "required_skills": crate::db::json(&row, "required_skills"),
        "experience_level": crate::db::opt_text(&row, "experience_level"),
        "application_deadline": crate::db::opt_text(&row, "application_deadline"),
        "views": crate::db::int(&row, "views"),
        "status": crate::db::text(&row, "status"),
        "posted_by": crate::db::opt_text(&row, "posted_by_name"),
        "posted_by_user_id": crate::db::opt_text(&row, "posted_by_user_id"),
        "career_path_id": crate::db::opt_int(&row, "career_path_id"),
        "created_at": crate::db::text(&row, "created_at"),
        "updated_at": crate::db::text(&row, "updated_at"),
    })
}

fn job_list_to_json(row: &sqlx::postgres::PgRow) -> serde_json::Value {
    serde_json::json!({
        "id": crate::db::text(&row, "id"),
        "title": crate::db::text(&row, "title"),
        "description": crate::db::text(&row, "description"),
        "company_name": crate::db::opt_text(&row, "company_name"),
        "location": crate::db::opt_text(&row, "location"),
        "job_type": crate::db::text(&row, "job_type"),
        "salary_range": crate::db::opt_text(&row, "salary_range"),
        "required_skills": crate::db::json(&row, "required_skills"),
        "experience_level": crate::db::opt_text(&row, "experience_level"),
        "application_deadline": crate::db::opt_text(&row, "application_deadline"),
        "views": crate::db::int(&row, "views"),
        "status": crate::db::text(&row, "status"),
        "career_path_id": crate::db::opt_int(&row, "career_path_id"),
        "created_at": crate::db::text(&row, "created_at"),
        "updated_at": crate::db::text(&row, "updated_at"),
    })
}

fn to_naive_datetime(s: &Option<String>) -> Option<chrono::DateTime<chrono::Utc>> {
    match s {
        Some(v) if !v.trim().is_empty() => {
            let v = v.trim();

            Some(
                chrono::DateTime::parse_from_rfc3339(v)
                    .ok()
                    .map(|t| t.with_timezone(&chrono::Utc))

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
                })
                .unwrap_or_default()
        )
        }
        _ => None,
    }
}

fn template_suggestions() -> serde_json::Value {
    serde_json::json!([
        {
            "career_id": null,
            "title": "AI Engineer / Machine Learning Engineer",
            "field": "Công nghệ thông tin",
            "match_score": 85,
            "explanation": "Ngành công nghệ thông tin và AI đang là xu hướng phát triển mạnh.",
            "missing_skills": ["Python", "Machine Learning", "Statistics"],
            "demand_level": "Cao",
        },
        {
            "career_id": null,
            "title": "Fullstack Developer",
            "field": "Công nghệ thông tin",
            "match_score": 78,
            "explanation": "Lĩnh vực phát triển web fullstack luôn có nhu cầu ổn định.",
            "missing_skills": ["TypeScript", "React", "Node.js"],
            "demand_level": "Cao",
        },
        {
            "career_id": null,
            "title": "Data Scientist",
            "field": "Công nghệ thông tin",
            "match_score": 72,
            "explanation": "Phân tích dữ liệu và khai phá thông tin ngành đang tăng trưởng.",
            "missing_skills": ["Python", "Pandas", "Statistics"],
            "demand_level": "Trung bình",
        },
    ])
}

pub async fn get_jobs(
    State(pool): State<DbPool>,
    Query(q): Query<SearchJobsQuery>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let limit: i64 = q
        .limit
        .as_ref()
        .and_then(|v| v.parse().ok())
        .unwrap_or(10)
        .clamp(1, 100);
    let page: i64 = q
        .page
        .as_ref()
        .and_then(|v| v.parse().ok())
        .unwrap_or(1)
        .max(1);
    let offset = (page - 1) * limit;

    let mut filters: Vec<String> = Vec::new();

    if let Some(keyword) = q.keyword.as_ref().filter(|v| !v.trim().is_empty()) {
        let kw = format!("%{}%", keyword.trim().to_lowercase());
        filters.push(format!(
            "(LOWER(title) LIKE LOWER('{}'))",
            kw.replace('\'', "''")
        ));
    }

    if let Some(location) = q.location.as_ref().filter(|v| !v.trim().is_empty()) {
        let loc = format!("%{}%", location.trim().to_lowercase());
        filters.push(format!(
            "LOWER(location) LIKE LOWER('{}')",
            loc.replace('\'', "''")
        ));
    }

    if let Some(job_type) = q.job_type.as_ref().filter(|v| !v.trim().is_empty()) {
        filters.push(format!(
            "job_type = '{}'",
            job_type.trim().replace('\'', "''")
        ));
    }

    if let Some(experience_level) =
        q.experience_level.as_ref().filter(|v| !v.trim().is_empty())
    {
        let lvl = format!("%{}%", experience_level.trim().to_lowercase());
        filters.push(format!(
            "LOWER(experience_level) LIKE LOWER('{}')",
            lvl.replace('\'', "''")
        ));
    }

    if let Some(salary_range) = q.salary_range.as_ref().filter(|v| !v.trim().is_empty()) {
        filters.push(format!(
            "salary_range = '{}'",
            salary_range.trim().replace('\'', "''")
        ));
    }

    if let Some(career_path_id) = q.career_path_id.as_ref().filter(|v| !v.trim().is_empty()) {
        match uuid::Uuid::parse_str(career_path_id.trim()) {
            Ok(id) => filters.push(format!("career_path_id = '{}'", id)),
            Err(_) => filters.push("1 = 0".to_string()),
        }
    }

    let where_clause = if filters.is_empty() {
        String::new()
    } else {
        format!(" AND ({})", filters.join(" AND "))
    };

    let count_sql = format!(
        "SELECT COUNT(*) FROM jobs WHERE status = 'active'{}",
        where_clause
    );
    let total: i64 = crate::db::query(&count_sql)
        .fetch_one(pool.db())
        .await
        .map_err(AppError::from)?
        .get::<i64, usize>(0);

    let list_sql = format!("{}{}", DB_SELECT_JOBS, where_clause);
    let list_sql = format!("{} LIMIT $1 OFFSET $2", list_sql);
    let rows = crate::db::query(&list_sql)
        .bind(&limit)
        .bind(&offset)
        .fetch_all(pool.db())
        .await
        .map_err(AppError::from)?;

    let jobs: Vec<serde_json::Value> = rows.iter().map(job_list_to_json).collect();

    Ok(Json(ApiResponse::ok(serde_json::json!({
        "total": total,
        "jobs": jobs,
        "page": page,
        "limit": limit,
    }))))
}

pub async fn get_job_by_id(
    State(pool): State<DbPool>,
    Path(id): Path<String>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let row = crate::db::query(DB_SELECT_JOB_BY_ID)
        .bind(&id)
        .fetch_optional(pool.db())
        .await
        .map_err(AppError::from)?;
    let job = match row {
        Some(row) => job_to_json(&row),
        None => return Ok(Json(ApiResponse::ok(serde_json::json!(null)))),
    };
    crate::db::query(
        r#"UPDATE jobs SET views = (COALESCE(NULLIF(views::text, ''), '0')::bigint + 1)::text
           WHERE id::text = $1"#
    )
    .bind(&id)
    .execute(pool.db())
    .await
    .map_err(AppError::from)?;
    Ok(Json(ApiResponse::ok(job)))
}

pub async fn create_job(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Json(form): Json<CreateJobForm>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let user = authenticated_user(user)?;
    let skills = from_json_array(&form.required_skills);
    let career_path_id = form
        .career_path_id
        .as_ref()
        .and_then(|v| v.parse::<i64>().ok());
    let job_type = form.job_type.clone().unwrap_or_else(|| "full_time".to_string());
    let deadline = to_naive_datetime(&form.application_deadline);
    let inserted = crate::db::query(DB_INSERT_JOB)
        .bind(&form.title)
        .bind(&form.description)
        .bind(&form.company_name)
        .bind(&form.location)
        .bind(&job_type)
        .bind(&form.salary_range)
        .bind(&skills)
        .bind(&form.experience_level)
        .bind(&deadline)
        .bind(&user.id)
        .bind(&career_path_id)
        .bind(&"active".to_string())
        .fetch_one(pool.db())
        .await
        .map_err(AppError::from)?;
    Ok(Json(ApiResponse::ok(serde_json::json!({
        "id": crate::db::text(&inserted, "id"),
        "created_at": crate::db::text(&inserted, "created_at"),
    }))))
}

pub async fn update_job(
    State(pool): State<DbPool>,
    Path(id): Path<String>,
    user: Option<Extension<AuthUser>>,
    Json(form): Json<UpdateJobForm>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let user = authenticated_user(user)?;
    let skills = from_json_array(&form.required_skills);
    let deadline = to_naive_datetime(&form.application_deadline);
    let updated = crate::db::query(DB_UPDATE_JOB)
        .bind(&form.title)
        .bind(&form.description)
        .bind(&form.company_name)
        .bind(&form.location)
        .bind(&form.job_type)
        .bind(&form.salary_range)
        .bind(&skills)
        .bind(&form.experience_level)
        .bind(&deadline)
        .bind(&form.status)
        .bind(&id)
        .bind(&user.id)
        .fetch_optional(pool.db())
        .await
        .map_err(AppError::from)?;
    match updated {
        Some(row) => Ok(Json(ApiResponse::ok(serde_json::json!({
            "id": crate::db::text(&row, "id"),
            "updated_at": crate::db::text(&row, "updated_at"),
        })))),
        None => Err(AppError::NotFound(
            "Job không tìm thấy hoặc bạn không có quyền chỉnh sửa.".to_string(),
        )),
    }
}

pub async fn delete_job(
    State(pool): State<DbPool>,
    Path(id): Path<String>,
    user: Option<Extension<AuthUser>>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let user = authenticated_user(user)?;
    let deleted = crate::db::query(
        r#"DELETE FROM jobs WHERE id::text = $1 AND posted_by_user_id::text = $2"#
    )
    .bind(&id)
    .bind(&user.id)
    .execute(pool.db())
    .await
    .map_err(AppError::from)?;
    if deleted.rows_affected() == 0 {
        return Err(AppError::NotFound(
            "Job không tìm thấy hoặc bạn không có quyền xóa.".to_string(),
        ));
    }
    Ok(Json(ApiResponse::ok(serde_json::json!({
        "message": "Job đã được xóa thành công.",
    }))))
}

pub async fn get_paths(
    State(pool): State<DbPool>,
    Query(q): Query<SearchJobsQuery>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {

    let use_field = q.field.as_ref().filter(|v| !v.trim().is_empty());
    let sql = match use_field {
        Some(_field) => format!("{} WHERE field = $1 ORDER BY created_at DESC", DB_SELECT_PATHS),
        None => format!("{} ORDER BY created_at DESC", DB_SELECT_PATHS),
    };
    let rows = match use_field {
        Some(field) => crate::db::query(&sql)
            .bind(field)
            .fetch_all(pool.db())
            .await
            .map_err(AppError::from)?,
        None => crate::db::query(&sql)
            .fetch_all(pool.db())
            .await
            .map_err(AppError::from)?,
    };
    let rows = rows
        .iter()
        .map(|row| serde_json::json!({
            "id": crate::db::text(&row, "id"),
            "title": crate::db::text(&row, "title"),
            "field": crate::db::opt_text(&row, "field"),
            "description": crate::db::opt_text(&row, "description"),
            "skills_required": crate::db::json(&row, "skills_required"),
            "roadmap_json": crate::db::json(&row, "roadmap_json"),
            "salary_range": crate::db::opt_text(&row, "salary_range"),
            "demand_level": crate::db::opt_text(&row, "demand_level"),
            "created_at": crate::db::text(&row, "created_at"),
            "updated_at": crate::db::text(&row, "updated_at"),
        }))
        .collect::<Vec<serde_json::Value>>();
    Ok(Json(ApiResponse::ok(serde_json::json!({
        "total": rows.len(),
        "items": rows,
    }))))
}

pub async fn get_path_by_id(
    State(pool): State<DbPool>,
    Path(id): Path<String>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let path_id = id
        .parse::<i64>()
        .map_err(|_| AppError::BadRequest("id phải là số".to_string()))?;
    let row = crate::db::query(DB_SELECT_PATH_BY_ID)
        .bind(&path_id)
        .fetch_optional(pool.db())
        .await
        .map_err(AppError::from)?;
    let path = match row {
        Some(row) => serde_json::json!({
            "id": crate::db::text(&row, "id"),
            "title": crate::db::text(&row, "title"),
            "field": crate::db::opt_text(&row, "field"),
            "description": crate::db::opt_text(&row, "description"),
            "skills_required": crate::db::json(&row, "skills_required"),
            "roadmap_json": crate::db::json(&row, "roadmap_json"),
            "salary_range": crate::db::opt_text(&row, "salary_range"),
            "demand_level": crate::db::opt_text(&row, "demand_level"),
            "created_at": crate::db::text(&row, "created_at"),
            "updated_at": crate::db::text(&row, "updated_at"),
        }),
        None => return Ok(Json(ApiResponse::ok(serde_json::json!(null)))),
    };
    Ok(Json(ApiResponse::ok(path)))
}

pub async fn get_skill_roadmap(
    State(pool): State<DbPool>,
    Path(id): Path<String>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let path_id = id
        .parse::<i64>()
        .map_err(|_| AppError::BadRequest("id phải là số".to_string()))?;
    let row = crate::db::query(DB_SELECT_PATH_BY_ID)
        .bind(&path_id)
        .fetch_optional(pool.db())
        .await
        .map_err(AppError::from)?;
    let road = match row {
        Some(row) => Roadmap {
            career_id: crate::db::int(&row, "id"),
            career_title: crate::db::text(&row, "title"),
            field: crate::db::opt_text(&row, "field"),
            description: crate::db::opt_text(&row, "description"),
            skills_required: crate::db::json(&row, "skills_required"),
            roadmap: crate::db::json(&row, "roadmap_json"),
        },
        None => return Ok(Json(ApiResponse::ok(serde_json::json!(null)))),
    };

    let roadmap = road
        .roadmap
        .clone()
        .unwrap_or_else(|| serde_json::json!([
            {"phase": "Beginner", "skills": ["HTML", "CSS", "Basic Logic"]},
            {"phase": "Intermediate", "skills": ["TypeScript", "Node.js", "Database"]},
            {"phase": "Advanced", "skills": ["System Architecture", "CI/CD"]},
        ]));
    Ok(Json(ApiResponse::ok(serde_json::json!({
        "career_id": road.career_id,
        "career_title": road.career_title,
        "field": road.field,
        "description": road.description,
        "skills_required": road.skills_required,
        "roadmap": roadmap,
    }))))
}

pub async fn create_path(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Json(form): Json<CreateCareerPathForm>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let user = authenticated_user(user)?;
    crate::common::auth::ensure_admin(&user)?;
    let skills = from_json_array(&form.skills_required);
    let roadmap = from_json_array(&form.roadmap_json);
    let created = crate::db::query(DB_INSERT_CAREER_PATH)
        .bind(&form.title)
        .bind(&form.field)
        .bind(&form.description)
        .bind(&skills)
        .bind(&roadmap)
        .bind(&form.salary_range)
        .bind(&form.demand_level)
        .fetch_one(pool.db())
        .await
        .map_err(AppError::from)?;
    Ok(Json(ApiResponse::ok(serde_json::json!({
        "id": crate::db::text(&created, "id"),
        "created_at": crate::db::text(&created, "created_at"),
    }))))
}

pub async fn get_user_careers(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let user = authenticated_user(user)?;
    let rows = crate::db::query(DB_SELECT_USER_CAREER)
        .bind(&user.id)
        .fetch_all(pool.db())
        .await
        .map_err(AppError::from)?
        .iter()
        .map(|row| serde_json::json!({
            "id": crate::db::text(&row, "id"),
            "user_id": crate::db::text(&row, "user_id"),
            "career_path_id": crate::db::opt_int(&row, "career_path_id"),
            "goal_title": crate::db::text(&row, "goal_title"),
            "description": crate::db::opt_text(&row, "description"),
            "target_date": crate::db::opt_text(&row, "target_date"),
            "status": crate::db::text(&row, "status"),
            "created_at": crate::db::text(&row, "created_at"),
            "updated_at": crate::db::text(&row, "updated_at"),
        }))
        .collect::<Vec<serde_json::Value>>();
    Ok(Json(ApiResponse::ok(serde_json::json!({
        "total": rows.len(),
        "items": rows,
    }))))
}

pub async fn create_user_career(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Json(form): Json<CreateUserCareerForm>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let user = authenticated_user(user)?;
    let career_path_id = form
        .career_path_id
        .as_ref()
        .and_then(|v| v.parse::<i64>().ok());
    let status = form
        .status
        .clone()
        .unwrap_or_else(|| "active".to_string());
    let target_date = form.target_date.as_ref().map(|v| v.to_string());
    let created = crate::db::query(DB_CREATE_USER_CAREER)
        .bind(&user.id)
        .bind(&career_path_id)
        .bind(&form.goal_title)
        .bind(&form.description)
        .bind(&target_date)
        .bind(&status)
        .fetch_one(pool.db())
        .await
        .map_err(AppError::from)?;
    Ok(Json(ApiResponse::ok(serde_json::json!({
        "id": crate::db::text(&created, "id"),
        "created_at": crate::db::text(&created, "created_at"),
    }))))
}

pub async fn update_user_career(
    State(pool): State<DbPool>,
    Path(id): Path<String>,
    user: Option<Extension<AuthUser>>,
    Json(form): Json<UpdateUserCareerForm>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let user = authenticated_user(user)?;
    let career_path_id = form
        .career_path_id
        .clone()
        .and_then(|v| v.parse::<i64>().ok());
    let target_date = form.target_date.as_ref().map(|v| v.to_string());
    let status = form
        .status
        .as_ref()
        .cloned()
        .unwrap_or_else(|| "active".to_string());
    let updated = crate::db::query(DB_UPDATE_USER_CAREER)
        .bind(&career_path_id)
        .bind(&form.goal_title)
        .bind(&form.description)
        .bind(&target_date)
        .bind(&status)
        .bind(&id)
        .bind(&user.id)
        .fetch_optional(pool.db())
        .await
        .map_err(AppError::from)?;
    match updated {
        Some(row) => Ok(Json(ApiResponse::ok(serde_json::json!({
            "id": crate::db::text(&row, "id"),
            "updated_at": crate::db::text(&row, "updated_at"),
        })))),
        None => Err(AppError::NotFound(
            "Nguyện vọng nghề nghiệp không tìm thấy hoặc bạn không có quyền chỉnh sửa.".to_string(),
        )),
    }
}

pub async fn delete_user_career(
    State(pool): State<DbPool>,
    Path(id): Path<String>,
    user: Option<Extension<AuthUser>>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let user = authenticated_user(user)?;
    let deleted = crate::db::query(
        r#"DELETE FROM user_careers WHERE id::text = $1 AND user_id::text = $2"#
    )
    .bind(&id)
    .bind(&user.id)
    .execute(pool.db())
    .await
    .map_err(AppError::from)?;
    if deleted.rows_affected() == 0 {
        return Err(AppError::NotFound(
            "Nguyện vọng nghề nghiệp không tìm thấy hoặc bạn không có quyền xóa.".to_string(),
        ));
    }
    Ok(Json(ApiResponse::ok(serde_json::json!({
        "message": "Nguyện vọng nghề nghiệp đã được xóa thành công.",
    }))))
}

pub async fn get_user_skills(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let user = authenticated_user(user)?;
    let rows = crate::db::query(DB_SELECT_USER_SKILL)
        .bind(&user.id)
        .fetch_all(pool.db())
        .await
        .map_err(AppError::from)?
        .iter()
        .map(|row| serde_json::json!({
            "id": crate::db::text(&row, "id"),
            "user_id": crate::db::text(&row, "user_id"),
            "skill_name": crate::db::text(&row, "skill_name"),
            "proficiency_level": crate::db::text(&row, "proficiency_level"),
            "description": crate::db::opt_text(&row, "description"),
            "created_at": crate::db::text(&row, "created_at"),
            "updated_at": crate::db::text(&row, "updated_at"),
        }))
        .collect::<Vec<serde_json::Value>>();
    Ok(Json(ApiResponse::ok(serde_json::json!({
        "total": rows.len(),
        "items": rows,
    }))))
}

pub async fn create_user_skill(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Json(form): Json<CreateUserSkillForm>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let user = authenticated_user(user)?;
    let proficiency = form
        .proficiency_level
        .as_ref()
        .cloned()
        .unwrap_or_else(|| "beginner".to_string());
    let created = crate::db::query(DB_CREATE_USER_SKILL)
        .bind(&user.id)
        .bind(&form.skill_name)
        .bind(&proficiency)
        .bind(&form.description)
        .fetch_one(pool.db())
        .await
        .map_err(AppError::from)?;
    Ok(Json(ApiResponse::ok(serde_json::json!({
        "id": crate::db::text(&created, "id"),
        "created_at": crate::db::text(&created, "created_at"),
    }))))
}

pub async fn update_user_skill(
    State(pool): State<DbPool>,
    Path(id): Path<String>,
    user: Option<Extension<AuthUser>>,
    Json(form): Json<UpdateUserSkillForm>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let user = authenticated_user(user)?;
    let proficiency = form
        .proficiency_level
        .as_ref()
        .cloned()
        .unwrap_or_else(|| "beginner".to_string());
    let updated = crate::db::query(DB_UPDATE_USER_SKILL)
        .bind(&proficiency)
        .bind(&form.description)
        .bind(&id)
        .bind(&user.id)
        .fetch_optional(pool.db())
        .await
        .map_err(AppError::from)?;
    match updated {
        Some(row) => Ok(Json(ApiResponse::ok(serde_json::json!({
            "id": crate::db::text(&row, "id"),
            "updated_at": crate::db::text(&row, "updated_at"),
        })))),
        None => Err(AppError::NotFound(
            "Kỹ năng không tìm thấy hoặc bạn không có quyền chỉnh sửa.".to_string(),
        )),
    }
}

pub async fn delete_user_skill(
    State(pool): State<DbPool>,
    Path(id): Path<String>,
    user: Option<Extension<AuthUser>>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let user = authenticated_user(user)?;
    let deleted = crate::db::query(
        r#"DELETE FROM user_skills WHERE id::text = $1 AND user_id::text = $2"#
    )
    .bind(&id)
    .bind(&user.id)
    .execute(pool.db())
    .await
    .map_err(AppError::from)?;
    if deleted.rows_affected() == 0 {
        return Err(AppError::NotFound(
            "Kỹ năng không tìm thấy hoặc bạn không có quyền xóa.".to_string(),
        ));
    }
    Ok(Json(ApiResponse::ok(serde_json::json!({
        "message": "Kỹ năng đã được xóa thành công.",
    }))))
}

pub async fn get_user_applications(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let user = authenticated_user(user)?;
    let rows = crate::db::query(DB_SELECT_APPLICATIONS)
        .bind(&user.id)
        .fetch_all(pool.db())
        .await
        .map_err(AppError::from)?
        .iter()
        .map(|row| serde_json::json!({
            "id": crate::db::text(&row, "id"),
            "user_id": crate::db::text(&row, "user_id"),
            "job_id": crate::db::text(&row, "job_id"),
            "job_title": crate::db::opt_text(&row, "job_title"),
            "job_company_name": crate::db::opt_text(&row, "job_company_name"),
            "job_location": crate::db::opt_text(&row, "job_location"),
            "job_deadline": crate::db::opt_text(&row, "job_deadline"),
            "cover_letter": crate::db::opt_text(&row, "cover_letter"),
            "resume_url": crate::db::opt_text(&row, "resume_url"),
            "status": crate::db::text(&row, "status"),
            "created_at": crate::db::text(&row, "created_at"),
            "updated_at": crate::db::text(&row, "updated_at"),
        }))
        .collect::<Vec<serde_json::Value>>();
    Ok(Json(ApiResponse::ok(serde_json::json!({
        "total": rows.len(),
        "items": rows,
    }))))
}

pub async fn get_application_by_id(
    State(pool): State<DbPool>,
    Path(id): Path<String>,
    user: Option<Extension<AuthUser>>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let user = authenticated_user(user)?;
    let row = crate::db::query(DB_SELECT_APPLICATION_BY_ID)
        .bind(&id)
        .bind(&user.id)
        .fetch_optional(pool.db())
        .await
        .map_err(AppError::from)?;
    let app = match row {
        Some(row) => serde_json::json!({
            "id": crate::db::text(&row, "id"),
            "user_id": crate::db::text(&row, "user_id"),
            "job_id": crate::db::text(&row, "job_id"),
            "job_title": crate::db::opt_text(&row, "job_title"),
            "job_location": crate::db::opt_text(&row, "job_location"),
            "cover_letter": crate::db::opt_text(&row, "cover_letter"),
            "resume_url": crate::db::opt_text(&row, "resume_url"),
            "status": crate::db::text(&row, "status"),
            "updated_at": crate::db::text(&row, "updated_at"),
            "created_at": crate::db::text(&row, "created_at"),
        }),
        None => return Ok(Json(ApiResponse::ok(serde_json::json!(null)))),
    };
    Ok(Json(ApiResponse::ok(app)))
}

pub async fn apply_to_job(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Json(form): Json<ApplyJobForm>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let user = authenticated_user(user)?;
    let existing = crate::db::query(
        r#"SELECT id FROM applications WHERE user_id::text = $1 AND job_id::text = $2"#
    )
    .bind(&user.id)
    .bind(&form.job_id)
    .fetch_optional(pool.db())
    .await
    .map_err(AppError::from)?;
    if existing.is_some() {
        return Err(AppError::Conflict("Bạn đã ứng tuyển vào Job này rồi.".to_string()));
    }
    let job = crate::db::query(
        r#"SELECT id FROM jobs WHERE id::text = $1 AND status = 'active'"#
    )
    .bind(&form.job_id)
    .fetch_optional(pool.db())
    .await
    .map_err(AppError::from)?;
    if job.is_none() {
        return Err(AppError::NotFound("Job không tìm thấy.".to_string()));
    }
    let created = crate::db::query(DB_INSERT_APPLICATION)
        .bind(&user.id)
        .bind(&form.job_id)
        .bind(&form.cover_letter)
        .bind(&form.resume_url)
        .bind(&"pending".to_string())
        .fetch_one(pool.db())
        .await
        .map_err(AppError::from)?;
    Ok(Json(ApiResponse::ok(serde_json::json!({
        "id": crate::db::text(&created, "id"),
        "created_at": crate::db::text(&created, "created_at"),
        "updated_at": crate::db::text(&created, "updated_at"),
    }))))
}

pub async fn update_application_status(
    State(pool): State<DbPool>,
    Path(id): Path<String>,
    user: Option<Extension<AuthUser>>,
    Json(form): Json<UpdateApplicationStatusForm>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let user = authenticated_user(user)?;
    let application = crate::db::query(
        r#"SELECT a.id, a.status::text AS status, a.user_id, job.posted_by_user_id
           FROM applications a LEFT JOIN jobs job ON job.id::text = a.job_id::text
           WHERE a.id::text = $1"#
    )
    .bind(&id)
    .fetch_optional(pool.db())
    .await
    .map_err(AppError::from)?;
    let application = match application {
        Some(row) => row,
        None => return Err(AppError::NotFound(
            "Ứng tuyển không tìm thấy.".to_string(),
        )),
    };
    let posted_by = crate::db::opt_text(&application, "posted_by_user_id");
    let is_owner = posted_by.as_ref().map(|v| v == &user.id).unwrap_or(false);
    if user.role != "admin" && !is_owner {
        return Err(AppError::NotFound(
            "Bạn không có quyền cập nhật trạng thái ứng tuyển này.".to_string(),
        ));
    }
    let updated = crate::db::query(DB_UPDATE_APPLICATION_STATUS)
        .bind(&form.status)
        .bind(&id)
        .bind(&user.id)
        .fetch_optional(pool.db())
        .await
        .map_err(AppError::from)?;
    match updated {
        Some(row) => Ok(Json(ApiResponse::ok(serde_json::json!({
            "id": crate::db::text(&row, "id"),
            "updated_at": crate::db::text(&row, "updated_at"),
        })))),
        None => Err(AppError::NotFound("Ứng tuyển không tìm thấy.".to_string())),
    }
}

pub async fn withdraw_application(
    State(pool): State<DbPool>,
    Path(id): Path<String>,
    user: Option<Extension<AuthUser>>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let user = authenticated_user(user)?;
    let application = crate::db::query(
        r#"SELECT id, status::text AS status FROM applications WHERE id::text = $1 AND user_id::text = $2"#
    )
    .bind(&id)
    .bind(&user.id)
    .fetch_optional(pool.db())
    .await
    .map_err(AppError::from)?;
    let application = match application {
        Some(row) => row,
        None => return Err(AppError::NotFound(
            "Ứng tuyển không tìm thấy hoặc bạn không có quyền rút.".to_string(),
        )),
    };
    let status = crate::db::text(&application, "status");
    if status == "accepted" || status == "rejected" {
        return Err(AppError::Conflict(
            "Không thể rút ứng tuyển đã được chấp nhận hoặc từ chối.".to_string(),
        ));
    }
    let updated = crate::db::query(DB_UPDATE_APPLICATION_STATUS)
        .bind(&"withdrawn".to_string())
        .bind(&id)
        .bind(&user.id)
        .fetch_optional(pool.db())
        .await
        .map_err(AppError::from)?;
    match updated {
        Some(row) => Ok(Json(ApiResponse::ok(serde_json::json!({
            "id": crate::db::text(&row, "id"),
            "updated_at": crate::db::text(&row, "updated_at"),
        })))),
        None => Err(AppError::NotFound("Ứng tuyển không tìm thấy.".to_string())),
    }
}

pub async fn upload_resume(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    mut multipart: axum::extract::Multipart,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let user = authenticated_user(user)?;

    let mut data: Vec<u8> = Vec::new();
    let mut original_name = String::from("resume");
    let mut mime_type = String::from("application/octet-stream");
    while let Some(mut field) = multipart.next_field().await.map_err(AppError::from)? {
        if let Some(name) = field.file_name() {
            original_name = name.to_string();
        }
        if let Some(mime) = field.content_type() {
            mime_type = mime.to_string();
        }
        let mut chunk = Vec::new();
        while let Some(bytes) = field.chunk().await.map_err(AppError::from)? {
            chunk.extend_from_slice(&bytes);
        }
        data = chunk;
        break;
    }

    if data.is_empty() {
        return Err(AppError::BadRequest(
            "Chưa có tập tin nào được tải lên.".to_string(),
        ));
    }

    let dir = uploads_dir();
    fs::create_dir_all(&dir).map_err(AppError::from)?;
    let timestamp = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .expect("time went backwards")
        .as_millis();
    let safe_name = original_name
        .chars()
        .map(|c| {
            if c.is_alphanumeric() || c == '.' || c == '-' {
                c
            } else {
                '_'
            }
        })
        .collect::<String>();
    let object_name = format!("{}-{}", timestamp, safe_name);
    let file_url = format!("/api/storage/media/{}", object_name);
    let filepath = dir.join(&object_name);
    fs::write(&filepath, &data).map_err(AppError::from)?;
    let size_kb = (data.len() as f64 / 1024.0).round() as f64;

    let created = crate::db::query(DB_INSERT_USER_FILE)
        .bind(uuid::Uuid::new_v4())
        .bind(&user.id)
        .bind(&original_name)
        .bind(&file_url)
        .bind(&mime_type)
        .bind(&size_kb)
        .fetch_one(pool.db())
        .await
        .map_err(AppError::from)?;
    Ok(Json(ApiResponse::ok(serde_json::json!({
        "id": crate::db::text(&created, "id"),
        "original_name": crate::db::text(&created, "original_name"),
        "file_url": crate::db::text(&created, "file_url"),
        "mime_type": crate::db::text(&created, "mime_type"),
        "size_kb": crate::db::num(&created, "size_kb"),
        "created_at": crate::db::text(&created, "created_at"),
    }))))
}

pub async fn get_ai_advice(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let user = authenticated_user(user)?;

    let user_row = crate::db::query(
        r#"SELECT id, full_name, email, avatar_url, role::text AS role, mbti_type FROM users WHERE id::text = $1"#
    )
    .bind(&user.id)
    .fetch_optional(pool.db())
    .await
    .map_err(AppError::from)?;
    let user_row = match user_row {
        Some(row) => row,
        None => return Err(AppError::NotFound(
            "Không tìm thấy thông tin người dùng.".to_string(),
        )),
    };
    let skills = crate::db::query(DB_SELECT_USER_SKILL)
        .bind(&user.id)
        .fetch_all(pool.db())
        .await
        .map_err(AppError::from)?;
    let careers = crate::db::query(DB_SELECT_USER_CAREER)
        .bind(&user.id)
        .fetch_all(pool.db())
        .await
        .map_err(AppError::from)?;

    let ai_input = serde_json::json!({
        "user_id": user.id,
        "full_name": crate::db::text(&user_row, "full_name"),
        "skills": skills
            .iter()
            .map(|row| format!(
                "{} ({})",
                crate::db::text(&row, "skill_name"),
                crate::db::text(&row, "proficiency_level")
            ))
            .collect::<Vec<String>>(),
        "mbti_type": crate::db::opt_text(&user_row, "mbti_type").unwrap_or_else(|| {
            "Chưa xác định".to_string()
        }),
        "career_aspirations": careers
            .iter()
            .map(|row| crate::db::text(&row, "goal_title"))
            .collect::<Vec<String>>(),
        "recent_keywords": "Phát triển sự nghiệp bền vững",
    });

    let result = proxy_to_ai_service("/api/ai/career/recommend", ai_input).await;
    match result {
        Ok(data) => Ok(Json(ApiResponse::ok(data))),
        Err(e) => {
            error!("ai career advice proxy failed: {}", e);
            Err(AppError::Internal(
                "Dịch vụ tư vấn nghề nghiệp AI hiện chưa khả dụng.".to_string(),
            ))
        }
    }
}

pub async fn suggest_career(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let user = authenticated_user(user)?;

    let skills = crate::db::query(DB_SELECT_USER_SKILL)
        .bind(&user.id)
        .fetch_all(pool.db())
        .await
        .map_err(AppError::from)?;
    let skill_names: Vec<String> = skills
        .iter()
        .map(|row| crate::db::text(&row, "skill_name").to_lowercase())
        .collect();

    let careers = crate::db::query(DB_SELECT_USER_CAREER)
        .bind(&user.id)
        .fetch_all(pool.db())
        .await
        .map_err(AppError::from)?;
    let interests: Vec<String> = careers
        .iter()
        .filter_map(|row| {
            crate::db::opt_text(&row, "goal_title")
                .filter(|v| !v.is_empty())
                .or_else(|| {
                    crate::db::opt_text(&row, "career_path_id")
                        .map(|career| career.replace("-", "").replace("(", "").replace(")", ""))
                })
                .filter(|v| !v.is_empty())
        })
        .collect();

    let body = serde_json::json!({
        "skills": skill_names,
        "interests": interests,
        "experience_level": "beginner",
        "user_id": user.id,
    });
    let ai_result = proxy_to_ai_service("/api/ai/career/recommend-semantic", body).await;

    if let Ok(data) = ai_result {
        if let Some(top_careers) = data.get("top_careers").and_then(|v| v.as_array()) {
            if !top_careers.is_empty() {
                let suggestions = top_careers
                    .iter()
                    .map(|c| serde_json::json!({
                        "career_id": c.get("career_id").cloned().unwrap_or(serde_json::Value::Null),
                        "title": c.get("title").cloned().unwrap_or(serde_json::Value::Null),
                        "field": c.get("field").cloned().unwrap_or(serde_json::Value::Null),
                        "match_score": c.get("match_score").cloned().unwrap_or(serde_json::Value::Null),
                        "explanation": c.get("explanation").cloned().unwrap_or(serde_json::Value::Null),
                        "missing_skills": c.get("missing_skills").cloned().unwrap_or(serde_json::json!([])),
                        "demand_level": c.get("demand_level").cloned().unwrap_or(serde_json::Value::Null),
                        "radar_chart": c.get("radar_chart").cloned().unwrap_or(serde_json::Value::Null),
                    }))
                    .collect::<Vec<serde_json::Value>>();
                return Ok(Json(ApiResponse::ok(serde_json::json!({
                    "input_analysis": {
                        "skills": skill_names,
                        "interests": interests,
                    },
                    "top_suggestions": suggestions,
                    "degraded": data.get("degraded").map(|v| v.is_boolean()).unwrap_or(false),
                    "source": data
                        .get("source")
                        .and_then(|v| v.as_str())
                        .unwrap_or("semantic"),
                }))));
            }
        }
    }

    Ok(Json(ApiResponse::ok(serde_json::json!({
        "input_analysis": {
            "skills": skill_names,
            "interests": interests,
        },
        "top_suggestions": template_suggestions(),
        "degraded": true,
        "source": "template-fallback",
    }))))
}

fn from_json_array(s: &Option<String>) -> serde_json::Value {
    match s {
        Some(v) => {
            match serde_json::from_str::<serde_json::Value>(v) {
                Ok(mut arr) => {
                    if !arr.is_array() {
                        arr = serde_json::Value::Null;
                    }
                    arr
                }
                Err(_) => serde_json::Value::Null,
            }
        }
        None => serde_json::Value::Null,
    }
}
