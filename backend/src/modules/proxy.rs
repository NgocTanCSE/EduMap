// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

use crate::common::error::AppError;
use axum::body::Body;
use axum::http::Response;
use reqwest::Client;
use serde_json::Value;
use std::time::Duration;

pub const AI_PROXY_TIMEOUT: u64 = 45;

pub const ROUTING_PROXY_TIMEOUT: u64 = 60;

const SERVICE_USER_AGENT: &str = "EduMap/1.0 (+https://github.com/NgocTanCSE/EduMap)";

fn build_client(timeout: u64) -> Client {
    Client::builder()
        .timeout(Duration::from_secs(timeout))
        .connect_timeout(Duration::from_secs(10))
        .user_agent(SERVICE_USER_AGENT)
        .build()
        .expect("build proxy request client")
}

fn ai_api_key() -> Option<String> {
    match std::env::var("AI_API_KEY") {
        Ok(key) if !key.trim().is_empty() => Some(key),
        _ => None,
    }
}

pub async fn proxy_to_ai_service(path: &str, body: Value) -> Result<Value, AppError> {
    let client = build_client(AI_PROXY_TIMEOUT);
    let target = format!("{}{}", crate::config::AI_SERVICE_URL.as_str(), path);
    let result = proxy_post_with_retries(&client, &target, body).await;
    result
}

pub async fn proxy_get_aiservice(path: &str) -> Result<Value, AppError> {
    let client = build_client(AI_PROXY_TIMEOUT);
    let target = format!("{}{}", crate::config::AI_SERVICE_URL.as_str(), path);
    proxy_get_with_retries(&client, &target).await
}

pub async fn proxy_get_aiservice_response(path: &str) -> Result<Response<Body>, AppError> {
    let client = build_client(AI_PROXY_TIMEOUT);
    let target = format!("{}{}", crate::config::AI_SERVICE_URL.as_str(), path);
    for attempt in 0..5 {
        let mut request = client
            .get(&target)
            .timeout(Duration::from_secs(AI_PROXY_TIMEOUT));
        if let Some(key) = ai_api_key() {
            request = request.header("X-API-Key", key);
        }
        match request.send().await {
            Ok(response) => {

                let status = response.status();
                let headers = response.headers().clone();
                let bytes = response.bytes().await.map_err(AppError::from)?;
                let mut builder = Response::builder().status(status);

                for (name, value) in headers.iter() {
                    builder = builder.header(name, value);
                }
                return Ok(builder
                    .body(Body::from(bytes))
                    .expect("build ai-service proxy response"));
            }
            Err(error) => {
                if attempt + 1 >= 5 || !is_retryable(&error) {
                    return Err(AppError::Io(error.to_string()));
                }
                tracing::warn!("ai-service request failed (retry {}/5)", attempt + 1);
                tokio::time::sleep(Duration::from_secs(3)).await;
                continue;
            }
        }
    }
    Err(AppError::Io("ai-service request exhaustion".to_string()))
}

pub async fn proxy_get_routing(path: &str) -> Result<Value, AppError> {
    let client = build_client(ROUTING_PROXY_TIMEOUT);
    let target = format!("{}{}", crate::config::ROUTING_SERVICE_URL.as_str(), path);
    for attempt in 0..2 {
        let request = client
            .get(&target)
            .timeout(Duration::from_secs(ROUTING_PROXY_TIMEOUT));
        match request.send().await {
            Ok(response) => match response.status().is_success() {
                true => return response.json::<Value>().await.map_err(AppError::from),
                false => {
                    if attempt + 1 >= 2 {
                        let status = response.status();
                        let text = response.text().await.unwrap_or_default();
                        return Err(AppError::Internal(format!(
                            "routing error {}: {}",
                            status,
                            text
                        )));
                    }
                    tracing::warn!("routing returned non-success (retry {}/2)", attempt + 1);
                    tokio::time::sleep(Duration::from_secs(1)).await;
                }
            },
            Err(error) => {
                if attempt + 1 >= 2 || !is_retryable(&error) {
                    return Err(AppError::Io(error.to_string()));
                }
                tracing::warn!("routing request failed (retry {}/2)", attempt + 1);
                tokio::time::sleep(Duration::from_secs(1)).await;
            }
        }
    }
    Err(AppError::Io("routing request exhaustion".to_string()))
}

async fn proxy_post_with_retries(
    client: &Client,
    target: &str,
    body: Value,
) -> Result<Value, AppError> {
    for attempt in 0..5 {
        let mut request = client
            .post(target)
            .json(&body)
            .timeout(Duration::from_secs(AI_PROXY_TIMEOUT));
        if let Some(key) = ai_api_key() {
            request = request.header("X-API-Key", key);
        }
        match request.send().await {
            Ok(response) => match response.status().is_success() {
                true => return response.json::<Value>().await.map_err(AppError::from),
                false => {
                    let status = response.status();
                    if attempt + 1 >= 5 {
                        let text = response.text().await.unwrap_or_default();
                        return Err(AppError::Internal(format!(
                            "ai-service error {}: {}",
                            status,
                            text
                        )));
                    }
                    tracing::warn!("ai-service returned {} (retry {}/5)", status, attempt + 1);
                    tokio::time::sleep(Duration::from_secs(3)).await;
                    continue;
                }
            },
            Err(error) => {
                if attempt + 1 >= 5 || !is_retryable(&error) {
                    return Err(AppError::Io(error.to_string()));
                }
                tracing::warn!("ai-service request failed (retry {}/5)", attempt + 1);
                tokio::time::sleep(Duration::from_secs(3)).await;
                continue;
            }
        }
    }
    Err(AppError::Io("ai-service request exhaustion".to_string()))
}

async fn proxy_get_with_retries(client: &Client, target: &str) -> Result<Value, AppError> {
    let to_ai = target.starts_with(crate::config::AI_SERVICE_URL.as_str());
    for attempt in 0..5 {
        let mut request = client
            .get(target)
            .timeout(Duration::from_secs(AI_PROXY_TIMEOUT));
        if to_ai {
            if let Some(key) = ai_api_key() {
                request = request.header("X-API-Key", key);
            }
        }
        match request.send().await {
            Ok(response) => match response.status().is_success() {
                true => return response.json::<Value>().await.map_err(AppError::from),
                false => {
                    let status = response.status();
                    if attempt + 1 >= 5 {
                        let text = response.text().await.unwrap_or_default();
                        return Err(AppError::Internal(format!(
                            "error {}: {}",
                            status,
                            text
                        )));
                    }
                    tracing::warn!("error {} (retry {}/5)", status, attempt + 1);
                    tokio::time::sleep(Duration::from_secs(3)).await;
                    continue;
                }
            },
            Err(error) => {
                if attempt + 1 >= 5 || !is_retryable(&error) {
                    return Err(AppError::Io(error.to_string()));
                }
                tracing::warn!("request failed (retry {}/5)", attempt + 1);
                tokio::time::sleep(Duration::from_secs(3)).await;
                continue;
            }
        }
    }
    Err(AppError::Io("request exhaustion".to_string()))
}

fn is_retryable(error: &reqwest::Error) -> bool {
    error.is_timeout() || error.is_connect()
}
