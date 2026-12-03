//! In-memory sliding-window rate limiter (auth endpoints).
//!
//! Render free tier runs a **single process** per service, so one in-process
//! map is enough — no Redis.  Each key holds the timestamps of the requests
//! inside the current window (`VecDeque`, oldest first).  `check` prunes
//! entries older than the window, admits the request when the deque is still
//! under `limit`, and otherwise reports how many seconds to wait until the
//! oldest entry falls out of the window.
use std::collections::{HashMap, VecDeque};
use std::sync::Mutex;
use std::time::{Duration, Instant};

/// Maximum number of live keys; beyond this the map is pruned of inactive
/// keys before inserting a new one (blocks IP fuzz from leaking memory).
const MAX_KEYS: usize = 10_000;

/// The single global limiter — one process, one map.
static LIMITS: once_cell::sync::Lazy<Mutex<HashMap<String, VecDeque<Instant>>>> =
    once_cell::sync::Lazy::new(|| Mutex::new(HashMap::new()));

/// Check a sliding window.
///
/// Returns `None` when the request is allowed (its timestamp is recorded),
/// or `Some(retry_after_secs)` when the key already has `limit` entries
/// inside `window_secs`.  Timestamps older than the window are dropped on
/// every call, and keys that go empty are removed.  Blocked requests are
/// *not* recorded, so the window never extends under attack.
pub fn check(key: &str, limit: usize, window_secs: u64) -> Option<u64> {
    let window = Duration::from_secs(window_secs);
    let now = Instant::now();
    let mut map = LIMITS
        .lock()
        .expect("rate limit mutex poisoned");

    // Drop this key's entries that fell out of the window (oldest first).
    if let Some(deque) = map.get_mut(key) {
        while let Some(&oldest) = deque.front() {
            if now.duration_since(oldest) >= window {
                deque.pop_front();
            } else {
                break;
            }
        }
        // The key went empty → remove it so dead keys do not accumulate.
        if deque.is_empty() {
            map.remove(key);
        }
    }

    // Key cap: prune keys with no activity inside the window before creating
    // a new entry; if still full, evict the least-recently-active key.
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
        // At least 1s so the client does not hot-retry inside the same tick.
        Some(retry.as_secs().max(1))
    }
}
