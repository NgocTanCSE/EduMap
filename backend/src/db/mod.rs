// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

pub mod pool;

use sqlx::query::Query;
use sqlx::postgres::PgRow;
use sqlx::{database::HasStatementCache, Database, Row, ValueRef};

pub fn query<'q, DB>(sql: &'q str) -> Query<'q, DB, <DB as Database>::Arguments<'q>>
where
    DB: Database + HasStatementCache,
{
    sqlx::query::<DB>(sql).persistent(false)
}

fn as_text<T>(value: T) -> String
where
    T: ToString,
{
    value.to_string()
}

pub fn text(row: &PgRow, col: &str) -> String {
    if let Ok(v) = row.try_get::<String, _>(col) {
        return v;
    }
    if let Ok(v) = row.try_get::<uuid::Uuid, _>(col) {
        return v.to_string();
    }
    if let Ok(v) = row.try_get::<chrono::DateTime<chrono::Utc>, _>(col) {
        return v.to_rfc3339();
    }
    if let Ok(v) = row.try_get::<chrono::NaiveDateTime, _>(col) {
        return v.to_string();
    }
    if let Ok(v) = row.try_get::<chrono::NaiveDate, _>(col) {
        return v.format("%Y-%m-%d").to_string();
    }
    if let Ok(v) = row.try_get::<chrono::NaiveTime, _>(col) {
        return v.format("%H:%M").to_string();
    }
    if let Ok(v) = row.try_get::<serde_json::Value, _>(col) {
        return v.to_string();
    }
    if let Ok(v) = row.try_get::<i64, _>(col) {
        return as_text(v);
    }
    if let Ok(v) = row.try_get::<i32, _>(col) {
        return as_text(v);
    }
    if let Ok(v) = row.try_get::<f64, _>(col) {
        return as_text(v);
    }
    if let Ok(v) = row.try_get::<bool, _>(col) {
        return as_text(v);
    }
    if let Ok(raw) = row.try_get_raw(col) {
        if !raw.is_null() {
            if let Ok(bytes) = raw.as_bytes() {
                if let Ok(s) = std::str::from_utf8(bytes) {
                    return s.to_string();
                }
            }
        }
    }
    String::new()
}

pub fn opt_text(row: &PgRow, col: &str) -> Option<String> {
    if let Ok(v) = row.try_get::<Option<String>, _>(col) {
        return v;
    }
    if let Ok(v) = row.try_get::<Option<uuid::Uuid>, _>(col) {
        return v.map(|u| u.to_string());
    }
    if let Ok(v) = row.try_get::<Option<chrono::DateTime<chrono::Utc>>, _>(col) {
        return v.map(|d| d.to_rfc3339());
    }
    if let Ok(v) = row.try_get::<Option<chrono::NaiveDateTime>, _>(col) {
        return v.map(|d| d.to_string());
    }
    if let Ok(v) = row.try_get::<Option<chrono::NaiveDate>, _>(col) {
        return v.map(|d| d.format("%Y-%m-%d").to_string());
    }
    if let Ok(v) = row.try_get::<Option<chrono::NaiveTime>, _>(col) {
        return v.map(|t| t.format("%H:%M").to_string());
    }
    if let Ok(v) = row.try_get::<Option<serde_json::Value>, _>(col) {
        return v.map(|j| j.to_string());
    }
    if let Ok(v) = row.try_get::<Option<i64>, _>(col) {
        return v.map(as_text);
    }
    if let Ok(v) = row.try_get::<Option<i32>, _>(col) {
        return v.map(as_text);
    }
    if let Ok(v) = row.try_get::<Option<f64>, _>(col) {
        return v.map(as_text);
    }
    if let Ok(v) = row.try_get::<Option<bool>, _>(col) {
        return v.map(as_text);
    }
    if let Ok(raw) = row.try_get_raw(col) {
        if raw.is_null() {
            return None;
        }
        if let Ok(bytes) = raw.as_bytes() {
            if let Ok(s) = std::str::from_utf8(bytes) {
                return Some(s.to_string());
            }
        }
    }
    None
}

