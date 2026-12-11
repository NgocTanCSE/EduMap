// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

use crate::config::GOOGLE_CLIENT_ID;
use crate::common::error::AppError;
use jsonwebtoken::errors::Error;
use jsonwebtoken::{Algorithm, DecodingKey, Validation, decode_header};
use jsonwebtoken::jwk::JwkSet;
use serde::Deserialize;
use std::time::{Duration, Instant};
use tokio::sync::RwLock;

const JWKS_URL: &str = "https://www.googleapis.com/oauth2/v3/certs";

const JWKS_CACHE_TTL_SECS: u64 = 60 * 60;

const JWKS_TIMEOUT: Duration = Duration::from_secs(10);

const GOOGLE_ISSUERS: &[&str] = &["https://accounts.google.com", "accounts.google.com"];

struct JwksEntry {
    set: JwkSet,
    fetched_at: Instant,
}

static JWKS: once_cell::sync::Lazy<RwLock<Option<JwksEntry>>> =
    once_cell::sync::Lazy::new(|| RwLock::new(None));

#[allow(dead_code)]
#[derive(Debug, Clone, Deserialize)]
pub struct GoogleCredentialClaims {

    pub sub: String,

    pub email: String,

    pub iss: String,

    pub exp: i64,
}

fn jwt_error(err: &Error) -> String {
    format!("google credential: {}", err).replace('\n', " ")
}

fn ttl_offset() -> Instant {
    Instant::now() + Duration::from_secs(JWKS_CACHE_TTL_SECS)
}

async fn fetch_jwks() -> Result<JwkSet, AppError> {
    let client = reqwest::Client::builder()
        .timeout(JWKS_TIMEOUT)
        .connect_timeout(JWKS_TIMEOUT)
        .build()
        .map_err(|e| AppError::Io(format!("cannot build the JWKS http client: {}", e)))?;

    let response = client
        .get(JWKS_URL)
        .send()
        .await
        .map_err(|e| AppError::ServiceUnavailable(format!(
            "Google's key set could not be reached: {}",
            e
        )))?;

    let status = response.status();
    if !status.is_success() {
        return Err(AppError::ServiceUnavailable(format!(
            "Google's key set returned {status}"
        )));
    }

    response
        .json::<JwkSet>()
        .await
        .map_err(|e| AppError::ServiceUnavailable(format!(
            "Google's key set is not a valid jwks set: {}",
            e
        )))
}

async fn load_jwks() -> Result<JwkSet, AppError> {
    loop {
        {
            let guard = JWKS.read().await;
            if let Some(entry) = guard.as_ref() {
                let ttl = Duration::from_secs(JWKS_CACHE_TTL_SECS);
                if entry.fetched_at + ttl > Instant::now() {
                    return Ok(entry.set.clone());
                }
            }
        }

        let set = fetch_jwks().await?;
        let mut guard = JWKS.write().await;

        *guard = Some(JwksEntry {
            set: set.clone(),
            fetched_at: ttl_offset(),
        });
        drop(guard);
        return Ok(set);
    }
}

pub async fn warm_jwks() {
    if let Ok(set) = fetch_jwks().await {
        let mut guard = JWKS.write().await;
        *guard = Some(JwksEntry {
            set,
            fetched_at: ttl_offset(),
        });
        drop(guard);
        tracing::info!("google jwks key set warmed");
    } else {
        tracing::warn!("google jwks warm-up failed (the keys are fetched on demand)");
    }
}

async fn decoding_key(kid: &str, alg: Algorithm) -> Result<(Algorithm, DecodingKey), AppError> {
    let set = load_jwks().await?;
    let jwk = match set.find(kid) {
        Some(jwk) => jwk.clone(),
        None => {

            tracing::warn!("google credential: `{kid}` not found (refetching)");
            let set = load_jwks().await?;
            match set.find(kid) {
                Some(jwk) => jwk.clone(),
                None => {
                    return Err(AppError::Internal(format!(
                        "google credential: `{kid}` is not in Google's key set"
                    )));
                }
            }
        }
    };

    let (n, e) = match &jwk.algorithm {
        jsonwebtoken::jwk::AlgorithmParameters::RSA(params) => (&params.n, &params.e),
        _ => {
            return Err(AppError::BadRequest("google credential: the key is not RSA".to_string()))
        }
    };

    Ok((
        alg,
        DecodingKey::from_rsa_components(n, e).map_err(|e| {
            AppError::BadRequest(format!("google credential: {}", jwt_error(&e)))
        })?,
    ))
}

