// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

use axum::http::StatusCode;
use axum::response::IntoResponse;
use serde_json;
use std::fmt;

#[derive(Debug)]
pub enum AppError {

    BadRequest(String),

    Unauthorized(String),

    Forbidden(String),

    NotFound(String),

    Conflict(String),

    Internal(String),

    External(String),

    Io(String),

    ServiceUnavailable(String),

    TooManyRequests(u64),
}

impl AppError {

    pub fn status(&self) -> StatusCode {
        match self {
            AppError::BadRequest(_) => StatusCode::BAD_REQUEST,

            AppError::Unauthorized(_) => StatusCode::UNAUTHORIZED,
            AppError::Forbidden(_) => StatusCode::FORBIDDEN,
            AppError::NotFound(_) => StatusCode::NOT_FOUND,
            AppError::Conflict(_) => StatusCode::CONFLICT,
            AppError::Internal(_) => StatusCode::INTERNAL_SERVER_ERROR,
            AppError::External(_) => StatusCode::SERVICE_UNAVAILABLE,
            AppError::Io(_) => StatusCode::INTERNAL_SERVER_ERROR,
            AppError::ServiceUnavailable(_) => StatusCode::SERVICE_UNAVAILABLE,
            AppError::TooManyRequests(_) => StatusCode::TOO_MANY_REQUESTS,
        }
    }
}

impl IntoResponse for AppError {
    fn into_response(self) -> axum::response::Response {
        let status = self.status();
        // Internal/Io/ServiceUnavailable messages can carry SQL text, table and
        // column names or upstream URLs. Log them server-side and only hand the
        // client a generic message plus a correlation id; the 4xx variants are
        // user-facing by design and are shown as-is.
        let client_message = match self {
            AppError::BadRequest(m)
            | AppError::Unauthorized(m)
            | AppError::Forbidden(m)
            | AppError::NotFound(m)
            | AppError::Conflict(m) => m,
            AppError::TooManyRequests(retry) => {
                format!("Quá nhiều yêu cầu. Thử lại sau {}s.", retry)
            }
            AppError::Internal(detail)
            | AppError::External(detail)
            | AppError::Io(detail)
            | AppError::ServiceUnavailable(detail) => {
                let request_id = uuid::Uuid::new_v4().to_string();
                tracing::error!(request_id = %request_id, status = status.as_u16(), detail = %detail, "internal error");
                match status {
                    StatusCode::SERVICE_UNAVAILABLE => {
                        format!("Dịch vụ tạm thời không sẵn sàng. Mã lỗi: {request_id}")
                    }
                    _ => format!(
                        "Đã xảy ra lỗi hệ thống. Vui lòng thử lại. Mã lỗi: {request_id}"
                    ),
                }
            }
        };
        let body = serde_json::json!({
            "success": false,
            "data": serde_json::Value::Null,
            "message": client_message,
            "timestamp": chrono::Utc::now().to_rfc3339(),
        });
        (status, axum::Json(body)).into_response()
    }
}

impl From<sqlx::Error> for AppError {

    fn from(err: sqlx::Error) -> Self {
        match err {
            sqlx::Error::RowNotFound => AppError::NotFound("Không tìm thấy dữ liệu.".to_string()),
            _ => AppError::Internal(format!("Lỗi cơ sở dữ liệu: {}", err)),
        }
    }
}

impl From<uuid::Error> for AppError {
    fn from(err: uuid::Error) -> Self {
        AppError::Internal(format!("Lỗi UUID: {}", err))
    }
}

impl From<reqwest::Error> for AppError {
    fn from(err: reqwest::Error) -> Self {
        AppError::External(format!("Lỗi dịch vụ bên ngoài: {}", err))
    }
}

impl From<std::num::ParseIntError> for AppError {
    fn from(err: std::num::ParseIntError) -> Self {
        AppError::BadRequest(format!("tham số không hợp lệ: {}", err))
    }
}

impl From<std::num::ParseFloatError> for AppError {
    fn from(err: std::num::ParseFloatError) -> Self {
        AppError::BadRequest(format!("tham số không hợp lệ: {}", err))
    }
}

impl From<serde_json::Error> for AppError {
    fn from(err: serde_json::Error) -> Self {
        AppError::BadRequest(format!("dữ liệu không hợp lệ: {}", err))
    }
}

impl From<axum::Error> for AppError {
    fn from(err: axum::Error) -> Self {
        AppError::Internal(format!("Lỗi phản hồi yêu cầu: {}", err))
    }
}

impl From<jsonwebtoken::errors::Error> for AppError {
    fn from(err: jsonwebtoken::errors::Error) -> Self {
        AppError::Unauthorized(format!("Token không hợp lệ: {}", err))
    }
}

impl From<String> for AppError {
    fn from(err: String) -> Self {
        AppError::Internal(err)
    }
}

impl fmt::Display for AppError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            AppError::BadRequest(m) => write!(f, "BadRequest: {m}"),

            AppError::Unauthorized(m) => write!(f, "Unauthorized: {m}"),
            AppError::Forbidden(m) => write!(f, "Forbidden: {m}"),
            AppError::NotFound(m) => write!(f, "NotFound: {m}"),
            AppError::Conflict(m) => write!(f, "Conflict: {m}"),
            AppError::Internal(m) => write!(f, "Internal: {m}"),
            AppError::External(m) => write!(f, "External: {m}"),
            AppError::Io(m) => write!(f, "Io: {m}"),
            AppError::ServiceUnavailable(m) => write!(f, "ServiceUnavailable: {m}"),
            AppError::TooManyRequests(retry) => {
                write!(f, "TooManyRequests: retry after {retry}s")
            }
        }
    }
}

impl std::error::Error for AppError {}

impl From<std::io::Error> for AppError {
    fn from(err: std::io::Error) -> Self {
        AppError::Io(format!("Lỗi file hệ thống: {err}"))
    }
}

impl From<axum::extract::multipart::MultipartError> for AppError {
    fn from(err: axum::extract::multipart::MultipartError) -> Self {
        AppError::Io(format!("Lỗi tải lên dữ liệu: {err}"))
    }
}

impl From<argon2::password_hash::Error> for AppError {

    fn from(err: argon2::password_hash::Error) -> Self {
        AppError::Internal(format!("Lỗi mật khẩu: {err}"))
    }
}
