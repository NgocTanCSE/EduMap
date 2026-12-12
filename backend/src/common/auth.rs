// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

use axum::body::Body;
use axum::extract::Extension;
use axum::http::StatusCode;
use axum::response::IntoResponse;
use axum::response::Response;
use once_cell::sync::Lazy;
use serde::{Deserialize, Serialize};
use sha2::{Sha256, Digest};
use std::convert::Infallible;
use std::pin::Pin;
use std::task::{Context, Poll};
use tower::Layer;
use tower::Service;

type ServiceRequest = axum::http::Request<Body>;

type BoxFuture<S, E> =
    Pin<Box<dyn std::future::Future<Output = Result<S, E>> + Send + 'static>>;

#[derive(Debug, Clone, Deserialize, Serialize)]
pub struct Claims {
    pub sub: String,
    pub email: String,
    pub role: String,
    pub iat: i64,
    pub exp: i64,
}

#[derive(Debug, Clone)]
pub struct AuthUser {
    pub id: String,
    pub email: String,
    pub role: String,
}

pub const PUBLIC_PATHS: &[&str] = &[
    "/api/ai/agent/chat",
    "/api/ai/agent/chat-stream",
    "/api/ai/chat",
    "/api/ai/chat-stream",
    "/api/ai/history",
    "/api/ai/speech/to-text",
    "/api/ai/{*rest}",
    "/api/analytics/education",
    "/api/analytics/stats",
    "/api/analytics/track",
    "/api/audit-logs",
    "/api/auth/2fa/generate",
    "/api/auth/2fa/verify",
    "/api/auth/change-password",
    "/api/auth/dev-login",
    "/api/auth/forgot-password",
    "/api/auth/google",
    "/api/auth/login",
    "/api/auth/logout",
    "/api/auth/me",
    "/api/auth/preferences",
    "/api/auth/profile",
    "/api/auth/refresh",
    "/api/auth/register",
    "/api/auth/reset-password",
    "/api/blockchain/issue",
    "/api/blockchain/verify/:code",
    "/api/bookmarks",
    "/api/business",
    "/api/business/:bpId/products",
    "/api/business/:bpId/products/:id",
    "/api/business/:bpId/services",
    "/api/business/:bpId/services/:id",
    "/api/business/:id/profile",
    "/api/business/:id/verify",
    "/api/business/cart",
    "/api/business/cart/:id",
    "/api/business/cart/add",
    "/api/business/checkout",
    "/api/business/orders/me",
    "/api/business/orders/vendor",
    "/api/business/products/:id",
    "/api/business/products/:id/reviews",
    "/api/business/profile",
    "/api/business/services/:id",
    "/api/business/services/:id/reviews",
    "/api/career/ai-advice",
    "/api/career/applications",
    "/api/career/applications/:id",
    "/api/career/applications/:id/status",
    "/api/career/applications/:id/withdraw",
    "/api/career/jobs",
    "/api/career/jobs/:id",
    "/api/career/paths",
    "/api/career/paths/:id",
    "/api/career/roadmap/:id",
    "/api/career/suggest",
    "/api/career/upload-resume",
    "/api/career/user-careers",
    "/api/career/user-careers/:id",
    "/api/career/user-skills",
    "/api/career/user-skills/:id",
    "/api/certificates/download/:code.pdf",
    "/api/certificates/issue",
    "/api/certificates/portfolio",
    "/api/certificates/verify/:code",
    "/api/community/groups",
    "/api/community/groups/:id/join",
    "/api/community/posts",
    "/api/community/posts/:id",
    "/api/community/posts/:id/comments",
    "/api/community/posts/:id/like",
    "/api/config",
    "/api/crawler/history",
    "/api/crawler/stats",
    "/api/crawler/status",
    "/api/crawler/trigger",
    "/api/crawler/types",
    "/api/dashboard/history",
    "/api/dashboard/insight",
    "/api/dashboard/overview",
    "/api/dashboard/stats",
    "/api/donations",
    "/api/donations/campaigns",
    "/api/donations/campaigns/:id",
    "/api/donations/campaigns/:id/donors",
    "/api/donations/payment-url",
    "/api/donations/vnpay-return",
    "/api/events",
    "/api/events/:id",
    "/api/events/:id/register",
    "/api/gamification/grant-achievement",
    "/api/gamification/grant-points",
    "/api/gamification/leaderboard",
    "/api/gamification/my-badges",
    "/api/gamification/my-progress",
    "/api/gamification/progress/:userId",
    "/api/gamification/submit-activity",
    "/api/geo/satellite-tiles",
    "/api/geo/vision-detect",
    "/api/green/activities",
    "/api/green/challenges",
    "/api/green/impacts",
    "/api/hackathons",
    "/api/hackathons/:id",
    "/api/hackathons/register",
    "/api/hackathons/teams/:teamId/judge",
    "/api/hackathons/teams/:teamId/submit",
    "/api/health",
    "/api/health/db",
    "/api/hs-connection/campus-tour",
    "/api/hs-connection/connect/:userId",
    "/api/hs-connection/counseling",
    "/api/hs-connection/my-network",
    "/api/hs-connection/network/respond",
    "/api/hs-connection/questions",
    "/api/hs-connection/questions/:id/answers",
    "/api/impact-match/needs",
    "/api/impact-match/needs/:id",
    "/api/impact-match/needs/:id/status",
    "/api/impact-match/rank",
    "/api/impact-match/rankings/cached",
    "/api/impact-match/sponsors",
    "/api/impact-match/sponsors/:id",
    "/api/impact-measurement/auto-cached/:regionId",
    "/api/impact-measurement/measure",
    "/api/impact-measurement/metrics",
    "/api/internships",
    "/api/internships/:id",
    "/api/internships/:id/apply",
    "/api/internships/nearby",
    "/api/intl/alumni",
    "/api/intl/alumni/nearby",
    "/api/intl/programs",
    "/api/learning-spots",
    "/api/learning-spots/:id/availability",
    "/api/learning-spots/explain",
    "/api/learning-spots/nearby",
    "/api/learning-spots/recommend",
    "/api/library/resources",
    "/api/library/resources/:id",
    "/api/library/resources/:id/summary",
    "/api/library/search",
    "/api/map/pois",
    "/api/map/locations",
    "/api/map/categories",
    "/api/map/poi/:id",
    "/api/map/featured-pins",
    "/api/map/stats",
    "/api/map/gap-forecast",
    "/api/map/resource-optimization",
    "/api/map/nl-search",
    "/api/map/safe-route",
    "/api/map/climate-risk",
    "/api/map/ai-analysis",
    "/api/map/climate/alternatives",
    "/api/map/data-gaps",
    "/api/map/survey/priorities",
    "/api/map/survey/next",
    "/api/map/routing/route",
    "/api/map/routing/nearest",
    "/api/map/routing/table",
    "/api/map/routing/flood-zones",
    "/api/map/routing/traffic-segments",
    "/api/mentoring/availability",
    "/api/mentoring/book",
    "/api/mentoring/bookings/:id/status",
    "/api/mentoring/me/availability",
    "/api/mentoring/me/bookings",
    "/api/mentoring/mentor/:mentorId/bookings",
    "/api/mentoring/mentors",
    "/api/mentoring/mentors/:id",
    "/api/mentoring/mentors/:mentorId/slots",
    "/api/mentoring/mentors/recommend/:userId",
    "/api/mentoring/register/:userId",
    "/api/mentoring/student/:studentId/bookings",
    "/api/notifications",
    "/api/notifications/:id/read",
    "/api/notifications/:userId",
    "/api/notifications/send",
    "/api/offline/status",
    "/api/offline/tutor",
    "/api/opportunities",
    "/api/opportunities/:id",
    "/api/opportunities/:id/team-finding",
    "/api/opportunities/match",
    "/api/payment/booking/:bookingId",
    "/api/payment/process/:transactionId",
    "/api/ping",
    "/api/pins",
    "/api/pins/:id",
    "/api/resource-exchange/auto-health",
    "/api/resource-exchange/cached-matches",
    "/api/resource-exchange/match",
    "/api/resource-exchange/matches",
    "/api/resource-exchange/matches/:id/status",
    "/api/resource-exchange/requests",
    "/api/resource-exchange/requests/:id",
    "/api/resource-exchange/resources",
    "/api/resource-exchange/resources/:id",
    "/api/roles",
    "/api/roles/:id",
    "/api/scholarships",
    "/api/scholarships/:id",
    "/api/scholarships/:id/apply",
    "/api/scholarships/:id/check-eligibility",
    "/api/scholarships/me/applications",
    "/api/share/items",
    "/api/share/items/:id/request",
    "/api/share/items/:id/return",
    "/api/share/me/requests",
    "/api/stem",
    "/api/stem/labs",
    "/api/stem/labs/:id/book",
    "/api/stem/labs/nearby",
    "/api/stem/bookings/me",
    "/api/stem/bookings/:id/status",
    "/api/storage/:id",
    "/api/storage/media/:objectName",
    "/api/storage/my-files",
    "/api/storage/upload",
    "/api/summer/campaigns",
    "/api/summer/campaigns/:id/activities",
    "/api/summer/campaigns/:id/daily-report",
    "/api/summer/campaigns/:id/register",
    "/api/summer/registrations/:id/status",
    "/api/surveys",
    "/api/surveys/:id",
    "/api/surveys/:id/analytics",
    "/api/surveys/:id/export",
    "/api/surveys/:id/submit",
    "/api/volunteers",
    "/api/volunteers/activities",
    "/api/wifi/locations",
    "/api/wifi/locations/:id/speed-test",
    "/api/wifi/locations/nearby",
];