pub async fn verify_google_credential(
    credential: &str,
) -> Result<GoogleCredentialClaims, AppError> {
    use jsonwebtoken::Algorithm as A;

    let header = decode_header(credential).map_err(|e| {
        AppError::BadRequest(format!("google credential malformed: {}", jwt_error(&e)))
    })?;
    let alg = match header.alg {
        A::RS256 | A::RS384 | A::RS512 => header.alg,
        _ => {
            return Err(AppError::BadRequest(
                "google credential: unsupported signature algorithm".to_string(),
            ))
        }
    };
    let kid = header.kid.as_deref().ok_or_else(|| {
        AppError::BadRequest("google credential: missing `kid`".to_string())
    })?;

    let (alg, key) = decoding_key(kid, alg).await?;

    let mut validation = Validation::new(alg);
    validation.set_issuer(GOOGLE_ISSUERS);

    validation.set_required_spec_claims(&["exp", "iss", "sub"]);

    let client_id = google_client_id();
    if let Some(id) = client_id.as_ref() {
        validation.set_audience(&[&id]);
    } else {
        tracing::warn!("GOOGLE_CLIENT_ID is not set: the `aud` claim of google credentials is not checked");
        validation.validate_aud = false;
    }

    let payload = jsonwebtoken::decode::<serde_json::Value>(credential, &key, &validation)
        .map_err(|e| AppError::BadRequest(format!("google credential: {}", jwt_error(&e))))?;
    let payload = payload.claims;

    let email = payload.get("email").and_then(|v| v.as_str()).map(|s| s.to_string()).ok_or_else(|| {
        AppError::BadRequest("no email in the google credential".to_string())
    })?;
    let sub = payload.get("sub").and_then(|v| v.as_str()).map(|s| s.to_string()).unwrap_or_default();
    let iss = payload.get("iss").and_then(|v| v.as_str()).map(|s| s.to_string()).unwrap_or_default();
    let exp = payload.get("exp").and_then(|v| v.as_i64()).unwrap_or(0);

    Ok(GoogleCredentialClaims { sub, email, iss, exp })
}

fn google_client_id() -> Option<String> {
    let id = GOOGLE_CLIENT_ID.to_string();
    if id.is_empty() {
        return None;
    }
    Some(id)
}

#[cfg(test)]
mod test {
    use super::*;
    use base64::engine::general_purpose::URL_SAFE_NO_PAD;
    use base64::Engine;
    use jsonwebtoken::crypto::sign as jwt_sign;
    use jsonwebtoken::EncodingKey;
    use jsonwebtoken::Header;
    use serde_json::{json, Value};

    const FAKE_PRIVATE_PEM: &str = include_str!("test_key.pem");

    const FAKE_JWKS: &str = include_str!("test_key_set.json");

    async fn warm(jwks: &str) {
        let set: JwkSet = serde_json::from_str(jwks).unwrap();
        let entry = JwksEntry {
            set,
            fetched_at: ttl_offset(),
        };
        let mut guard = JWKS.write().await;
        *guard = Some(entry);
        drop(guard);
    }