pub fn num(row: &PgRow, col: &str) -> f64 {
    if let Ok(v) = row.try_get::<f64, _>(col) {
        return v;
    }
    if let Ok(v) = row.try_get::<i64, _>(col) {
        return v as f64;
    }
    if let Ok(v) = row.try_get::<i32, _>(col) {
        return v as f64;
    }
    if let Some(s) = opt_text(row, col) {
        if let Ok(v) = s.parse::<f64>() {
            return v;
        }
    }
    0.0
}

pub fn opt_num(row: &PgRow, col: &str) -> Option<f64> {
    if let Ok(v) = row.try_get::<Option<f64>, _>(col) {
        return v;
    }
    if let Ok(v) = row.try_get::<Option<i64>, _>(col) {
        return v.map(|x| x as f64);
    }
    if let Ok(v) = row.try_get::<Option<i32>, _>(col) {
        return v.map(|x| x as f64);
    }
    opt_text(row, col).and_then(|s| s.parse::<f64>().ok())
}

pub fn int(row: &PgRow, col: &str) -> i64 {
    if let Ok(v) = row.try_get::<i64, _>(col) {
        return v;
    }
    if let Ok(v) = row.try_get::<i32, _>(col) {
        return v as i64;
    }
    if let Ok(v) = row.try_get::<f64, _>(col) {
        return v as i64;
    }
    if let Some(s) = opt_text(row, col) {
        if let Ok(v) = s.parse::<i64>() {
            return v;
        }
        if let Ok(v) = s.parse::<f64>() {
            return v as i64;
        }
    }
    0
}

pub fn opt_int(row: &PgRow, col: &str) -> Option<i64> {
    if let Ok(v) = row.try_get::<Option<i64>, _>(col) {
        return v;
    }
    if let Ok(v) = row.try_get::<Option<i32>, _>(col) {
        return v.map(|x| x as i64);
    }
    if let Ok(v) = row.try_get::<Option<f64>, _>(col) {
        return v.map(|x| x as i64);
    }
    opt_text(row, col).and_then(|s| s.parse::<i64>().ok())
}

pub fn json(row: &PgRow, col: &str) -> Option<serde_json::Value> {
    if let Ok(v) = row.try_get::<Option<serde_json::Value>, _>(col) {
        return v;
    }
    if let Ok(v) = row.try_get::<serde_json::Value, _>(col) {
        return Some(v);
    }
    opt_text(row, col).and_then(|s| serde_json::from_str::<serde_json::Value>(&s).ok())
}

pub fn flag(row: &PgRow, col: &str) -> bool {
    if let Ok(v) = row.try_get::<bool, _>(col) {
        return v;
    }
    if let Ok(v) = row.try_get::<i64, _>(col) {
        return v != 0;
    }
    if let Ok(v) = row.try_get::<i32, _>(col) {
        return v != 0;
    }
    match opt_text(row, col).as_deref() {
        Some("t") | Some("true") | Some("1") | Some("yes") => true,
        _ => false,
    }
}

pub fn opt_flag(row: &PgRow, col: &str) -> Option<bool> {
    if let Ok(v) = row.try_get::<Option<bool>, _>(col) {
        return v;
    }
    if let Ok(v) = row.try_get::<Option<i64>, _>(col) {
        return v.map(|x| x != 0);
    }
    if let Ok(v) = row.try_get::<Option<i32>, _>(col) {
        return v.map(|x| x != 0);
    }
    opt_text(row, col).map(|s| matches!(s.as_str(), "t" | "true" | "1" | "yes"))
}

pub fn text_list(row: &PgRow, col: &str) -> Vec<String> {
    if let Ok(v) = row.try_get::<Option<Vec<String>>, _>(col) {
        return v.unwrap_or_default();
    }
    if let Some(s) = opt_text(row, col) {
        if let Ok(parsed) = serde_json::from_str::<Vec<String>>(&s) {
            return parsed;
        }
    }
    Vec::new()
}

pub async fn udt(pool: &sqlx::PgPool, table: &str, col: &str) -> Option<String> {
    let row = query::<sqlx::Postgres>(
        "SELECT udt_name FROM information_schema.columns \
         WHERE table_schema = 'public' AND table_name = $1 AND column_name = $2 LIMIT 1",
    )
    .bind(table)
    .bind(col)
    .fetch_optional(pool)
    .await
    .ok()
    .flatten()?;
    Some(text(&row, "udt_name"))
}
