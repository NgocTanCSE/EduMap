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
use sha2::{Digest, Sha256};

const NETWORK: &str = "Polygon PoS (EduMap Layer 2)";
const CONTRACT: &str = "0x742d35Cc6634C0532925a3b844Bc454e4438f44e";
const CONFIRMATIONS: i64 = 128;

fn now_ts() -> i64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .unwrap_or_default()
        .as_millis() as i64
}

fn now_iso() -> String {
    Utc::now().to_rfc3339()
}

#[derive(Debug, Deserialize)]
pub struct IssueForm {
    user_id: String,
    cert_code: String,
    template_name: String,
}

pub fn sign_certificate(user_id: &str, cert_code: &str, template_name: &str) -> Value {
    let data_to_sign = format!("{}:{}:{}:{}", user_id, cert_code, template_name, now_ts());

    let hash = Sha256::digest(data_to_sign.as_bytes());
    let tx_hash = format!("0x{:x}", hash);

    serde_json::json!({
        "network": NETWORK,
        "contract_address": CONTRACT,
        "tx_hash": tx_hash,
        "block_height": (now_ts() / 1000) as i64 - 200_000_000,
        "timestamp": now_iso(),
        "status": "CONFIRMED",
        "demo": true,
        "explorer_url": format!("https://polygonscan.com/tx/{}", tx_hash),
    })
}

pub fn verify_hash(tx_hash: &str) -> Value {
    let is_valid = tx_hash.starts_with("0x") && tx_hash.len() == 66;

    serde_json::json!({
        "is_valid": is_valid,
        "network": NETWORK,
        "confirmations": CONFIRMATIONS,
        "demo": true,
    })
}

pub async fn issue_certificate(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Json(body): Json<IssueForm>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let _user = authenticated_user(user)?;
    let _pool = pool;

    if body.user_id.is_empty() || body.cert_code.is_empty() || body.template_name.is_empty() {
        return Err(AppError::BadRequest(
            "Thiếu thông tin cần thiết (userId, certCode, templateName).".to_string(),
        ));
    }

    let metadata = sign_certificate(&body.user_id, &body.cert_code, &body.template_name);
    Ok(Json(ApiResponse::ok(metadata)))
}

pub async fn verify(
    State(pool): State<DbPool>,
    Path(code): Path<String>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let _pool = pool;
    let hash = verify_hash(&code);

    Ok(Json(ApiResponse::ok(hash)))
}
