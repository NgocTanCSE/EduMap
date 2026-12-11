// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

use std::collections::{HashMap, VecDeque};
use std::sync::Mutex;
use std::time::{Duration, Instant};

const MAX_KEYS: usize = 10_000;

static LIMITS: once_cell::sync::Lazy<Mutex<HashMap<String, VecDeque<Instant>>>> =
    once_cell::sync::Lazy::new(|| Mutex::new(HashMap::new()));

pub fn check(key: &str, limit: usize, window_secs: u64) -> Option<u64> {
    let window = Duration::from_secs(window_secs);
    let now = Instant::now();
    let mut map = LIMITS
        .lock()
        .expect("rate limit mutex poisoned");

    if let Some(deque) = map.get_mut(key) {
        while let Some(&oldest) = deque.front() {
            if now.duration_since(oldest) >= window {
                deque.pop_front();
            } else {
                break;
            }
        }

        if deque.is_empty() {
            map.remove(key);
        }
    }

    if !map.contains_key(key) && map.len() >= MAX_KEYS {
        map.retain(|_, deque| {
            deque.back()
                .is_some_and(|&last| now.duration_since(last) < window)
        });
        if map.len() >= MAX_KEYS {
            if let Some(evict) = map
                .iter()
                .min_by_key(|(_, deque)| deque.back().copied().unwrap_or(now))
                .map(|(k, _)| k.clone())
            {
                map.remove(&evict);
            }
        }
    }

    let deque = map.entry(key.to_string()).or_default();
    if deque.len() < limit {
        deque.push_back(now);
        None
    } else {
        let oldest = deque.front().copied().expect("a full window is non-empty");
        let retry = window
            .checked_sub(now.duration_since(oldest))
            .unwrap_or(Duration::ZERO);

        Some(retry.as_secs().max(1))
    }
}
