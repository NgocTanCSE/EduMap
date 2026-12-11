// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

use crate::common::error::AppError;
use crate::common::response::ApiResponse;
use crate::db::pool::DbPool;
use crate::modules::proxy::{proxy_get_aiservice, proxy_to_ai_service};
use axum::extract::{Path, Query, State};
use axum::Json;
use serde::Deserialize;
use serde_json::Value;

#[derive(Debug, Clone, Deserialize)]
pub struct ImpactQuery {
    pub min_lat: Option<f64>,
    pub max_lat: Option<f64>,
    pub min_lng: Option<f64>,
    pub max_lng: Option<f64>,
    pub lat: Option<f64>,
    pub lng: Option<f64>,
    pub radius_km: Option<f64>,
    pub deployment_date: Option<String>,
    pub region: Option<String>,
    pub facility_types: Option<String>,
}

fn query_string(params: &ImpactQuery) -> String {
    let mut parts: Vec<String> = Vec::new();
    if let Some(v) = params.min_lat {
        parts.push(format!("minLat={}", v));
    }
    if let Some(v) = params.max_lat {
        parts.push(format!("maxLat={}", v));
    }
    if let Some(v) = params.min_lng {
        parts.push(format!("minLng={}", v));
    }
    if let Some(v) = params.max_lng {
        parts.push(format!("maxLng={}", v));
    }
    if let Some(v) = params.lat {
        parts.push(format!("lat={}", v));
    }
    if let Some(v) = params.lng {
        parts.push(format!("lng={}", v));
    }
    if let Some(v) = params.radius_km {
        parts.push(format!("radiusKm={}", v));
    }
    if let Some(v) = &params.deployment_date {
        parts.push(format!("deploymentDate={}", v));
    }
    if let Some(v) = &params.region {
        parts.push(format!("region={}", v));
    }
    if let Some(v) = &params.facility_types {
        parts.push(format!("facilityTypes={}", v));
    }
    if parts.is_empty() {
        String::new()
    } else {
        format!("?{}", parts.join("&"))
    }
}

fn proxy_body(params: &ImpactQuery) -> Value {
    let facility_types: Option<Vec<String>> = params.facility_types
        .as_ref()
        .filter(|t| !t.trim().is_empty())
        .map(|t| t.split(',').map(|t| t.trim().to_string()).collect::<Vec<_>>());

    serde_json::json!({
        "min_lat": params.min_lat,
        "max_lat": params.max_lat,
        "min_lng": params.min_lng,
        "max_lng": params.max_lng,
        "lat": params.lat,
        "lng": params.lng,
        "radius_km": params.radius_km.unwrap_or(15.0),
        "deployment_date": params.deployment_date,
        "region": params.region,
        "facility_types": facility_types,
    })
}

pub async fn get_metrics(
    State(_pool): State<DbPool>,
    Query(q): Query<ImpactQuery>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let path = format!("/api/ai/impact/metrics{}", query_string(&q));
    let metrics = proxy_get_aiservice(path.as_str()).await?;
    Ok(Json(ApiResponse::ok(serde_json::json!({
        "metrics": metrics,
    }))))
}

pub async fn measure(
    State(_pool): State<DbPool>,
    Query(q): Query<ImpactQuery>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let body = proxy_body(&q);
    let result = proxy_to_ai_service("/api/ai/impact/measure", body).await?;
    Ok(Json(ApiResponse::ok(serde_json::json!({
        "report": result,
    }))))
}

pub async fn get_auto_cached_measure(
    State(_pool): State<DbPool>,
    Path(region_id): Path<String>,
) -> Result<Json<ApiResponse<Value>>, AppError> {
    let path = format!("/api/ai/auto/impact-measurement/{}", region_id);
    let result = proxy_get_aiservice(path.as_str()).await?;
    let degraded = result.get("status").and_then(|v| v.as_str()).map(|v| v == "warming").unwrap_or(false);
    Ok(Json(ApiResponse::ok(serde_json::json!({
        "region_id": region_id,
        "data": result,
        "degraded": degraded,
    }))))
}
