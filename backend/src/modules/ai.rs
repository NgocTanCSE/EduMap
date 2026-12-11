// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

use crate::common::auth::AuthUser;
use crate::common::error::AppError;
use crate::common::response::ApiResponse;
use crate::db::pool::DbPool;
use axum::extract::{Extension, Json, Path, Query, State};
use axum::body::Body;
use axum::http::HeaderMap;
use axum::http::Request;
use axum::http::StatusCode;
use axum::response::{IntoResponse, Response};
use bytes::Bytes;
use axum::body::to_bytes;
use serde::{Deserialize, Serialize};
use std::time::Duration;
use tokio::time::sleep;

const AI_CHAT_STREAM_PATHS: &[&str] = &["/api/ai/chat/stream", "/chat/stream"];

const AI_CHAT_PATH: &str = "/api/ai/chat";
const AI_AGENT_CHAT_PATH: &str = "/api/ai/agent/chat";
const AI_SEARCH_PATH: &str = "/api/ai/search";
const AI_SPEECH_PATH: &str = "/api/ai/speech/to-text";

fn ai_service_timeout_seconds() -> u64 {
    std::env::var("AI_SERVICE_TIMEOUT")
        .ok()
        .and_then(|v| v.parse().ok())
        .unwrap_or(45)
}

const STREAM_RETRY_ATTEMPTS: u32 = 3;
const STREAM_RETRY_DELAY_MS: u64 = 2000;

pub const MAX_BODY: usize = 10 * 1024 * 1024;

fn ai_api_key() -> Option<String> {
    match std::env::var("AI_API_KEY") {
        Ok(key) if !key.trim().is_empty() => Some(key),
        _ => None,
    }
}

const DEGRADED_FINAL_TOKEN: &str = "data: {\"token\": \"\", \"is_final\": true, \"done\": true}\n\n";
const DEGRADED_DONE: &str = "data: {\"done\": true}\n\n";

#[derive(Debug, Deserialize)]
pub struct ChatStreamRequest {
    pub message: String,
    pub history: Vec<ChatMessage>,
    pub context: Option<serde_json::Value>,
    pub session_id: Option<String>,
}

#[derive(Debug, Deserialize, Serialize)]
pub struct ChatMessage {
    pub role: String,
    pub content: String,
}

#[derive(Debug, Deserialize)]
pub struct SearchQuery {
    pub q: String,
    #[serde(default)]
    pub limit: Option<u32>,
}

#[derive(Debug, Deserialize)]
pub struct SpeechRequest {
    pub audio_base64: Option<String>,
    pub language: Option<String>,
}

#[allow(dead_code)]
struct StreamResult {
    body: Vec<u8>,
    sources: Vec<serde_json::Value>,
    full_reply: String,
}

fn is_retryable(error: &reqwest::Error) -> bool {
    error.is_timeout() || error.is_connect()
}

fn build_stream_payload(payload: &ChatStreamRequest, user_id: Option<&str>) -> serde_json::Value {
    let sid = match user_id {
        Some(id) => format!("sess_{}", id),
        None => payload.session_id.clone().unwrap_or_default(),
    };
    let mut context = payload.context.clone().unwrap_or_else(|| serde_json::Value::Null);
    if context.is_null() {
        context = serde_json::json!({});
    }
    context["session_id"] = serde_json::Value::from(sid.clone());
    serde_json::json!({
        "message": payload.message,
        "history": payload.history,
        "context": context,
        "user_id": user_id,
    })
}

