// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

use crate::common::auth::{AuthUser, Claims};
use crate::common::error::AppError;
use crate::common::google_jwks::verify_google_credential;
use crate::common::response::ApiResponse;
use crate::db::pool::DbPool;
use argon2::password_hash::{PasswordHash, PasswordHasher, PasswordVerifier, Salt};
use argon2::Algorithm;
use argon2::Argon2;
use argon2::Version;
use axum::extract::{Extension, Json, State};
use axum::http::HeaderMap;
use axum::response::IntoResponse;
use chrono::{DateTime, Utc};
use serde::{Deserialize, Serialize};
use sqlx::PgPool;
use sqlx::Row;
use std::time::SystemTime;

fn random_salt() -> Salt<'static> {
    use base64::engine::general_purpose::STANDARD_NO_PAD;
    use base64::Engine;
    use sha2::{Digest, Sha256};
    use uuid::Uuid;

    let now = std::time::SystemTime::now()
        .duration_since(SystemTime::UNIX_EPOCH)
        .expect("time went backwards");
    let mut input: [u8; 24] = [0u8; 24];
    input[..16].copy_from_slice(Uuid::new_v4().as_bytes());

    input[16..24]
        .copy_from_slice(&(now.as_nanos() as u64).to_le_bytes());

    let mut ctx = Sha256::new();
    ctx.update(&input);
    let digest = ctx.finalize_reset();
    let salt_str = STANDARD_NO_PAD.encode(digest.as_slice());

    Salt::from_b64(Box::leak(salt_str.into_boxed_str()))
        .expect("salt is base64-safe and within limits")
}

pub fn hash_password(password: &str) -> Result<String, AppError> {
    let argon2 = Argon2::new(Algorithm::Argon2id, Version::V0x13, argon2::Params::default());
    argon2
        .hash_password(password.as_bytes(), random_salt())
        .map(|hashed| hashed.to_string())
        .map_err(AppError::from)
}

pub fn verify_password(password: &str, hash: &str) -> Result<bool, AppError> {
    if is_legacy_bcrypt(hash) {
        return Ok(bcrypt::verify(password, hash).unwrap_or(false));
    }
    let argon2 = Argon2::new(Algorithm::Argon2id, Version::V0x13, argon2::Params::default());
    let parsed = PasswordHash::new(hash).map_err(|e| AppError::from(e.to_string()))?;
    match argon2.verify_password(password.as_bytes(), &parsed) {
        Ok(()) => Ok(true),
        Err(e) => match e {
            argon2::password_hash::Error::Password => Ok(false),
            other => Err(AppError::from(other.to_string())),
        },
    }
}

fn is_legacy_bcrypt(hash: &str) -> bool {
    hash.starts_with("$2a$") || hash.starts_with("$2b$") || hash.starts_with("$2y$")
}

/// Verify a password and, when the stored hash is a legacy bcrypt one that
/// matched, return the new argon2id hash so the caller can persist it.
pub fn verify_and_maybe_upgrade(password: &str, hash: &str) -> Result<(bool, Option<String>), AppError> {
    if is_legacy_bcrypt(hash) {
        let ok = bcrypt::verify(password, hash).unwrap_or(false);
        if ok {
            let upgraded = hash_password(password)?;
            return Ok((true, Some(upgraded)));
        }
        return Ok((false, None));
    }
    Ok((verify_password(password, hash)?, None))
}

mod totp {

    pub fn code(secret: &str) -> Result<String, String> {
        let key = decode32(secret)?;
        let now = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .expect("time went backwards")
            .as_secs()
            / 30;
        let data = now.to_be_bytes();
        let h = hmac_sha1(&key, &data);
        let offset = h[h.len() - 1] as usize & 0x0f;
        let code = (u32::from_be_bytes(h[offset..offset + 4].try_into().unwrap())
            & 0x7fffffff)
            % 1_000_000;
        Ok(format!("{:06}", code))
    }

    pub fn decode32(s: &str) -> Result<Vec<u8>, String> {
        let mut bytes = Vec::new();
        let mut bits = 0u32;
        let mut count = 0;
        for c in s.to_uppercase().chars() {
            let v = match c {
                'A'..='Z' => c as u8 - b'A',
                '2'..='7' => c as u8 - b'2' + 26,
                '0' | '1' => c as u8 - b'0',
                _ => return Err(format!("bad base32 char: {}", c)),
            };
            bits = bits << 5 | v as u32;
            count += 5;
            if count >= 8 {
                count -= 8;
                bytes.push((bits >> count) as u8);
                bits &= (1 << count) - 1;
            }
        }
        Ok(bytes)
    }

    pub fn url(label: &str, issuer: &str, secret: &str) -> String {
        format!(
            "otpauth://totp/{}:{}?secret={}&issuer={}&algorithm=SHA1&digits=6&period=30",
            issuer, label, secret, issuer
        )
    }

