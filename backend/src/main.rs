// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

mod config;
mod common;
mod db;
mod dto;
mod modules;
mod router;
mod utils;

use common::logging::init_logging;
use config::Config;
use db::pool::DbPool;
use router::create_router;
use std::net::SocketAddr;

#[tokio::main]
async fn main() {

    init_logging();
    tracing::info!("starting edumap-backend (Rust/axum)");

    let config = Config::from_env();
    tracing::info!("configuration loaded");

    let pool = DbPool::connect(&config.db_url).await;
    tracing::info!("database pool connected");

    crate::common::notifications::init_hub(crate::common::notifications::NotificationHub::default());
    tracing::info!("notification hub initialized");

    crate::common::google_jwks::warm_jwks().await;
    tracing::info!("google key set warmed (offline tests do not run this)");

    let app = create_router(pool);

    let addr: SocketAddr = format!("0.0.0.0:{}", config.port).parse().unwrap();
    tracing::info!("listening on {}", addr);

    let listener = tokio::net::TcpListener::bind(addr).await.unwrap();

    if let Err(e) = axum::serve(listener, app).await {
        tracing::error!("server error: {}", e);
        std::process::exit(1);
    }
}