pub fn is_public_path(path: &str) -> bool {
    PUBLIC_PATHS.iter().any(|pattern| path_matches(pattern, path))
}

fn path_matches(pattern: &str, path: &str) -> bool {
    let p_parts: Vec<&str> = pattern.split('/').collect();
    let q_parts: Vec<&str> = path.split('/').collect();

    for (index, p) in p_parts.iter().enumerate() {
        let q = match q_parts.get(index) {
            Some(q) => *q,
            None => return false,
        };

        let p = p.strip_prefix('{').unwrap_or(p).trim_end_matches('}');
        if p.starts_with('*') {
            return q_parts.len() >= index + 1;
        }
        if p == q || p.starts_with(':') {
            continue;
        }
        return false;
    }

    p_parts.len() == q_parts.len()
}

#[derive(Clone)]
pub struct AuthLayer;

impl<S> Layer<S> for AuthLayer {
    type Service = AuthService<S>;

    fn layer(&self, service: S) -> Self::Service {
        AuthService(service)
    }
}

#[derive(Clone)]
pub struct AuthService<S>(S);

impl<S> Service<ServiceRequest> for AuthService<S>
where
    S: Service<ServiceRequest, Response = Response<Body>, Error = Infallible>
        + Clone + Send + Sync + 'static,
    S::Future: Send + 'static,
{
    type Response = S::Response;
    type Error = S::Error;
    type Future = BoxFuture<S::Response, S::Error>;

    fn poll_ready(&mut self, cx: &mut Context<'_>) -> Poll<Result<(), Self::Error>> {
        self.0.poll_ready(cx)
    }

    fn call(&mut self, mut req: ServiceRequest) -> Self::Future {
        let path = req.uri().path().to_string();
        let is_pub = is_public_path(&path);

        let maybe_user = if !is_pub {
            decode_user(&req)
        } else if req.headers().contains_key("authorization") {
            Ok(decode_user(&req).ok().flatten())
        } else {
            Ok(None)
        };

        let mut svc = self.0.clone();

        Box::pin(async move {
            let user = match maybe_user {
                Ok(u) => u,
                Err(e) => {
                    let body = serde_json::json!({
                        "success": false,
                        "data": serde_json::Value::Null,
                        "message": e,
                        "timestamp": chrono::Utc::now().to_rfc3339(),
                    });
                    return Ok((StatusCode::UNAUTHORIZED, axum::Json(body)).into_response());
                }
            };
            if let Some(u) = user {
                req.extensions_mut().insert(u);
            }
            svc.call(req).await.map_err(|e| e.into())
        })
    }
}