    fn hmac_sha1(key: &[u8], data: &[u8]) -> Vec<u8> {
        use hmac::{Hmac, Mac};
        use sha1::{Sha1};
        let mut mac = Hmac::<Sha1>::new_from_slice(key).unwrap();
        mac.update(data);
        mac.finalize().into_bytes().to_vec()
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct TokenPayload {
    pub access_token: String,
    pub refresh_token: String,
}

#[derive(Debug, Deserialize)]
pub struct RegisterForm {
    pub email: String,
    pub password: String,
    pub full_name: String,
    pub role: String,
}

#[derive(Debug, Deserialize)]
pub struct LoginForm {
    pub email: String,
    pub password: String,
}

#[derive(Debug, Default, Deserialize)]
pub struct DevLoginForm {
    #[serde(default)]
    pub password: String,
}

#[derive(Debug, Deserialize)]
pub struct DeleteAccountForm {
    pub password: String,
}

#[derive(Debug, Deserialize)]
pub struct RefreshForm {
    pub refresh_token: String,
    pub user_id: String,
}

#[derive(Debug, Deserialize)]
pub struct VerifyTwoFactorForm {
    pub email: String,
    pub password: String,
    pub token: String,
}

#[derive(Debug, Deserialize)]
pub struct ChangePasswordForm {
    pub current_password: String,
    pub new_password: String,
}

#[derive(Debug, Deserialize)]
pub struct ProfileForm {
    #[serde(default)]
    pub full_name: Option<String>,
    #[serde(default)]
    pub avatar_url: Option<String>,
    #[serde(default)]
    pub phone: Option<String>,
    #[serde(default)]
    pub bio: Option<String>,
    #[serde(default)]
    pub mbti_type: Option<String>,
    #[serde(default)]
    pub date_of_birth: Option<String>,
    #[serde(default)]
    pub major: Option<String>,
}

#[derive(Debug, Deserialize)]
pub struct GoogleForm {
    pub email: Option<String>,
    pub full_name: Option<String>,
    pub avatar_url: Option<String>,
    pub role: Option<String>,
    pub credential: Option<String>,
}

#[derive(Debug, Deserialize)]
pub struct ForgotPasswordForm {
    pub email: String,
}

#[derive(Debug, Deserialize)]
pub struct ResetPasswordForm {
    pub token: String,
    pub new_password: String,
}

#[derive(Debug, Deserialize)]
pub struct PreferencesForm {
    pub language: Option<String>,
    pub theme: Option<String>,
    pub notifications_enabled: Option<bool>,
    pub privacy_level: Option<String>,
    pub notification_settings: Option<String>,
}

#[derive(Debug, Clone, sqlx::FromRow)]
pub struct UserRow {
    pub id: String,
    pub email: String,
    pub password_hash: String,
    pub full_name: String,
    pub role: String,
    pub status: String,
    pub two_factor_secret: Option<String>,
    pub is_two_factor_enabled: bool,
}

const DB_GET_USER_BY_EMAIL: &str = r#"
        SELECT id::text AS id, email, password_hash, full_name,
               role::text AS role, status::text AS status,
               two_factor_secret, is_two_factor_enabled
        FROM users
        WHERE email = $1 AND deleted_at IS NULL
    "#;

const DB_GET_USER_BY_ID: &str = r#"
        SELECT id::text AS id, email, password_hash, full_name,
               role::text AS role, status::text AS status,
               two_factor_secret, is_two_factor_enabled
        FROM users
        WHERE id::text = $1 AND deleted_at IS NULL
    "#;

const DB_INSERT_USER: &str = r#"
        INSERT INTO users (email, password_hash, full_name, role, status,
                           email_verified, created_at, updated_at)
        VALUES ($1, $2, $3, $4::user_role_enum, 'active', false, NOW(), NOW())
        RETURNING id::text AS id, email, full_name, role::text AS role,
                  status::text AS status, two_factor_secret
    "#;

const DB_UPDATE_PASSWORD: &str = r#"
        UPDATE users SET password_hash = $1, updated_at = NOW()
        WHERE id::text = $2 AND deleted_at IS NULL
    "#;

const DB_UPDATE_REFRESH: &str = r#"
        UPDATE users SET refresh_token_hash = $1, updated_at = NOW()
        WHERE id::text = $2 AND deleted_at IS NULL
    "#;

const DB_SAVE_2FA_SECRET: &str = r#"
        UPDATE users SET two_factor_secret = $1, updated_at = NOW()
        WHERE id::text = $2 AND deleted_at IS NULL
    "#;

const DB_ENABLE_2FA: &str = r#"
        UPDATE users SET is_two_factor_enabled = true, updated_at = NOW()
        WHERE id::text = $1 AND deleted_at IS NULL
    "#;

const DB_UPDATE_PROFILE: &str = r#"
        UPDATE users SET full_name = COALESCE($1, full_name),
               avatar_url = COALESCE($2, avatar_url),
               phone = COALESCE($3, phone),
               bio = COALESCE($4, bio),
               mbti_type = COALESCE($5, mbti_type),
               date_of_birth = COALESCE($6::date, date_of_birth),
               major = COALESCE($7, major), updated_at = NOW()
        WHERE id::text = $8 AND deleted_at IS NULL
    "#;

const DB_ANONYMIZE_ACCOUNT: &str = r#"
        UPDATE users SET
            email = $1,
            password_hash = $2,
            full_name = 'Tài khoản đã xoá',
            avatar_url = NULL,
            phone = NULL,
            bio = NULL,
            date_of_birth = NULL,
            major = NULL,
            refresh_token_hash = NULL,
            status = 'inactive',
            deleted_at = NOW(),
            updated_at = NOW()
        WHERE id::text = $3 AND deleted_at IS NULL
        RETURNING id::text AS id
    "#;

const DB_SELECT_PREFERENCES: &str = r#"
        SELECT user_id::text AS user_id, language, theme, notifications_enabled,
               privacy_level::text AS privacy_level,
               notification_settings::text AS notification_settings
        FROM user_preferences WHERE user_id::text = $1
    "#;

const DB_UPDATE_PREFERENCES: &str = r#"
        WITH updated AS (
            UPDATE user_preferences SET
                language = $2, theme = $3, notifications_enabled = $4,
                privacy_level = $5, notification_settings = $6, updated_at = NOW()
            WHERE user_id::text = $1
            RETURNING user_id
        )
        INSERT INTO user_preferences (id, user_id, language, theme,
                                      notifications_enabled, privacy_level,
                                      notification_settings, created_at, updated_at)
        SELECT uuid_generate_v4(), $1::uuid, $2, $3, $4, $5, $6, NOW(), NOW()
        WHERE NOT EXISTS (SELECT 1 FROM updated)
    "#;

const DB_INSERT_RESET_TOKEN: &str = r#"
        INSERT INTO password_reset_tokens (token, user_id, expires_at, is_used,
                                           created_at, updated_at)
        VALUES ($1,$2::uuid,$3,false,NOW(),NOW())
        RETURNING token, user_id, expires_at, is_used
    "#;

const DB_SELECT_RESET_TOKEN: &str = r#"
        SELECT id, token, user_id, expires_at, is_used, created_at
        FROM password_reset_tokens
        WHERE token = $1 AND is_used = false
    "#;

const DB_UPDATE_RESET_TOKEN: &str = r#"
        UPDATE password_reset_tokens SET is_used = true, updated_at = NOW()
        WHERE token = $1 AND is_used = false
    "#;

async fn find_user_by_email(pool: &PgPool, email: &str) -> Result<Option<UserRow>, AppError> {
    let row = crate::db::query(DB_GET_USER_BY_EMAIL)
        .bind(&email)
        .fetch_optional(pool)
        .await
        .map_err(AppError::from)?;
    match row {
        Some(r) => {
            let user: UserRow = sqlx::FromRow::from_row(&r).map_err(AppError::from)?;
            Ok(Some(user))
        }
        None => Ok(None),
    }
}

async fn find_user_by_id(pool: &PgPool, user_id: &str) -> Result<Option<UserRow>, AppError> {
    let row = crate::db::query(DB_GET_USER_BY_ID)
        .bind(&user_id)
        .fetch_optional(pool)
        .await
        .map_err(AppError::from)?;
    match row {
        Some(r) => {
            let user: UserRow = sqlx::FromRow::from_row(&r).map_err(AppError::from)?;
            Ok(Some(user))
        }
        None => Ok(None),
    }
}

/// Parse a duration budget like `900`, `900s`, `12h`, `7d`. Falls back to one
/// day so a malformed value can never mint a never-expiring token.
fn access_token_ttl_seconds() -> i64 {
    let raw = std::env::var("JWT_EXPIRES_IN").unwrap_or_default();
    let raw = raw.trim().to_lowercase();
    if raw.is_empty() {
        return 86_400;
    }
    let (digits, multiplier) = match raw.chars().last() {
        Some('s') => (&raw[..raw.len() - 1], 1),
        Some('m') => (&raw[..raw.len() - 1], 60),
        Some('h') => (&raw[..raw.len() - 1], 3_600),
        Some('d') => (&raw[..raw.len() - 1], 86_400),
        _ => (raw.as_str(), 1),
    };
    match digits.trim().parse::<i64>() {
        Ok(value) if value > 0 && value.saturating_mul(multiplier) <= 2_592_000 => {
            value.saturating_mul(multiplier)
        }
        _ => 86_400,
    }
}

async fn generate_tokens_for_user(pool: &PgPool, user: &UserRow) -> Result<TokenPayload, AppError> {
    let claims = Claims {
        sub: user.id.clone(),
        email: user.email.clone(),
        role: user.role.clone(),
        iat: current_time() as i64,
        exp: current_time() as i64 + access_token_ttl_seconds(),
    };
    let access_token = jsonwebtoken::encode(
        &jsonwebtoken::Header {
            typ: Some("JWT".to_string()),
            alg: jsonwebtoken::Algorithm::HS256,
            cty: None,
            jku: None,
            jwk: None,
            kid: None,
            x5u: None,
            x5c: None,
            x5t: None,
            x5t_s256: None,
        },
        &claims,
        &*crate::common::auth::JWT_ENCODING_KEY,
    )
    .expect("jwt encode failed");

    let expires_refresh = current_time() as i64 + 2592000;
    let refresh_claims = Claims {
        sub: user.id.clone(),
        email: user.email.clone(),
        role: user.role.clone(),
        iat: current_time() as i64,
        exp: expires_refresh,
    };
    let refresh_token = jsonwebtoken::encode(
        &jsonwebtoken::Header {
            typ: Some("JWT".to_string()),
            alg: jsonwebtoken::Algorithm::HS256,
            cty: None,
            jku: None,
            jwk: None,
            kid: None,
            x5u: None,
            x5c: None,
            x5t: None,
            x5t_s256: None,
        },
        &refresh_claims,
        &*crate::common::auth::JWT_REFRESH_ENCODING_KEY,
    )
    .expect("jwt encode failed");

    let refresh_token_hash = crate::common::auth::hash_refresh_token(&refresh_token);
    crate::db::query(DB_UPDATE_REFRESH)
        .bind(&refresh_token_hash)
        .bind(&user.id)
        .execute(pool)
        .await
        .map_err(AppError::from)?;

    Ok(TokenPayload {
        access_token,
        refresh_token,
    })
}

pub fn current_time() -> u64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .expect("time went backwards")
        .as_secs()
}

/// Constant-time byte comparison so a wrong dev-login passphrase cannot be
/// brute-forced by measuring how early the comparison returns.
fn constant_time_eq(a: &[u8], b: &[u8]) -> bool {
    if a.len() != b.len() {
        return false;
    }
    let mut diff = 0u8;
    for (x, y) in a.iter().zip(b.iter()) {
        diff |= x ^ y;
    }
    diff == 0
}

fn client_ip(headers: &HeaderMap) -> String {
    headers
        .get("x-forwarded-for")
        .and_then(|v| v.to_str().ok())
        .and_then(|v| v.split(',').next())
        .map(|v| v.trim().to_string())
        .filter(|v| !v.is_empty())
        .or_else(|| {
            headers
                .get("x-real-ip")
                .and_then(|v| v.to_str().ok())
                .map(|v| v.trim().to_string())
                .filter(|v| !v.is_empty())
        })
        .unwrap_or_else(|| "unknown".to_string())
}

pub async fn register(
    State(pool): State<DbPool>,
    headers: HeaderMap,
    Json(form): Json<RegisterForm>,
) -> Result<axum::response::Response, AppError> {
    if let Some(retry) = crate::common::rate_limit::check(
        &format!("register:{}", client_ip(&headers)),
        5,
        60,
    ) {
        return Err(AppError::TooManyRequests(retry));
    }
    if form.email.is_empty() || form.password.is_empty() || form.full_name.is_empty() {
        return Err(AppError::BadRequest("Email, mật khẩu và tên là bắt buộc".to_string()));
    }
    let _role = form.role;
    let existing = find_user_by_email(pool.db(), &form.email).await?;
    if existing.is_some() {
        return Err(AppError::Conflict("Email này đã được sử dụng".to_string()));
    }
    let password_hash = hash_password(&form.password)?;
    crate::db::query(DB_INSERT_USER)
        .bind(&form.email)
        .bind(&password_hash)
        .bind(&form.full_name)
        .bind(&"student".to_string())
        .execute(pool.db())
        .await
        .map_err(AppError::from)?;
    let user = find_user_by_email(pool.db(), &form.email).await?
        .ok_or_else(|| AppError::NotFound("Người dùng vừa tạo không tìm thấy".to_string()))?;
    let tokens = generate_tokens_for_user(pool.db(), &user).await?;
    Ok(
        axum::Json(ApiResponse::<serde_json::Value>::ok(serde_json::json!({
            "userId": user.id,
            "email": user.email,
            "full_name": user.full_name,
            "role": user.role,
            "access_token": tokens.access_token,
            "refresh_token": tokens.refresh_token,
            "message": "Đăng ký tài khoản thành công!",
        }))).into_response(),
    )
}

pub async fn login(
    State(pool): State<DbPool>,
    headers: HeaderMap,
    Json(form): Json<LoginForm>,
) -> Result<axum::response::Response, AppError> {
    if let Some(retry) = crate::common::rate_limit::check(
        &format!("login:{}", client_ip(&headers)),
        10,
        60,
    ) {
        return Err(AppError::TooManyRequests(retry));
    }
    let user = find_user_by_email(pool.db(), &form.email).await?
        .ok_or_else(|| AppError::Unauthorized("Thông tin đăng nhập không chính xác.".to_string()))?;
    let (valid, upgraded_hash) = verify_and_maybe_upgrade(&form.password, &user.password_hash)?;
    if !valid {
        return Err(AppError::Unauthorized("Thông tin đăng nhập không chính xác.".to_string()));
    }
    if user.status != "active" {
        return Err(AppError::Forbidden(
            "Tài khoản đã bị khoá. Vui lòng liên hệ quản trị viên.".to_string(),
        ));
    }
    if let Some(new_hash) = upgraded_hash {
        crate::db::query(DB_UPDATE_PASSWORD)
            .bind(&new_hash)
            .bind(&user.id)
            .execute(pool.db())
            .await
            .map_err(AppError::from)?;
    }
    if user.is_two_factor_enabled {
        return Ok(
            axum::Json(ApiResponse::<serde_json::Value>::ok(serde_json::json!({
                "requires_2fa": true,
                "userId": user.id,
                "message": "Tài khoản bật xác thực 2 bước. Vui lòng nhập mã xác thực.",
            }))).into_response(),
        );
    }
    let tokens = generate_tokens_for_user(pool.db(), &user).await?;
    Ok(
        axum::Json(ApiResponse::<serde_json::Value>::ok(serde_json::json!({
            "userId": user.id,
            "email": user.email,
            "full_name": user.full_name,
            "role": user.role,
            "access_token": tokens.access_token,
            "refresh_token": tokens.refresh_token,
            "message": "Đăng nhập thành công!",
        }))).into_response(),
    )
}

pub async fn dev_login(
    State(pool): State<DbPool>,
    headers: HeaderMap,
    body: Option<Json<DevLoginForm>>,
) -> Result<axum::response::Response, AppError> {
    if let Some(retry) = crate::common::rate_limit::check(
        &format!("dev-login:{}", client_ip(&headers)),
        5,
        60,
    ) {
        return Err(AppError::TooManyRequests(retry));
    }
    if std::env::var("ENABLE_DEV_LOGIN").as_deref() != Ok("true") {
        return Err(AppError::NotFound("Không tìm thấy đường dẫn".to_string()));
    }
    let dev_email = std::env::var("DEV_USER_EMAIL").unwrap_or_else(|_| "dev@edumap.vn".to_string());
    let dev_password = std::env::var("DEV_USER_PASSWORD").unwrap_or_else(|_| "dev123456".to_string());
    let supplied = body
        .as_ref()
        .map(|Json(form)| form.password.clone())
        .unwrap_or_default();
    if !constant_time_eq(supplied.as_bytes(), dev_password.as_bytes()) {
        return Err(AppError::Unauthorized(
            "Mã truy cập dev-login không đúng.".to_string(),
        ));
    }
    let user = match find_user_by_email(pool.db(), &dev_email).await? {
        Some(user) => user,
        None => {

            let password_hash = hash_password(&dev_password)?;
            crate::db::query(DB_INSERT_USER)
                .bind(&dev_email)
                .bind(&password_hash)
                .bind(&"Dev User".to_string())
                .bind(&"student".to_string())
                .execute(pool.db())
                .await
                .map_err(AppError::from)?;
            find_user_by_email(pool.db(), &dev_email).await?
                .ok_or_else(|| AppError::NotFound("Dev user creation failed".to_string()))?
        }
    };
    if user.status != "active" {
        return Err(AppError::Forbidden(
            "Tài khoản dev đang bị khoá.".to_string(),
        ));
    }
    let allow_admin = std::env::var("DEV_LOGIN_ALLOW_ADMIN")
        .map(|v| v.eq_ignore_ascii_case("true"))
        .unwrap_or(false);
    if matches!(user.role.as_str(), "admin" | "moderator" | "super_admin") && !allow_admin {
        return Err(AppError::Forbidden(
            "dev-login không được cấp quyền quản trị. Đặt DEV_LOGIN_ALLOW_ADMIN=true nếu thật sự cần."
                .to_string(),
        ));
    }
    let tokens = generate_tokens_for_user(pool.db(), &user).await?;
    Ok(
        axum::Json(ApiResponse::<serde_json::Value>::ok(serde_json::json!({
            "userId": user.id,
            "id": user.id,
            "email": user.email,
            "full_name": user.full_name,
            "avatar_url": "https://ui-avatars.com/api/?name=DEV+USER",
            "role": user.role,
            "access_token": tokens.access_token,
            "refresh_token": tokens.refresh_token,
            "message": "Dev login successful!",
        }))).into_response(),
    )
}

pub async fn google_auth(
    State(pool): State<DbPool>,
    Json(body): Json<GoogleForm>,
) -> Result<axum::response::Response, AppError> {

    let email = match (body.email, body.credential) {
        (_, Some(credential)) => verify_google_credential(&credential).await?.email,
        (Some(email), None) if !email.is_empty() => email,
        _ => {
            return Err(AppError::BadRequest(
                "Email từ tài khoản Google là bắt buộc.".to_string(),
            ));
        }
    };
    let user = find_user_by_email(pool.db(), &email).await?;
    let user = match user {
        Some(user) => user,
        None => {

        let password_hash = hash_password("google-auth-no-password")?;
        let _role = body.role.clone();
        crate::db::query(DB_INSERT_USER)
            .bind(&email)
            .bind(&password_hash)
            .bind(&body.full_name.clone().unwrap_or_default())
            .bind(&"student".to_string())
                .execute(pool.db())
                .await
                .map_err(AppError::from)?;
            find_user_by_email(pool.db(), &email).await?
                .ok_or_else(|| AppError::NotFound("Google user creation failed".to_string()))?
        }
    };
    let tokens = generate_tokens_for_user(pool.db(), &user).await?;
    Ok(
        axum::Json(ApiResponse::<serde_json::Value>::ok(serde_json::json!({
            "userId": user.id,
            "email": user.email,
            "full_name": user.full_name,
            "avatar_url": body.avatar_url,
            "role": user.role,
            "access_token": tokens.access_token,
            "refresh_token": tokens.refresh_token,
            "message": "Đăng nhập Google thành công!",
        }))).into_response(),
    )
}

pub async fn refresh(
    State(pool): State<DbPool>,
    headers: HeaderMap,
    Json(form): Json<RefreshForm>,
) -> Result<axum::response::Response, AppError> {
    if let Some(retry) = crate::common::rate_limit::check(
        &format!("refresh:{}", client_ip(&headers)),
        30,
        60,
    ) {
        return Err(AppError::TooManyRequests(retry));
    }
    let user = find_user_by_id(pool.db(), &form.user_id).await?
        .ok_or_else(|| AppError::Unauthorized("Phiên đăng nhập không còn hạn.".to_string()))?;
    if user.status != "active" {
        return Err(AppError::Forbidden(
            "Tài khoản đã bị khoá. Vui lòng liên hệ quản trị viên.".to_string(),
        ));
    }

    let raw_refresh = jsonwebtoken::decode::<Claims>(
        &form.refresh_token,
        &*crate::common::auth::JWT_DECODING_KEY,
        &jsonwebtoken::Validation::default(),
    )
    .map_err(AppError::from)?;
    if raw_refresh.claims.sub != user.id {
        return Err(AppError::Unauthorized("Token làm mới không hợp lệ.".to_string()));
    }
    let tokens = generate_tokens_for_user(pool.db(), &user).await?;
    Ok(
        axum::Json(ApiResponse::<serde_json::Value>::ok(serde_json::json!({
            "userId": user.id,
            "email": user.email,
            "full_name": user.full_name,
            "role": user.role,
            "access_token": tokens.access_token,
            "refresh_token": tokens.refresh_token,
            "message": "Refresh token mới được cấp.",
        }))).into_response(),
    )
}

pub async fn me(
    State(pool): State<DbPool>,
    Extension(user): Extension<AuthUser>,
) -> Result<axum::response::Response, AppError> {
    let profile = find_user_by_id(pool.db(), &user.id).await?
        .ok_or_else(|| AppError::NotFound("Người dùng không tồn tại.".to_string()))?;
    Ok(
        axum::Json(ApiResponse::<serde_json::Value>::ok(serde_json::json!({
            "userId": profile.id,
            "email": profile.email,
            "full_name": profile.full_name,
            "avatar_url": "https://ui-avatars.com/api/?name=ME",
            "role": profile.role,
            "points": 1,
            "level": 1,
            "status": profile.status,
        }))).into_response(),
    )
}

pub async fn update_profile(
    State(pool): State<DbPool>,
    Extension(user): Extension<AuthUser>,
    Json(form): Json<ProfileForm>,
) -> Result<axum::response::Response, AppError> {
    let profile = find_user_by_id(pool.db(), &user.id).await?
        .ok_or_else(|| AppError::NotFound("Người dùng không tồn tại.".to_string()))?;
    crate::db::query(DB_UPDATE_PROFILE)
        .bind(form.full_name.as_deref())
        .bind(form.avatar_url.as_deref())
        .bind(form.phone.as_deref())
        .bind(form.bio.as_deref())
        .bind(form.mbti_type.as_deref())
        .bind(form.date_of_birth.as_deref())
        .bind(form.major.as_deref())
        .bind(&profile.id)
        .execute(pool.db())
        .await
        .map_err(AppError::from)?;
    Ok(
        axum::Json(ApiResponse::<serde_json::Value>::ok(serde_json::json!({
            "userId": profile.id,
            "email": profile.email,
            "full_name": form.full_name.clone().unwrap_or(profile.full_name),
            "role": profile.role,
            "avatar_url": form.avatar_url.clone().unwrap_or_default(),
        }))).into_response(),
    )
}

pub async fn update_preferences(
    State(pool): State<DbPool>,
    Extension(user): Extension<AuthUser>,
    Json(form): Json<PreferencesForm>,
) -> Result<axum::response::Response, AppError> {
    let profile = find_user_by_id(pool.db(), &user.id).await?
        .ok_or_else(|| AppError::NotFound("Người dùng không tồn tại.".to_string()))?;

    let settings = form.notification_settings.unwrap_or_default();
    crate::db::query(DB_UPDATE_PREFERENCES)
        .bind(&profile.id)
        .bind(&form.language.unwrap_or_else(|| "vi".to_string()))
        .bind(&form.theme.unwrap_or_else(|| "dark".to_string()))
        .bind(&form.notifications_enabled.unwrap_or(true))
        .bind(&form.privacy_level.unwrap_or_else(|| "public".to_string()))
        .bind(&settings)
        .execute(pool.db())
        .await
        .map_err(AppError::from)?;
    Ok(
        axum::Json(ApiResponse::<serde_json::Value>::ok(serde_json::json!({
            "userId": profile.id,
            "message": "Cập nhật sở thích thành công!",
        }))).into_response(),
    )
}

pub async fn get_preferences(
    State(pool): State<DbPool>,
    Extension(user): Extension<AuthUser>,
) -> Result<axum::response::Response, AppError> {
    let profile = find_user_by_id(pool.db(), &user.id).await?
        .ok_or_else(|| AppError::NotFound("Người dùng không tồn tại.".to_string()))?;
    let prefs_row = crate::db::query(DB_SELECT_PREFERENCES)
        .bind(&profile.id)
        .fetch_optional(pool.db())
        .await
        .map_err(AppError::from)?;
    let prefs = match prefs_row {
        Some(r) => {
            let p: PreferenceRow = sqlx::FromRow::from_row(&r).map_err(AppError::from)?;
            Some(p)
        }
        None => None,
    };
    let prefs = prefs.unwrap_or_else(|| PreferenceRow {
        user_id: profile.id.clone(),
        language: "vi".to_string(),
        theme: "dark".to_string(),
        notifications_enabled: true,
        privacy_level: "public".to_string(),

        notification_settings: String::new(),
    });
    Ok(
        axum::Json(ApiResponse::<serde_json::Value>::ok(serde_json::json!({
            "userId": profile.id,
            "language": prefs.language,
            "theme": prefs.theme,
            "notifications_enabled": prefs.notifications_enabled,
            "privacy_level": prefs.privacy_level,
            "notification_settings": prefs.notification_settings,
        }))).into_response(),
    )
}

#[allow(dead_code)]
#[derive(Debug, Clone, sqlx::FromRow)]
pub struct PreferenceRow {
    pub user_id: String,
    pub language: String,
    pub theme: String,
    pub notifications_enabled: bool,
    pub privacy_level: String,
    pub notification_settings: String,
}

pub async fn forgot_password(
    State(pool): State<DbPool>,
    headers: HeaderMap,
    Json(form): Json<ForgotPasswordForm>,
) -> Result<axum::response::Response, AppError> {
    if let Some(retry) = crate::common::rate_limit::check(
        &format!("forgot-password:{}", client_ip(&headers)),
        5,
        60,
    ) {
        return Err(AppError::TooManyRequests(retry));
    }
    let user = find_user_by_email(pool.db(), &form.email).await?
        .ok_or_else(|| AppError::BadRequest("Email chưa được đăng ký.".to_string()))?;

    let token = uuid::Uuid::new_v4().to_string();
    let expires_at = DateTime::<Utc>::from_timestamp(current_time() as i64 + 60 * 60, 0)
        .expect("epoch calculation");
    crate::db::query(DB_INSERT_RESET_TOKEN)
        .bind(&token)
        .bind(&user.id)
        .bind(&expires_at)
        .execute(pool.db())
        .await
        .map_err(AppError::from)?;
    let stored = crate::db::query(DB_SELECT_RESET_TOKEN)
        .bind(&token)
        .fetch_optional(pool.db())
        .await
        .map_err(AppError::from)?
        .ok_or_else(|| AppError::Internal("Token creation failed".to_string()))?;
    let _ = stored;

    let mailer_configured = std::env::var("SMTP_HOST")
        .map(|v| !v.trim().is_empty())
        .unwrap_or(false);
    let expose_token = std::env::var("RESET_TOKEN_IN_RESPONSE")
        .map(|v| v == "true")
        .unwrap_or(false);

    if !mailer_configured && !expose_token {
        return Ok(
            axum::Json(ApiResponse::<serde_json::Value>::ok(serde_json::json!({
                "message": "Chưa cấu hình dịch vụ gửi email nên hệ thống không gửi được liên kết đặt lại. Vui lòng liên hệ quản trị viên.",
                "mail_sent": false,
            }))).into_response(),
        );
    }

    Ok(
        axum::Json(ApiResponse::<serde_json::Value>::ok(serde_json::json!({
            "message": if mailer_configured { "Hướng dẫn đặt lại mật khẩu đã được gửi đến email của bạn." } else { "Đặt lại mật khẩu (chế độ dev): dùng token bên dưới." },
            "mail_sent": mailer_configured,
            "reset_token": if expose_token { serde_json::Value::String(token) } else { serde_json::Value::Null },
        }))).into_response(),
    )
}

pub async fn reset_password(
    State(pool): State<DbPool>,
    headers: HeaderMap,
    Json(form): Json<ResetPasswordForm>,
) -> Result<axum::response::Response, AppError> {
    if let Some(retry) = crate::common::rate_limit::check(
        &format!("reset-password:{}", client_ip(&headers)),
        5,
        60,
    ) {
        return Err(AppError::TooManyRequests(retry));
    }
    let token = crate::db::query(DB_SELECT_RESET_TOKEN)
        .bind(&form.token)
        .fetch_optional(pool.db())
        .await
        .map_err(AppError::from)?
        .ok_or_else(|| AppError::BadRequest("Token đặt lại mật khẩu không hợp lệ.".to_string()))?;
    let expires_at = token.get::<DateTime<Utc>, &str>("expires_at");
    if std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .expect("time went backwards")
        .as_secs() > expires_at.timestamp() as u64
    {
        return Err(AppError::BadRequest("Token đặt lại mật khẩu đã hết hạn.".to_string()));
    }
    let user = find_user_by_id(pool.db(), &crate::db::text(&token, "user_id")).await?
        .ok_or_else(|| AppError::Internal("User not found for reset token".to_string()))?;
    let hash = hash_password(&form.new_password)?;
    crate::db::query(DB_UPDATE_PASSWORD)
        .bind(&hash)
        .bind(&user.id)
        .execute(pool.db())
        .await
        .map_err(AppError::from)?;
    crate::db::query(DB_UPDATE_RESET_TOKEN)
        .bind(&form.token)
        .execute(pool.db())
        .await
        .map_err(AppError::from)?;
    Ok(
        axum::Json(ApiResponse::<serde_json::Value>::ok(serde_json::json!({
            "message": "Đặt lại mật khẩu thành công!",
        }))).into_response(),
    )
}

pub async fn change_password(
    State(pool): State<DbPool>,
    Extension(user): Extension<AuthUser>,
    Json(form): Json<ChangePasswordForm>,
) -> Result<axum::response::Response, AppError> {
    let profile = find_user_by_id(pool.db(), &user.id).await?
        .ok_or_else(|| AppError::NotFound("Người dùng không tồn tại.".to_string()))?;

    if profile.password_hash.starts_with("$2a$")
        || profile.password_hash.starts_with("$2b$")
        || profile.password_hash.starts_with("$2y$")
    {
        return Err(AppError::BadRequest(
            "Tài khoản của bạn lưu mật khẩu cũ (BCrypt) — vui lòng sử dụng chức năng".to_string()
                + " đặt lại mật khẩu để đổi mật khẩu mới.",
        ));
    }

    if !verify_password(&form.current_password, &profile.password_hash)? {
        return Err(AppError::BadRequest("Mật khẩu hiện tại không chính xác.".to_string()));
    }

    if verify_password(&form.new_password, &profile.password_hash)? {
        return Err(AppError::BadRequest("Mật khẩu mới phải khác mật khẩu hiện tại.".to_string()));
    }
    let hash = hash_password(&form.new_password)?;
    crate::db::query(DB_UPDATE_PASSWORD)
        .bind(&hash)
        .bind(&profile.id)
        .execute(pool.db())
        .await
        .map_err(AppError::from)?;
    Ok(
        axum::Json(ApiResponse::<serde_json::Value>::ok(serde_json::json!({
            "userId": profile.id,
            "message": "Đổi mật khẩu thành công!",
        }))).into_response(),
    )
}

/// Right to erasure (Nghị định 13/2023/NĐ-CP): anonymise PII, revoke the
/// refresh token and soft-delete the account. The email is replaced with a
/// non-reversible placeholder so the unique constraint frees the original.
pub async fn delete_account(
    State(pool): State<DbPool>,
    Extension(user): Extension<AuthUser>,
    Json(form): Json<DeleteAccountForm>,
) -> Result<axum::response::Response, AppError> {
    let profile = find_user_by_id(pool.db(), &user.id).await?
        .ok_or_else(|| AppError::NotFound("Người dùng không tồn tại.".to_string()))?;
    let (valid, _) = verify_and_maybe_upgrade(&form.password, &profile.password_hash)?;
    if !valid {
        return Err(AppError::Unauthorized(
            "Mật khẩu không đúng. Không thể xoá tài khoản.".to_string(),
        ));
    }
    let placeholder_email = format!("deleted+{}@edumap.invalid", uuid::Uuid::new_v4());
    let locked_hash = hash_password(&uuid::Uuid::new_v4().to_string())?;
    crate::db::query(DB_ANONYMIZE_ACCOUNT)
        .bind(&placeholder_email)
        .bind(&locked_hash)
        .bind(&profile.id)
        .execute(pool.db())
        .await
        .map_err(AppError::from)?;
    Ok(
        axum::Json(ApiResponse::<serde_json::Value>::ok(serde_json::json!({
            "message": "Tài khoản đã được xoá. Dữ liệu cá nhân đã được ẩn danh hoá.",
        }))).into_response(),
    )
}

pub async fn generate_2fa(
    State(pool): State<DbPool>,
    Extension(user): Extension<AuthUser>,
) -> Result<axum::response::Response, AppError> {
    let secret = crate::common::auth::generate_totp_secret();
    crate::db::query(DB_SAVE_2FA_SECRET)
        .bind(&secret)
        .bind(&user.id)
        .execute(pool.db())
        .await
        .map_err(AppError::from)?;
    let url = totp::url(&user.email, "EduMap", &secret);
    Ok(
        axum::Json(ApiResponse::<serde_json::Value>::ok(serde_json::json!({
            "secret": secret,
            "qr_code_url": url,
            "message": "Đã tạo bí mật 2FA. Quét QR và xác nhận mã để kích hoạt.",
        }))).into_response(),
    )
}

pub async fn verify_2fa(
    State(pool): State<DbPool>,
    headers: HeaderMap,
    Json(form): Json<VerifyTwoFactorForm>,
) -> Result<axum::response::Response, AppError> {
    if let Some(retry) = crate::common::rate_limit::check(
        &format!("2fa-verify:{}", client_ip(&headers)),
        10,
        60,
    ) {
        return Err(AppError::TooManyRequests(retry));
    }
    let user = find_user_by_email(pool.db(), &form.email).await?
        .ok_or_else(|| AppError::Unauthorized("Thông tin đăng nhập không chính xác.".to_string()))?;
    let valid_password = verify_password(&form.password, &user.password_hash)?;
    if !valid_password {
        return Err(AppError::Unauthorized("Thông tin đăng nhập không chính xác.".to_string()));
    }
    let secret = user.two_factor_secret.clone()
        .ok_or_else(|| AppError::BadRequest("Chưa có bí mật 2FA.".to_string()))?;
    let valid = match totp::code(&secret) {
        Ok(code) => code == form.token,
        Err(error) => return Err(AppError::BadRequest(error)),
    };
    if !valid {
        return Err(AppError::Unauthorized("Mã 2FA không hợp lệ".to_string()));
    }
    if !user.is_two_factor_enabled {
        crate::db::query(DB_ENABLE_2FA)
            .bind(&user.id)
            .execute(pool.db())
            .await
            .map_err(AppError::from)?;
    }
    let tokens = generate_tokens_for_user(pool.db(), &user).await?;
    Ok(
        axum::Json(ApiResponse::<serde_json::Value>::ok(serde_json::json!({
            "userId": user.id,
            "email": user.email,
            "full_name": user.full_name,
            "role": user.role,
            "access_token": tokens.access_token,
            "refresh_token": tokens.refresh_token,
            "message": "Xác thực 2FA thành công!",
        }))).into_response(),
    )
}

pub async fn logout(
    State(pool): State<DbPool>,
    Extension(user): Extension<AuthUser>,
) -> Result<axum::response::Response, AppError> {
    crate::db::query(DB_UPDATE_REFRESH)
        .bind("invalidated")
        .bind(&user.id)
        .execute(pool.db())
        .await
        .map_err(AppError::from)?;
    Ok(
        axum::Json(ApiResponse::<serde_json::Value>::ok(serde_json::json!({
            "message": "Đăng xuất thành công!",
        }))).into_response(),
    )
}

#[cfg(test)]
mod test {
    use super::*;