async fn stream_proxy(paths: &[&str], payload: &serde_json::Value) -> Result<StreamResult, AppError> {
    let client = build_client();
    let ai_service_url = crate::config::AI_SERVICE_URL.as_str();
    let mut path_index = 0;

    let mut last_error: Option<reqwest::Error> = None;
    for attempt in 0..STREAM_RETRY_ATTEMPTS {
        let stream_path = match paths.get(path_index) {
            Some(path) => path,
            None => break,
        };
        let url = format!("{}{}", ai_service_url, stream_path);
        let mut request = client
            .post(&url)
            .json(payload)
            .timeout(Duration::from_secs(ai_service_timeout_seconds()));
        if let Some(key) = ai_api_key() {
            request = request.header("X-API-Key", key);
        }
        match request.send().await {
            Ok(response) => {
                if response.status() == StatusCode::NOT_FOUND && path_index + 1 < paths.len() {

                    path_index += 1;
                    continue;
                }
                let body = response.bytes().await.map_err(AppError::from)?;
                let (sources, full_reply) = parse_sse(&body);
                return Ok(StreamResult { body: body.to_vec(), sources, full_reply });
            }
            Err(error) => {
                let needs_break = attempt + 1 >= STREAM_RETRY_ATTEMPTS || !is_retryable(&error);
                last_error = Some(error);
                if needs_break {
                    break;
                }
                let delay = Duration::from_millis(STREAM_RETRY_DELAY_MS);
                sleep(delay).await;
            }
        }
    }
    Err(AppError::Io(
        last_error
            .map(|e| e.to_string())
            .unwrap_or_else(|| "ai-service not reachable".to_string()),
    ))
}

async fn json_proxy(path: &str, payload: &serde_json::Value) -> Result<serde_json::Value, AppError> {
    let client = build_client();
    for attempt in 0..5 {
        let mut request = client
            .post(&format!("{}{}", crate::config::AI_SERVICE_URL.as_str(), path))
            .json(payload)
            .timeout(Duration::from_secs(ai_service_timeout_seconds()));
        if let Some(key) = ai_api_key() {
            request = request.header("X-API-Key", key);
        }
        match request.send().await {
            Ok(response) => return Ok(response.json().await.map_err(AppError::from)?),
            Err(error) => {
                if attempt + 1 >= 5 || !is_retryable(&error) {
                    return Err(AppError::Io(error.to_string()));
                }
                sleep(Duration::from_millis(3000)).await;
            }
        }
    }
    Err(AppError::Io("ai-service request exhaustion".to_string()))
}

fn build_client() -> reqwest::Client {
    reqwest::Client::builder()
        .timeout(Duration::from_secs(ai_service_timeout_seconds()))
        .connect_timeout(Duration::from_secs(10))
        .build()
        .expect("build ai-service request client")
}

fn parse_sse(body: &[u8]) -> (Vec<serde_json::Value>, String) {
    let mut sources: Vec<serde_json::Value> = Vec::new();
    let mut full_reply = String::new();
    let text = match std::str::from_utf8(body) {
        Ok(text) => text,
        Err(_) => return (sources, full_reply),
    };
    for chunk in text.split("\n\n") {
        let line = chunk.trim();
        let data_str = match line.strip_prefix("data: ") {
            Some(data_str) => data_str.trim(),
            None => continue,
        };
        if data_str.is_empty() || data_str == "[DONE]" {
            continue;
        }
        match serde_json::from_str::<serde_json::Value>(data_str) {
            Ok(parsed) => {
                if let Some(sources_field) = parsed.get("sources") {
                    if sources_field.is_array() {

                        sources.extend(sources_field.as_array().unwrap().clone());
                    }
                }
                if let Some(token) = parsed.get("token").and_then(|t| t.as_str()) {
                    full_reply.push_str(token);
                }
            }
            Err(_) => continue,
        }
    }
    (sources, full_reply)
}

fn build_degraded_body(reply: &str) -> Vec<u8> {
    let sources = serde_json::Value::Array(vec![]);
    let meta = serde_json::json!({"sources": sources, "meta": true});
    let mut body: Vec<u8> = Vec::new();
    body.extend_from_slice(b"data: ");
    body.extend_from_slice(meta.to_string().as_bytes());
    body.extend_from_slice(b"\n\n");
    for token in split_words(reply) {
        let token_json = serde_json::json!({"token": token, "is_final": false});
        body.extend_from_slice(b"data: ");
        body.extend_from_slice(token_json.to_string().as_bytes());
        body.extend_from_slice(b"\n\n");
    }
    body.extend_from_slice(DEGRADED_FINAL_TOKEN.as_bytes());
    body.extend_from_slice(DEGRADED_DONE.as_bytes());
    body
}

