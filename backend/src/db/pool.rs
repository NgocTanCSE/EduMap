//! Postgres pool using `sqlx` (Postgres + PostGIS).
//!
//! Retries until the DB is up (startup health check); the pool is shared
//! (`Arc`) across handlers via `State`.

use sqlx::postgres::{PgConnectOptions, PgPoolOptions};
use sqlx::PgPool;
use std::str::FromStr;
use std::time::Duration;

#[derive(Debug, Clone)]
pub struct DbPool {
    inner: PgPool,
}

impl DbPool {
    /// Connect to the DSN (built by `Config::db_url`), retrying until the DB
    /// is available — the containers start in sequence (db first).
    pub async fn connect(url: &str) -> Self {
        let mut attempt = 0;
        let mut last = None;

        // Supabase chạy PgBouncer ở **transaction mode**: connection vật lý được
        // luân chuyển giữa các client, nên statement cache của sqlx gặp
        // `prepared statement "sqlx_s_N" already exists` (AGENTS §24). Đặt cache
        // = 0 ở **cấp kết nối** để mọi câu lệnh đi dưới dạng unnamed statement —
        // `Query::persistent(false)` một mình vẫn để lại entry trong cache của
        // connection (lỗi tái hiện 1/5 request trên `/api/mentoring/mentors`).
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

    /// Expose the raw pool (used by sqlx queries in repositories).
    pub fn db(&self) -> &PgPool {
        &self.inner
    }
}

/// Quick check that the pool can query the database (a harmless `SELECT 1`).
pub async fn is_healthy(pool: &DbPool) -> bool {
    use sqlx::Executor;
    pool.db()
        .execute(crate::db::query("SELECT 1"))
        .await
        .is_ok()
}