    const LEGACY_BCRYPT: &str =
        "$2b$10$8ihwHqyp8bj5.CUMXXZg8.hwiLZkTjHRs4B6JqBm8thI0IYaXMcVO";

    #[test]
    fn test_verify_password_legacy_bcrypt_with_wrong_password() {
        assert_eq!(verify_password("anything", LEGACY_BCRYPT).unwrap(), false,
            "a wrong password must not verify against a legacy bcrypt hash");
        assert_eq!(verify_password("wrong", LEGACY_BCRYPT).unwrap(), false);
    }

    #[test]
    fn test_verify_password_legacy_bcrypt_with_correct_password() {
        // seed.sql hashes `123456` with bcrypt; the seeded admin must be able to
        // sign in.
        assert_eq!(verify_password("123456", LEGACY_BCRYPT).unwrap(), true);
    }

    #[test]
    fn test_verify_and_maybe_upgrade_rehashes_bcrypt() {
        let (ok, upgraded) = verify_and_maybe_upgrade("123456", LEGACY_BCRYPT).unwrap();
        assert!(ok);
        let new_hash = upgraded.expect("bcrypt match must yield an argon2 hash");
        assert!(new_hash.starts_with("$argon2id$v=19$"), "got {}", new_hash);
        assert!(verify_password("123456", &new_hash).unwrap());
    }

