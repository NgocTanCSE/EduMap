// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

use crate::common::auth::{authenticated_user, AuthUser};
use crate::common::error::AppError;
use crate::common::response::ApiResponse;
use crate::db::pool::DbPool;
use axum::body::Body;
use axum::response::IntoResponse;
use axum::extract::{Extension, Multipart, Path, State};
use axum::http::header::{CONTENT_LENGTH, CONTENT_TYPE};
use axum::http::{Response, StatusCode};
use axum::Json;
use once_cell::sync::Lazy;
use serde::Deserialize;
use serde_json::Value;
use std::fs;
use std::path::PathBuf;

static STORAGE_DIR: Lazy<String> =
    Lazy::new(|| env_var_or("STORAGE_DIR", "/app/uploads"));

struct SupabaseStorage {
    base: String,
    key: String,
    bucket: String,
}

impl SupabaseStorage {
    fn from_env() -> Option<Self> {
        let base = std::env::var("SUPABASE_URL").ok()?.trim_end_matches('/').to_string();
        let key = std::env::var("SUPABASE_SERVICE_KEY").ok()?;
        let bucket = std::env::var("SUPABASE_STORAGE_BUCKET")
            .ok()
            .filter(|v| !v.trim().is_empty())
            .unwrap_or_else(|| "edumap-media".to_string());
        if base.is_empty() || key.trim().is_empty() {
            return None;
        }
        Some(Self { base, key, bucket })
    }

    fn public_url(&self, object: &str) -> String {
        format!("{}/storage/v1/object/public/{}/{}", self.base, self.bucket, object)
    }

    async fn upload(&self, object: &str, bytes: &[u8], mime: &str) -> Result<String, String> {
        let url = format!("{}/storage/v1/object/{}/{}", self.base, self.bucket, object);
        let client = reqwest::Client::new();
        let res = client
            .post(&url)
            .header("Authorization", format!("Bearer {}", self.key))
            .header("apikey", &self.key)
            .header("Content-Type", mime)
            .header("x-upsert", "true")
            .body(bytes.to_vec())
            .send()
            .await
            .map_err(|e| format!("Supabase upload request failed: {e}"))?;
        if !res.status().is_success() {
            let status = res.status();
            let body = res.text().await.unwrap_or_default();
            return Err(format!("Supabase upload HTTP {status}: {body}"));
        }
        Ok(self.public_url(object))
    }

    async fn remove(&self, object: &str) -> Result<(), String> {
        let url = format!("{}/storage/v1/object/{}/{}", self.base, self.bucket, object);
        let client = reqwest::Client::new();
        let res = client
            .delete(&url)
            .header("Authorization", format!("Bearer {}", self.key))
            .header("apikey", &self.key)
            .send()
            .await
            .map_err(|e| format!("Supabase delete request failed: {e}"))?;
        if res.status().is_success() || res.status() == reqwest::StatusCode::NOT_FOUND {
            Ok(())
        }
        else {
            Err(format!("Supabase delete HTTP {}", res.status()))
        }
    }
}

const MAX_UPLOAD_BYTES: usize = 10 * 1024 * 1024;

fn content_type(ext: &str) -> &'static str {
    match ext {
        "jpg" | "jpeg" => "image/jpeg",
        "png" => "image/png",
        "gif" => "image/gif",
        "webp" => "image/webp",
        "svg" => "image/svg+xml",
        "pdf" => "application/pdf",
        "doc" => "application/msword",
        "docx" => "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
        "json" => "application/json",
        "txt" => "text/plain",
        "csv" => "text/csv",
        "html" | "htm" => "application/octet-stream",
        "mp3" => "audio/mpeg",
        "mp4" => "video/mp4",
        "zip" => "application/zip",
        "rar" => "application/x-rar-compressed",
        _ => "application/octet-stream",
    }
}

fn is_disallowed_ext(ext: &str) -> bool {
    matches!(ext, "html" | "htm" | "js" | "mjs" | "svg")
}

fn env_var_or(key: &str, default: &str) -> String {
    std::env::var(key).unwrap_or_else(|_| default.to_string())
}

fn safe_name(name: &str) -> String {
    name.chars()
        .map(|c| {
            if c.is_alphanumeric() || c == '.' || c == '-' || c == '_' {
                c
            } else {
                '_'
            }
        })
        .collect()
}

fn timestamp() -> String {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .expect("time went backwards")
        .as_millis()
        .to_string()
}

#[derive(Deserialize)]
struct MyFile {
    id: String,
    user_id: String,
    original_name: String,
    file_url: String,
    mime_type: String,
    size_kb: f64,
    created_at: String,
}