fn decode_user(req: &ServiceRequest) -> Result<Option<AuthUser>, String> {
    let header = match req.headers().get("authorization") {
        Some(h) => h,
        None => return Err("Bạn cần đăng nhập để sử dụng api này.".to_string()),
    };
    let token_str = header
        .to_str()
        .map_err(|_| "Token không hợp lệ.".to_string())?;
    let token = token_str
        .strip_prefix("Bearer ")
        .ok_or_else(|| "Token không hợp lệ.".to_string())?
        .trim();

    let decoded = jsonwebtoken::decode::<Claims>(
        token,
        &jsonwebtoken::DecodingKey::from_secret(crate::config::JWT_SECRET.as_bytes()),
        &jsonwebtoken::Validation::default(),
    )
    .map_err(|_| "Token không hợp lệ hoặc đã hết hạn.".to_string())?;

    let now = chrono::Utc::now().timestamp();
    if decoded.claims.exp < now {
        return Err("Token đã hết hạn.".to_string());
    }

    Ok(Some(AuthUser {
        id: decoded.claims.sub,
        email: decoded.claims.email,
        role: decoded.claims.role,
    }))
}

pub fn authenticated_user(user: Option<Extension<AuthUser>>) -> Result<AuthUser, crate::common::error::AppError> {
    Ok(user.map(|u| u.0).ok_or_else(|| {
        crate::common::error::AppError::Unauthorized("Bạn cần đăng nhập để sử dụng api này.".to_string())
    })?)
}

pub fn optional_user(user: Option<Extension<AuthUser>>) -> Result<Option<AuthUser>, crate::common::error::AppError> {
    Ok(user.map(|u| u.0))
}

