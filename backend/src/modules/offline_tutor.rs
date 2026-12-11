// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

use crate::common::error::AppError;
use crate::common::response::ApiResponse;
use crate::modules::proxy;
use crate::DbPool;
use axum::extract::State;
use axum::extract::Query;
use axum::Json;
use serde::Deserialize;
use serde_json::Value;

#[derive(Debug, Deserialize)]
pub struct TutorForm {
    action: String,
    topic: String,
    #[serde(default)]
    material_context: Option<String>,
    #[serde(default)]
    difficulty: Option<String>,
    #[serde(default)]
    num_questions: Option<i64>,
    #[serde(default)]
    progression: Option<Value>,
}

fn explain(topic: &str) -> Value {
    let text = format!(
        "**{}** là một khái niệm quan trọng trong chương trình học. ",
        topic
    ) + "Hãy ôn lại lý thuyết cơ sở, luyện tập qua các bài tập mẫu, "
      + "và áp dụng vào các tình huống thực tế.\n\n*Lưu ý: Kết nối tới AI Service thất bại — đang sử dụng bản sao lưu mẫu.*";
    serde_json::json!({
        "action": "explain",
        "topic": topic,
        "degraded": true,
        "source": "backend-template",
        "text": text,
        "model_used": Value::Null,
    })
}

fn practice(payload: &TutorForm) -> Value {
    let num = payload.num_questions.unwrap_or(3).max(1).min(5);
    let mut questions = Vec::new();
    for i in 1..=num {
        questions.push(serde_json::json!({
            "question": format!("[Câu {}] Hãy giải thích lý thuyết liên quan đến {}?", i, payload.topic),
            "answer": "Xem lại các công thức và định lý đã học.",
            "difficulty": payload.difficulty.as_deref().unwrap_or("medium"),
        }));
    }
    serde_json::json!({
        "action": "practice",
        "topic": payload.topic,
        "degraded": true,
        "source": "backend-template",
        "questions": questions,
        "model_used": Value::Null,
        "difficulty": payload.difficulty.as_deref().unwrap_or("medium"),
    })
}

fn suggest(payload: &TutorForm) -> Value {
    let prog = payload.progression.as_ref().unwrap_or(&Value::Null).clone();
    let weak = prog.get("weak_areas").and_then(|a| a.as_array()).and_then(|a| a.first()).unwrap_or(&Value::Null);
    serde_json::json!({
        "action": "suggest",
        "topic": payload.topic,
        "degraded": true,
        "source": "backend-template",
        "next_step": format!("Hãy ôn tập lại {} và chuẩn bị cho bài tiếp theo", weak),
        "resources": Vec::<Value>::new(),
        "estimated_time": "15-20 phút",
        "difficulty": prog.get("current_level").and_then(|v| v.as_str()).unwrap_or("medium"),
        "progression": prog,
        "model_used": Value::Null,
    })
}

fn unknown() -> Value {
    serde_json::json!({
        "action": "unknown",
        "topic": "",
        "degraded": true,
        "source": "backend-template",
        "text": "Hành động chưa được hỗ trợ. Vui lòng sử dụng: explain, practice, hoặc suggest.",
        "model_used": Value::Null,
    })
}

pub async fn tutor(
    State(pool): State<DbPool>,
    Json(form): Json<TutorForm>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let _pool = pool;

    if form.action.is_empty() || form.topic.is_empty() {
        return Err(AppError::BadRequest(
            "Thiếu trường bắt buộc: action và topic".to_string(),
        ));
    }

    let payload: Value = serde_json::json!({
        "action": form.action,
        "topic": form.topic,
        "material_context": form.material_context,
        "difficulty": form.difficulty,
        "num_questions": form.num_questions,
        "progression": form.progression,
    });

    let result = proxy::proxy_to_ai_service("/api/offline/tutor", payload).await;

    match result {
        Ok(data) => Ok(Json(ApiResponse::ok(data))),
        Err(e) => {
            tracing::warn!("Offline tutor proxy failed: {e}");

            let fallback = match form.action.as_str() {
                "explain" => explain(&form.topic),
                "practice" => practice(&form),
                "suggest" => suggest(&form),
                _ => unknown(),
            };

            Ok(Json(ApiResponse::ok(fallback)))
        }
    }
}

pub async fn status(
    State(pool): State<DbPool>,
    Query(_query): Query<serde::de::IgnoredAny>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let _pool = pool;

    match proxy::proxy_get_aiservice("/api/offline/status").await {
        Ok(data) => Ok(Json(ApiResponse::ok(data))),
        Err(e) => {
            tracing::warn!("Offline tutor status proxy failed: {e}");

            Ok(Json(ApiResponse::ok(serde_json::json!({
                "model_loaded": false,
                "model_failed": true,
                "source": "backend-fallback",
                "error": "ai-service unreachable",
            }))))
        }
    }
}