impl MyFile {
    fn to_json(&self) -> Value {
        serde_json::json!({
            "id": self.id,
            "user_id": self.user_id,
            "original_name": self.original_name,
            "file_url": self.file_url,
            "mime_type": self.mime_type,
            "size_kb": self.size_kb,
            "created_at": self.created_at,
        })
    }

    fn from_row(row: &sqlx::postgres::PgRow) -> Self {
        Self {
            id: crate::db::opt_text(&row, "id").unwrap_or_default(),
            user_id: crate::db::opt_text(&row, "user_id").unwrap_or_default(),
            original_name: crate::db::opt_text(&row, "original_name").unwrap_or_default(),
            file_url: crate::db::opt_text(&row, "file_url").unwrap_or_default(),
            mime_type: crate::db::opt_text(&row, "mime_type").unwrap_or_default(),
            size_kb: crate::db::opt_num(&row, "size_kb").unwrap_or(0.0),
            created_at: crate::db::opt_text(&row, "created_at").unwrap_or_default(),
        }
    }
}

const DB_MY_FILES: &str = r#"
    SELECT "id", "user_id", "original_name", "file_url", "mime_type",
           "size_kb", CAST("created_at" AS TEXT) AS "created_at"
    FROM "user_files"
    WHERE "user_id"::text = $1
    ORDER BY "created_at" DESC
"#;

const DB_USER_FILE_BY_ID: &str = r#"
    SELECT "id", "user_id", "original_name", "file_url", "mime_type",
           "size_kb", CAST("created_at" AS TEXT) AS "created_at"
    FROM "user_files"
    WHERE "id"::text = $1
"#;

const DB_INSERT_FILE: &str = r#"
    INSERT INTO "user_files" ("id", "user_id", "original_name", "file_url",
                              "mime_type", "size_kb", "created_at")
    VALUES ($1::uuid,$2::uuid,$3,$4,$5,$6,NOW())
    RETURNING "id", "user_id", "original_name", "file_url", "mime_type", "size_kb",
              CAST("created_at" AS TEXT) AS "created_at"
"#;

const DB_DELETE_FILE: &str = r#"
    DELETE FROM "user_files" WHERE "id"::text = $1
"#;

pub async fn get_my_files(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let user = authenticated_user(user)?;

    let rows = crate::db::query(DB_MY_FILES)
        .bind(&user.id)
        .fetch_all(pool.db())
        .await
        .map_err(AppError::from)?;

    let files: Vec<Value> = rows
        .into_iter()
        .map(|r| MyFile::from_row(&r).to_json())
        .collect();

    Ok(Json(ApiResponse::ok(serde_json::Value::Array(files))))
}

pub async fn upload_file(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    mut multipart: Multipart,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let user = authenticated_user(user)?;

    let mut data: Vec<u8> = Vec::new();
    let mut original_name = String::from("file");
    let mut mime_type = String::from("application/octet-stream");
    while let Some(mut field) = multipart.next_field().await.map_err(AppError::from)? {
        if let Some(name) = field.file_name() {
            original_name = safe_name(&name);
        }
        if let Some(mime) = field.content_type() {
            mime_type = mime.to_string();
        }
        while let Some(chunk) = field.chunk().await.map_err(AppError::from)? {
            data.extend_from_slice(&chunk);
            if data.len() > MAX_UPLOAD_BYTES {
                return Err(AppError::BadRequest(
                    "Tập tin vượt quá giới hạn 10MB.".to_string(),
                ));
            }
        }
    }

    if data.is_empty() {
        return Err(AppError::BadRequest(
            "Chưa có tập tin nào được tải lên.".to_string(),
        ));
    }

    let upload_ext = original_name
        .rsplit('.')
        .next()
        .unwrap_or("")
        .to_lowercase();
    if is_disallowed_ext(&upload_ext) {
        return Err(AppError::BadRequest(
            "Định dạng tập tin không được phép.".to_string(),
        ));
    }

    let compressed = crate::utils::image_compress::compress_image(&data, &upload_ext);
    if compressed.resized || compressed.bytes.len() != compressed.original_bytes {
        tracing::info!(
            "storage: nén {} → {} bytes (ext {} → {})",
            compressed.original_bytes,
            compressed.bytes.len(),
            upload_ext,
            compressed.ext
        );
    }
    let data = compressed.bytes;
    let stored_ext = compressed.ext.clone();
    let stored_mime = compressed.mime.clone();
    let upload_ext = stored_ext.clone();

    let stem = original_name
        .rsplit_once('.')
        .map(|(s, _)| s.to_string())
        .unwrap_or_else(|| original_name.clone());
    let object_name = format!("{}-{}.{}", timestamp(), safe_name(&stem), upload_ext);
    let size_kb = (data.len() as f64 / 1024.0).round();

    let file_url = match SupabaseStorage::from_env() {
        Some(supabase) => match supabase.upload(&object_name, &data, &stored_mime).await {
            Ok(url) => url,
            Err(e) => {
                tracing::error!("storage: Supabase upload thất bại: {e}");
                return Err(AppError::Internal(
                    "Không lưu được tập tin lên kho đám mây. Vui lòng thử lại.".to_string(),
                ));
            }
        },
        None => {
            let dir = PathBuf::from(STORAGE_DIR.as_str());
            fs::create_dir_all(&dir).map_err(|e| {
                AppError::Internal(format!("không thể tạo thư mục upload: {}", e))
            })?;
            fs::write(dir.join(&object_name), &data).map_err(AppError::from)?;
            format!("/api/storage/media/{}", object_name)
        }
    };

    let created = crate::db::query(DB_INSERT_FILE)
        .bind(uuid::Uuid::new_v4())
        .bind(&user.id)
        .bind(&original_name)
        .bind(&file_url)
        .bind(if stored_mime.is_empty() { &mime_type } else { &stored_mime })
        .bind(&size_kb)
        .fetch_one(pool.db())
        .await
        .map_err(AppError::from)?;

    let file = MyFile::from_row(&created);
    Ok(Json(ApiResponse::ok(file.to_json())))
}