pub fn ensure_admin(user: &AuthUser) -> Result<(), crate::common::error::AppError> {
    if !matches!(user.role.as_str(), "admin" | "moderator") {
        return Err(crate::common::error::AppError::Forbidden(
            "Bạn không có quyền thực hiện hành động này.".to_string(),
        ));
    }
    Ok(())
}

pub fn ensure_content_author(user: &AuthUser) -> Result<(), crate::common::error::AppError> {
    // Canonical role set is 6 values (admin, moderator, school, teacher, student,
    // sponsor). `school` must be allowed to publish scholarships/events — before
    // this fix the seeded role `school` was 403 on create/update because only the
    // pre-consolidation names (school_rep/university_rep/…) were listed.
    if !matches!(
        user.role.as_str(),
        "admin" | "moderator" | "school" | "teacher" | "sponsor"
    ) {
        return Err(crate::common::error::AppError::Forbidden(
            "Bạn không có quyền thực hiện hành động này.".to_string(),
        ));
    }
    Ok(())
}

pub async fn require_admin_db(
    pool: &sqlx::PgPool,
    user: &AuthUser,
) -> Result<(), crate::common::error::AppError> {
    let row = crate::db::query(
        "SELECT role::text AS role, status::text AS status FROM users WHERE id::text = $1 AND deleted_at IS NULL",
    )
    .bind(&user.id)
    .fetch_optional(pool)
    .await
    .map_err(crate::common::error::AppError::from)?
    .ok_or_else(|| {
        crate::common::error::AppError::Unauthorized("Bạn cần đăng nhập để sử dụng api này.".to_string())
    })?;
    let role = crate::db::text(&row, "role");
    let status = crate::db::text(&row, "status");
    if !matches!(role.as_str(), "admin" | "moderator") || status != "active" {
        return Err(crate::common::error::AppError::Forbidden(
            "Bạn không có quyền thực hiện hành động này.".to_string(),
        ));
    }
    Ok(())
}

pub static JWT_ENCODING_KEY: Lazy<jsonwebtoken::EncodingKey> =
    Lazy::new(|| jsonwebtoken::EncodingKey::from_secret(crate::config::JWT_SECRET.as_bytes()));

pub static JWT_REFRESH_ENCODING_KEY: Lazy<jsonwebtoken::EncodingKey> =
    Lazy::new(|| jsonwebtoken::EncodingKey::from_secret(crate::config::JWT_SECRET.as_bytes()));

pub static JWT_DECODING_KEY: Lazy<jsonwebtoken::DecodingKey> =
    Lazy::new(|| jsonwebtoken::DecodingKey::from_secret(crate::config::JWT_SECRET.as_bytes()));

pub fn generate_totp_secret() -> String {

    let mut out = String::with_capacity(32);
    let mut state: u64 = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .expect("time went backwards")
        .as_nanos() as u64;
    for _ in 0..32 {
        state ^= state.wrapping_shl(13).wrapping_mul(7).wrapping_add(13);
        let c = (state & 0x1f) as u8;
        let c = if c < 26 { b'A' + c } else { b'2' + c - 26 };
        state ^= state >> 7;
        out.push(c as char);
    }
    out
}

pub fn hash_refresh_token(token: &str) -> String {
    format!("{:x}", Sha256::digest(token.as_bytes()))
}

#[cfg(test)]
mod role_guard_tests {
    use super::*;

    fn user(role: &str) -> AuthUser {
        AuthUser { id: "u".to_string(), email: "e@x".to_string(), role: role.to_string() }
    }

    #[test]
    fn content_author_allows_canonical_publishers() {
        for role in ["admin", "moderator", "school", "teacher", "sponsor"] {
            assert!(ensure_content_author(&user(role)).is_ok(), "{} must publish", role);
        }
    }

    #[test]
    fn content_author_rejects_students() {
        assert!(ensure_content_author(&user("student")).is_err());
    }

    #[test]
    fn content_author_rejects_retired_role_names() {
        // These names no longer exist in the enum; a caller must not pass them,
        // and the guard must not accidentally accept them.
        for role in ["school_rep", "university_rep", "business_partner", "mentor", "volunteer", "guest", "super_admin"] {
            assert!(ensure_content_author(&user(role)).is_err(), "{} must not publish", role);
        }
    }

    #[test]
    fn admin_guard_allows_only_admin_and_moderator() {
        assert!(ensure_admin(&user("admin")).is_ok());
        assert!(ensure_admin(&user("moderator")).is_ok());
        for role in ["school", "teacher", "student", "sponsor", "super_admin"] {
            assert!(ensure_admin(&user(role)).is_err(), "{} must not be admin", role);
        }
    }
}
