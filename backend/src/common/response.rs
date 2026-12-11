// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ApiResponse<T> {

    pub success: bool,

    pub data: T,

    pub message: Option<String>,

    pub timestamp: String,
}

impl<T> ApiResponse<T> {

    pub fn ok(data: T) -> Self {
        Self {
            success: true,
            data,
            message: None,
            timestamp: chrono::Utc::now().to_rfc3339(),
        }
    }

    pub fn failure(message: String) -> Self
    where
        T: Default,
    {
        Self {
            success: false,
            data: T::default(),
            message: Some(message),
            timestamp: chrono::Utc::now().to_rfc3339(),
        }
    }

}

impl<T> Default for ApiResponse<T>
where
    T: Default,
{
    fn default() -> Self {
        Self::ok(T::default())
    }
}