pub async fn serve_media(
    Path(object_name): Path<String>,
) -> Result<Response<Body>, AppError> {
    let safe = safe_name(&object_name);

    let path = PathBuf::from(STORAGE_DIR.as_str()).join(&safe);
    let bytes = match fs::read(&path) {
        Ok(data) => data,
        Err(e) => {
            if e.kind() == std::io::ErrorKind::NotFound {
                return Ok(StatusCode::NOT_FOUND.into_response());
            }
            return Err(AppError::from(e));
        }
    };

    let ext = safe
        .split('.')
        .next_back()
        .unwrap_or("")
        .to_lowercase();

    let mut response = Response::builder().status(StatusCode::OK);
    if let Ok(len) = axum::http::HeaderValue::from_str(&bytes.len().to_string()) {
        response = response.header(CONTENT_LENGTH, len);
    }
    let embeddable = matches!(
        content_type(&ext),
        "image/jpeg" | "image/png" | "image/gif" | "image/webp" | "image/svg+xml" | "application/pdf"
    );
    response = response.header(
        axum::http::header::HeaderName::from_static("x-content-type-options"),
        axum::http::HeaderValue::from_static("nosniff"),
    );
    if !embeddable {
        if let Ok(disposition) = axum::http::HeaderValue::from_str(&format!(
            "attachment; filename=\"{}\"",
            safe.replace('"', "")
        )) {
            response = response.header(axum::http::header::CONTENT_DISPOSITION, disposition);
        }
    }
    let response = response
        .header(CONTENT_TYPE, axum::http::HeaderValue::from_static(content_type(&ext)))
        .body(Body::from(bytes))
        .expect("build media response");

    Ok(response)
}

pub async fn delete_file(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Path(id): Path<String>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let user = authenticated_user(user)?;

    let user_file = crate::db::query(DB_USER_FILE_BY_ID)
        .bind(&id)
        .fetch_optional(pool.db())
        .await
        .map_err(AppError::from)?;

    let user_file = match user_file {
        Some(r) => r,
        None => return Err(AppError::NotFound("Không tìm thấy tập tin".to_string())),
    };

    if crate::db::text(&user_file, "user_id") != user.id {
        return Err(AppError::Forbidden(
            "Bạn không có quyền xóa tập tin này".to_string(),
        ));
    }

    let file_url = crate::db::opt_text(&user_file, "file_url").unwrap_or_default();

    if file_url.starts_with("http") {

        let object_name = file_url
            .split("/object/public/")
            .nth(1)
            .and_then(|rest| rest.split_once('/').map(|(_, obj)| obj))
            .unwrap_or_else(|| file_url.rsplit('/').next().unwrap_or(&id))
            .to_string();
        if let Some(supabase) = SupabaseStorage::from_env() {
            if let Err(e) = supabase.remove(&object_name).await {

                tracing::warn!("storage: xoá Supabase thất bại ({object_name}): {e}");
            }
        }
    }
    else {
        let object_name = file_url.rsplit('/').next().unwrap_or(&id);
        let file_path = PathBuf::from(STORAGE_DIR.as_str()).join(safe_name(object_name));
        if fs::remove_file(&file_path).is_err() {

            tracing::debug!(path = ?file_path, "không tìm thấy file, bỏ qua xóa trên đĩa");
        }
    }

    crate::db::query(DB_DELETE_FILE)
        .bind(&id)
        .execute(pool.db())
        .await
        .map_err(AppError::from)?;

    Ok(Json(ApiResponse::ok(serde_json::json!({
        "success": true,
        "message": "Đã xóa tập tin.",
    }))))
}