fn split_words(text: &str) -> Vec<String> {
    text.split_whitespace()
        .map(|word| format!("{} ", word))
        .collect()
}

fn degraded_stream_reply(message: &str, detail: &str) -> String {
    let short_question = message.chars().take(40).collect::<String>();
    format!(
        "Xin lỗi, trợ lý AI hiện chưa phản hồi được. {}\n\nCâu hỏi đã ghi nhận: \"{}\"\n\nBạn vui lòng thử lại sau khoảng 1 phút. Trong lúc chờ, bạn vẫn dùng được các mục: Bản đồ, Học bổng, Việc làm – Thực tập, Tài liệu học tập.",
        detail,
        short_question,
    )
}

async fn save_history(pool: &DbPool, user_id: &str, message: &str, sources: &serde_json::Value) -> Result<(), AppError> {
    crate::db::query(
        r#"
        INSERT INTO chat_histories (user_id, message, response, context, created_at)
        VALUES ($1::uuid,$2,$3,$4::jsonb,NOW())
        "#,
    )
    .bind(&user_id)
    .bind(&message)
    .bind("degraded")
    .bind(&serde_json::json!({"sources": sources}))
    .execute(pool.db())
    .await
    .map_err(AppError::from)
    .map(|_| ())
}

fn build_stream_response(body: Vec<u8>) -> Result<Response, AppError> {
    let bytes = Bytes::from(body);
    Ok(Response::builder()
        .status(StatusCode::OK)
        .header("Content-Type", "text/event-stream")
        .header("Cache-Control", "no-cache")
        .header("Connection", "keep-alive")
        .header("X-Accel-Buffering", "no")
        .body(axum::body::Body::from(bytes))
        .expect("build stream response"))
}

pub async fn chat_stream(
    State(pool): State<DbPool>,
    Extension(user): Extension<AuthUser>,
    Json(payload): Json<ChatStreamRequest>,
) -> Result<Response, AppError> {
    if payload.message.trim().is_empty() {
        return Err(AppError::BadRequest("Tin nhắn không được để trống.".to_string()));
    }
    chat_stream_inner(&payload, Some(user.id.as_str()), &pool).await
}

pub async fn agent_chat_stream(
    State(pool): State<DbPool>,
    Extension(user): Extension<AuthUser>,
    Json(payload): Json<ChatStreamRequest>,
) -> Result<Response, AppError> {
    if payload.message.trim().is_empty() {
        return Err(AppError::BadRequest("Tin nhắn không được để trống.".to_string()));
    }
    chat_stream_inner(&payload, Some(user.id.as_str()), &pool).await
}

pub async fn chat_stream_inner(
    payload: &ChatStreamRequest,
    user_id: Option<&str>,
    pool: &DbPool,
) -> Result<Response, AppError> {
    match stream_proxy(AI_CHAT_STREAM_PATHS, &build_stream_payload(payload, user_id)).await {
        Ok(StreamResult { body, sources, .. }) => {

            if let Some(id) = user_id {
                let context = serde_json::json!({ "sources": sources });
                let _ = save_history(pool, id, &payload.message, &context).await;
            }
            return build_stream_response(body);
        }
        Err(error) => {
            let reply = degraded_stream_reply(&payload.message, &error.to_string());
            let body = build_degraded_body(&reply);
            let response = build_stream_response(body)?;

            if let Some(id) = user_id {
                let _ = save_history(pool, id, &payload.message, &serde_json::json!([])).await;
            }
            return Ok(response);
        }
    }
}

