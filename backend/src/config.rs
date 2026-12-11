// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

use once_cell::sync::Lazy;

#[allow(dead_code)]
#[derive(Debug, Clone)]
pub struct Config {

    pub port: u16,

    pub db_url: String,

    pub jwt_secret: String,

    pub ai_service_url: String,

    pub ai_service_timeout: u64,

    pub smtp_host: String,

    pub smtp_port: u16,
}

pub static JWT_SECRET: Lazy<String> = Lazy::new(|| env_var_or("JWT_SECRET", "dev-change-me"));

pub static GOOGLE_CLIENT_ID: Lazy<String> = Lazy::new(|| env_var_or("GOOGLE_CLIENT_ID", ""));

pub static AI_SERVICE_URL: Lazy<String> = Lazy::new(|| env_var_or("AI_SERVICE_URL", "http://127.0.0.1:8000"));

pub static ROUTING_SERVICE_URL: Lazy<String> = Lazy::new(|| env_var_or("ROUTING_SERVICE_URL", "https://router.project-osrm.org"));

impl Config {
    pub fn from_env() -> Self {
        Self {
            port: Self::port(),
            db_url: Self::database_url(),
            jwt_secret: Self::jwt_secret(),
            ai_service_url: Self::ai_service_url(),
            ai_service_timeout: Self::ai_service_timeout(),
            smtp_host: Self::smtp_host(),
            smtp_port: Self::smtp_port(),
        }
    }

    fn db_url() -> String {
        format!(
            "postgres://{}:{}@{}:{}/{}",
            env_var_or("DB_USERNAME", "admin"),
            env_var_or("DB_PASSWORD", "password123"),
            env_var_or("DB_HOST", "localhost"),
            env_var_or("DB_PORT", "5432"),
            env_var_or("DB_DATABASE", "edumap_db"),
        )
    }

    fn database_url() -> String {
        env_var_or("DATABASE_URL", Self::db_url().as_str())
    }

    fn port() -> u16 {
        env_var_or("BACKEND_PORT", "3000").parse().unwrap_or(3000)
    }

    fn jwt_secret() -> String {
        env_var_or("JWT_SECRET", "dev-change-me")
    }

    fn ai_service_url() -> String {
        env_var_or("AI_SERVICE_URL", "http://127.0.0.1:8000")
    }

    fn ai_service_timeout() -> u64 {
        env_var_or("AI_SERVICE_TIMEOUT", "45").parse().unwrap_or(45)
    }

    fn smtp_host() -> String {
        env_var_or("SMTP_HOST", "smtp.gmail.com")
    }

    fn smtp_port() -> u16 {
        env_var_or("SMTP_PORT", "587").parse().unwrap_or(587)
    }
}

pub fn env_var_or(key: &str, default: &str) -> String {
    ::std::env::var(key).unwrap_or_else(|_| default.to_string())
}