    #[test]
    fn test_verify_and_maybe_upgrade_keeps_argon2() {
        let h = hash_password("some-password").unwrap();
        let (ok, upgraded) = verify_and_maybe_upgrade("some-password", &h).unwrap();
        assert!(ok);
        assert!(upgraded.is_none(), "argon2 rows must not be rehashed");
    }

    #[test]
    fn test_verify_and_maybe_upgrade_wrong_bcrypt_password() {
        let (ok, upgraded) = verify_and_maybe_upgrade("nope", LEGACY_BCRYPT).unwrap();
        assert!(!ok);
        assert!(upgraded.is_none());
    }

    #[test]
    fn test_constant_time_eq() {
        assert!(constant_time_eq(b"abc", b"abc"));
        assert!(!constant_time_eq(b"abc", b"abd"));
        assert!(!constant_time_eq(b"abc", b"ab"));
        assert!(constant_time_eq(b"", b""));
    }

    #[test]
    fn test_verify_password_legacy_prefixes() {
        for prefix in ["$2a$", "$2b$", "$2y$"] {
            let h = format!("{}10$salt-hash-data-dfghdfh86786", prefix);
            assert!(PasswordHash::new(h.as_str()).is_err(),
                "must not look like a PHC string: {}", h);
        }
    }

    #[test]
    fn test_verify_password_invalid() {
        let r = verify_password("x", "garbage");
        assert!(r.is_err(), "an invalid hash must be an error, {:?}", r);
    }

