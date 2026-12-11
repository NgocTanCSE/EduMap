// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

use crate::common::auth::{AuthUser, authenticated_user};
use crate::common::error::AppError;
use crate::db::pool::DbPool;
use axum::extract::{Extension, State};
use axum::response::sse::{Event, KeepAlive, Sse};
use futures::Stream;
use serde::{Deserialize, Serialize};
use serde_json::Value;
use std::collections::HashMap;
use std::convert::Infallible;
use std::sync::Arc;
use once_cell::sync::OnceCell;
use std::time::Duration;
use tokio::sync::mpsc;
use tokio::sync::RwLock;

type SseChannel = mpsc::Sender<Event>;

pub static HUB: OnceCell<Arc<NotificationHub>> = OnceCell::new();

pub fn hub() -> Arc<NotificationHub> {
    HUB.get_or_init(|| Arc::new(NotificationHub::default())).clone()
}

pub fn init_hub(hub: NotificationHub) {
    let _ = HUB.set(Arc::new(hub));
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Notification {
    pub id: String,
    pub user_id: String,
    pub title: String,
    pub body: String,
    pub channel: String,
    pub sent_at: String,
    pub data: Option<Value>,
}

#[derive(Default)]
pub struct NotificationHub {
    subscribers: RwLock<HashMap<String, Vec<SseChannel>>>,
}

impl NotificationHub {

    pub async fn subscribe(&self, user_id: &str) -> (SseChannel, mpsc::Receiver<Event>) {

        let (tx, rx) = mpsc::channel(1000);
        self.subscribers.write().await.entry(user_id.to_string()).or_default().push(tx.clone());
        (tx, rx)
    }

    pub async fn notify_user(&self, user_id: &str, payload: &Notification) {
        match Event::default().json_data(payload.clone()) {
            Ok(event) => {
                let mut subs = self.subscribers.write().await;
                if let Some(list) = subs.get_mut(user_id) {
                    list.retain(|tx| match tx.try_send(event.clone()) {
                        Ok(()) => true,
                        Err(e) => match e {
                            mpsc::error::TrySendError::Closed(_) => false,
                            mpsc::error::TrySendError::Full(_) => {
                                tracing::warn!(
                                    "notification channel full, message dropped (user={})",
                                    user_id
                                );
                                true
                            }
                        },
                    });
                }
            }
            Err(_) => tracing::warn!("cannot serialize the notification event"),
        }
    }
}

pub async fn subscribe_sse(
    State(_pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
) -> Result<Sse<impl Stream<Item = Result<Event, Infallible>>>, AppError> {
    let user = authenticated_user(user)?;

    let hub = hub();
    let (_tx, rx) = hub.subscribe(&user.id).await;

    tracing::trace!("subscribed: user_id={}", user.id);

    let stream = futures::stream::unfold(rx, |mut rx| async move {
        match rx.recv().await {
            Some(event) => Some((Ok::<_, Infallible>(event), rx)),
            None => None,
        }
    });

    Ok(Sse::new(stream).keep_alive(
        KeepAlive::default().interval(Duration::from_secs(20)),
    ))
}