pub async fn chat(
    State(_pool): State<DbPool>,
    Extension(user): Extension<AuthUser>,
    Json(payload): Json<ChatStreamRequest>,
) -> Result<Response, AppError> {
    let payload_value = serde_json::json!({
        "message": payload.message,
        "history": payload.history,
        "context": payload.context,
        "user_id": Some(user.id),
        "session_id": payload.session_id,
    });
    let result = json_proxy(AI_CHAT_PATH, &payload_value).await;
    match result {
        Ok(value) => {

            let data = value
                .get("reply")
                .cloned()
                .unwrap_or_else(|| serde_json::Value::String("".to_string()));
            let sources = value.get("sources").cloned().unwrap_or_else(|| serde_json::Value::Array(vec![]));
            Ok(axum::Json(ApiResponse::<serde_json::Value>::ok(serde_json::json!({
                "reply": data,
                "sources": sources,
            }))).into_response())
        }
        Err(error) => {
            let reply = degraded_stream_reply(&payload.message, &error.to_string());
            Ok(axum::Json(ApiResponse::<serde_json::Value>::ok(serde_json::json!({
                "reply": reply,
                "sources": Vec::<serde_json::Value>::new(),
                "degraded": true,
            }))).into_response())
        }
    }
}

pub async fn agent_chat(
    State(pool): State<DbPool>,
    Extension(user): Extension<AuthUser>,
    Json(payload): Json<ChatStreamRequest>,
) -> Result<Response, AppError> {
    agent_chat_inner(&payload, &pool, &user).await
}

pub async fn agent_chat_inner(
    payload: &ChatStreamRequest,
    _pool: &DbPool,
    user: &AuthUser,
) -> Result<Response, AppError> {
    let sid = format!("sess_{}", user.id);
    let payload_value = serde_json::json!({
        "message": payload.message,
        "history": payload.history,
        "context": payload.context,
        "user_id": Some(user.id.clone()),
        "session_id": Some(sid),
    });
    match json_proxy(AI_AGENT_CHAT_PATH, &payload_value).await {
        Ok(value) => Ok(axum::Json(ApiResponse::<serde_json::Value>::ok(value)).into_response()),
        Err(error) => {
            let reply = "Xin lỗi, trợ lý bản đồ AI hiện chưa phản hồi được. Máy chủ AI đang khởi động lại. Bạn thử lại sau 1 phút nhé.";
            Ok(axum::Json(ApiResponse::<serde_json::Value>::ok(serde_json::json!({
                "answer": reply,
                "sources": Vec::<serde_json::Value>::new(),
                "degraded": true,
                "reason": format!("ai-service unreachable: {}", error),
            }))).into_response())
        }
    }
}

pub async fn history(
    State(pool): State<DbPool>,
    Extension(user): Extension<AuthUser>,
) -> Result<Response, AppError> {
    let raw_rows = crate::db::query(
        r#"
        SELECT id::text AS id, user_id::text AS user_id, message, response,
               context::text AS context, CAST(created_at AS TEXT) AS created_at
        FROM chat_histories
        WHERE user_id::text = $1
        ORDER BY created_at ASC
        LIMIT 50
        "#,
    )
    .bind(&user.id)
    .fetch_all(pool.db())
    .await
    .map_err(AppError::from)?;
    let rows = raw_rows
        .iter()
        .map(|r| {
            let row: ChatHistoryRow = sqlx::FromRow::from_row(r).map_err(AppError::from)?;
            Ok(row)
        })
        .collect::<Result<Vec<ChatHistoryRow>, AppError>>()?;
    let messages: Vec<serde_json::Value> = rows
        .iter()
        .map(|row| {
            serde_json::json!({
                "id": row.id,
                "message": row.message,
                "response": row.response,
                "context": row.context,
                "created_at": row.created_at,
            })
        })
        .collect();
    Ok(axum::Json(ApiResponse::<Vec<serde_json::Value>>::ok(messages)).into_response())
}

