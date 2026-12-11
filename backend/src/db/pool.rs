// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

use sqlx::postgres::{PgConnectOptions, PgPoolOptions};
use sqlx::PgPool;
use std::str::FromStr;
use std::time::Duration;

#[derive(Debug, Clone)]
pub struct DbPool {
    inner: PgPool,
}

impl DbPool {

    pub async fn connect(url: &str) -> Self {
        let mut attempt = 0;
        let mut last = None;

        let options = PgConnectOptions::from_str(url)
            .unwrap_or_else(|e| panic!("invalid database URL: {e}"))
            .statement_cache_capacity(0);

        while attempt < 60 {
            attempt += 1;
            let result = PgPoolOptions::new()
                .max_connections(10)
                .acquire_timeout(Duration::from_secs(10))
                .connect_with(options.clone())
                .await;
            match result {
                Ok(pool) => {
                    tracing::info!("database pool connected (attempt {attempt})");
                    return Self { inner: pool };
                }
                Err(e) => {
                    tracing::warn!(
                        "database connection attempt {}/60: {}",
                        attempt,
                        e
                    );
                    last = Some(e);
                    tokio::time::sleep(Duration::from_secs(2)).await;
                }
            }
        }

        panic!(
            "database connection failed after {} attempts: {:?}",
            attempt,
            last
        );
    }

    pub fn db(&self) -> &PgPool {
        &self.inner
    }
}

pub async fn is_healthy(pool: &DbPool) -> bool {
    use sqlx::Executor;
    pool.db()
        .execute(crate::db::query("SELECT 1"))
        .await
        .is_ok()
}