    #[test]
    fn test_hash_password_moves_argon2() {
        let h = hash_password("some-password").unwrap();
        let fields: Vec<&str> = h.split('$').collect();
        assert!(fields.len() >= 6, "not a valid argon2 PHC string: {}", h);
        assert!(h.starts_with("$argon2id$v=19$m=19456,t=2,p=1$"), "got {}", h);

        assert_eq!(fields.len(), 6);
        assert!(h.len() > 40);
    }

    #[test]
    fn test_hash_and_verify_round_trip() {
        let h = hash_password("some-password").unwrap();
        assert!(verify_password("some-password", &h).unwrap());
        assert_eq!(
            verify_password("other-password", &h).unwrap(),
            false,
            "a mismatch must be `Ok(false)` and not an internal error"
        );
    }

    #[test]
    fn test_mismatch_legacy_bcrypt() {
        assert_eq!(verify_password("wrong", LEGACY_BCRYPT).unwrap(), false);
    }

    #[test]
    fn test_random_salt_unique() {
        let a = hash_password("x").unwrap();
        let b = hash_password("y").unwrap();
        assert!(a.starts_with("$argon2id$v=19$"), "not argon2: {}", a);
        assert!(b.starts_with("$argon2id$v=19$"), "not argon2: {}", b);

        let fields: Vec<&str> = a.split('$').collect();
        if fields.len() >= 5 {
            let salt = fields[4];
            assert!(salt.len() >= 4 && salt.len() <= 64, "salt length {}", salt.len());
        }
    }