pub async fn search(
    Query(query): Query<SearchQuery>,
) -> Result<Response, AppError> {
    if query.q.trim().is_empty() {
        return Ok(axum::Json(ApiResponse::<serde_json::Value>::ok(serde_json::json!({
            "success": true,
            "data": Vec::<serde_json::Value>::new(),
        }))).into_response());
    }
    let limit = query.limit.unwrap_or(5);
    let query = percent_encoding::utf8_percent_encode(&query.q, percent_encoding::NON_ALPHANUMERIC);
    let url = format!("{}{}?q={}&limit={}", crate::config::AI_SERVICE_URL.as_str(), AI_SEARCH_PATH, query, limit);
    let client = build_client();
    let mut request = client.get(&url);
    if let Some(key) = ai_api_key() {
        request = request.header("X-API-Key", key);
    }
    let response = request.send().await.map_err(AppError::from)?;
    let data = response.json::<serde_json::Value>().await.map_err(AppError::from)?;

    let output = serde_json::json!({
        "success": data.get("status").map(|s| s == "success").unwrap_or(true),
        "data": data.get("data").cloned().unwrap_or_else(|| serde_json::Value::Array(vec![])),
    });
    Ok(axum::Json(ApiResponse::<serde_json::Value>::ok(output)).into_response())
}

pub async fn speech_to_text(
    Json(payload): Json<SpeechRequest>,
) -> Result<Response, AppError> {
    let json = serde_json::json!({
        "audio_base64": payload.audio_base64,
        "language": payload.language,
    });
    let client = build_client();
    let mut request = client
        .post(format!("{}{}", crate::config::AI_SERVICE_URL.as_str(), AI_SPEECH_PATH))
        .json(&json)
        .timeout(Duration::from_secs(30));
    if let Some(key) = ai_api_key() {
        request = request.header("X-API-Key", key);
    }
    let response = request
        .send()
        .await
        .map_err(AppError::from)?;
    let body = response.bytes().await.map_err(AppError::from)?;
    let data = serde_json::from_slice::<serde_json::Value>(&body).unwrap_or_else(|_| serde_json::Value::Null);
    Ok(axum::Json(ApiResponse::<serde_json::Value>::ok(data)).into_response())
}

pub async fn proxy(
    Path(rest): Path<String>,
    _user: Option<Extension<AuthUser>>,
    req: Request<Body>,
) -> Result<Response<Body>, AppError> {

    let mut target = format!(
        "{}/api/ai/{}",
        crate::config::AI_SERVICE_URL.as_str(),
        rest
    );

    target = target.trim_end_matches('/').to_string();

    let method = req.method().clone();
    let mut forwarded: HeaderMap = HeaderMap::new();
    for (name, value) in req.headers().iter() {
        if !IS_SERVER_ONLY_HEADER.contains(&name.as_str()) {

            forwarded.insert(name.clone(), value.clone());
        }
    }

    let body = to_bytes(req.into_body(), MAX_BODY).await.map_err(AppError::from)?;
    let client = build_client();
    let mut request = client
        .request(method.clone(), &target)
        .headers(forwarded)
        .body(reqwest::Body::from(body.to_vec()))
        .timeout(Duration::from_secs(ai_service_timeout_seconds()));
    if let Some(key) = ai_api_key() {
        request = request.header("X-API-Key", key);
    }
    let response = request
        .send()
        .await
        .map_err(AppError::from)?;
    let (status, response_headers) = (response.status(), response.headers().clone());
    let bytes = response.bytes().await.map_err(AppError::from)?;
    let mut builder = Response::builder().status(status);

    for (name, value) in response_headers.iter() {
        builder = builder.header(name, value);
    }
    Ok(builder
        .body(axum::body::Body::from(bytes))
        .expect("build proxy response"))
}

const IS_SERVER_ONLY_HEADER: &[&str] = &[
    "connection",
    "keep-alive",
    "proxy-authenticate",
    "proxy-authorization",
    "te",
    "trailers",
    "transfer-encoding",
    "upgrade",
    "content-length",
];

#[allow(dead_code)]
#[derive(Debug, sqlx::FromRow)]
pub struct ChatHistoryRow {
    pub id: String,
    pub user_id: Option<String>,
    pub message: String,
    pub response: String,
    pub context: Option<serde_json::Value>,
    pub created_at: Option<chrono::DateTime<chrono::Utc>>,
}