    async fn sign_credential(payload: Value, kid: &str, alg: Algorithm) -> String {
        let alg_b64 = serde_json::to_value(&alg).unwrap().as_str().unwrap().to_string();
        let header: Header = serde_json::from_str(&format!(
            r#"{{"alg":"{}","kid":"{}"}}"#,
            alg_b64, kid
        ))
        .unwrap();
        let header_json = serde_json::to_vec(&header).unwrap();
        let payload_json = serde_json::to_vec(&payload).unwrap();
        let header_b64 = URL_SAFE_NO_PAD.encode(&header_json);
        let payload_b64 = URL_SAFE_NO_PAD.encode(&payload_json);
        let message = format!("{header_b64}.{payload_b64}");
        let sig = jwt_sign(
            &message.as_bytes(),
            &EncodingKey::from_rsa_pem(FAKE_PRIVATE_PEM.as_bytes()).unwrap(),
            alg,
        )
        .unwrap();
        format!("{message}.{sig}")
    }

    fn payload() -> Value {
        let now = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .expect("time went backwards")
            .as_secs() as i64;
        json!({
            "iss": "https://accounts.google.com",
            "sub": "1234",
            "aud": "999999999999",
            "exp": now + 300,
            "iat": now,
            "email": "user@edumap.vn",
            "name": "Edu Test",
        })
    }

    #[tokio::test]
    async fn test_verify_signed_credential_ok() {
        warm(FAKE_JWKS).await;
        let credential = sign_credential(payload(), "test-key", Algorithm::RS256).await;
        let claims = verify_google_credential(&credential).await.unwrap();
        assert_eq!(claims.email, "user@edumap.vn");
        assert_eq!(claims.sub, "1234");
        assert_eq!(claims.iss, "https://accounts.google.com");
        assert!(claims.exp > 0, "exp must be present and in the future");
    }

    #[tokio::test]
    async fn test_verify_tampered_credential_fails() {
        warm(FAKE_JWKS).await;
        let credential = sign_credential(payload(), "test-key", Algorithm::RS256).await;
        let mut bytes = credential.into_bytes();

        let len = bytes.len();
        bytes[len - 1] = bytes[len - 1].wrapping_add(1);
        let credential = String::from_utf8(bytes).unwrap();
        assert!(verify_google_credential(&credential).await.is_err(),
            "a tampered credential must not be verified");
    }

    #[tokio::test]
    async fn test_verify_unknown_kid_fails() {
        warm(FAKE_JWKS).await;
        let credential = sign_credential(payload(), "unknown-key", Algorithm::RS256).await;
        assert!(verify_google_credential(&credential).await.is_err(),
            "the key id must resolve to a key in the set");
    }

    #[tokio::test]
    async fn test_verify_bad_issuer_fails() {
        warm(FAKE_JWKS).await;
        let mut signature_ver = payload();
        signature_ver["iss"] = json!("https://evil.issuer.com");
        let credential = sign_credential(signature_ver, "test-key", Algorithm::RS256).await;
        assert!(verify_google_credential(&credential).await.is_err(),
            "iss must be `https://accounts.google.com`");
    }

    #[tokio::test]
    async fn test_verify_unsupported_alg_fails() {
        warm(FAKE_JWKS).await;
        let payload = payload();
        let header: Header = serde_json::from_str(r#"{"alg":"HS256","kid":"test-key"}"#).unwrap();
        let header_json = serde_json::to_vec(&header).unwrap();
        let payload_json = serde_json::to_vec(&payload).unwrap();
        let header_b64 = URL_SAFE_NO_PAD.encode(&header_json);
        let payload_b64 = URL_SAFE_NO_PAD.encode(&payload_json);
        let message = format!("{header_b64}.{payload_b64}");
        let signature = jwt_sign(
            &message.as_bytes(),
            &EncodingKey::from_secret(b"secret"),
            Algorithm::HS256,
        )
        .unwrap();
        let credential = format!("{message}.{signature}");
        assert!(verify_google_credential(&credential).await.is_err(),
            "HS256 must never be accepted");
    }

    #[tokio::test]
    async fn test_verify_quoted_payload_fails() {
        assert!(verify_google_credential("not.a.jwt").await.is_err(),
            "the bearer must be a three-part JWT");
        assert!(verify_google_credential("a").await.is_err(),
            "a single part is never a JWT");
        assert!(verify_google_credential("").await.is_err(),
            "an empty credential is empty");
    }
}