    #[test]
    fn test_different_shadows_per_password() {
        let h1 = hash_password("same").unwrap();
        let h2 = hash_password("same").unwrap();
        assert!(verify_password("same", &h1).unwrap());
        assert!(verify_password("same", &h2).unwrap());
        assert_ne!(h1, h2);
    }

    #[test]
    fn test_verify_interests_current_password_is_true() {
        let h = hash_password("some-password").unwrap();
        assert!(verify_password("some-password", &h).unwrap(),
            "the current password must verify against the new hash");
    }

    #[test]
    fn test_change_password_new_must_differ_from_current() {
        let h = hash_password("some-password").unwrap();

        assert!(verify_password("some-password", &h).unwrap());

        assert_eq!(verify_password("something-else", &h).unwrap(), false);

        assert_ne!("something-else", "some-password");
    }

    #[test]
    fn test_no_argon2_verification_for_legacy_hashes() {
        for prefix in ["$2a$", "$2b$", "$2y$"] {
            let h = format!("{}10$salt-data-hash-123456789012345", prefix);
            assert_eq!(verify_password("correct-old-pass", &h).unwrap(), false,
                "no argon2 solution exists for a BCrypt hash: {}", h);
        }

        assert_eq!(verify_password("wrong-pass", LEGACY_BCRYPT).unwrap(), false);
    }

    #[test]
    fn test_preferences_default() {
        let row = PreferenceRow {
            user_id: String::new(),
            language: "vi".to_string(),
            theme: "dark".to_string(),
            notifications_enabled: true,
            privacy_level: "public".to_string(),
            notification_settings: String::new(),
        };

        let json = serde_json::json!({
            "language": row.language,
            "theme": row.theme,
            "notifications_enabled": row.notifications_enabled,
            "privacy_level": row.privacy_level,
            "notification_settings": row.notification_settings,
        });
        assert_eq!(json.get("notification_settings").unwrap(), "");
    }
}
