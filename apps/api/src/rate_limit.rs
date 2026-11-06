use crate::{config::Config, error::ApiError};
use axum::{
    body::Body,
    extract::{ConnectInfo, Request, State},
    http::{header::RETRY_AFTER, HeaderValue, StatusCode},
    middleware::Next,
    response::{IntoResponse, Response},
};
use ipnet::IpNet;
use std::{
    collections::HashMap,
    net::{IpAddr, SocketAddr},
    sync::{Arc, Mutex},
    time::{Duration, Instant},
};

pub struct RateLimiter {
    auth_requests: u32,
    auth_window: Duration,
    sync_requests: u32,
    sync_window: Duration,
    trusted_proxy_cidrs: Vec<IpNet>,
    windows: Mutex<HashMap<String, Window>>,
}

struct Window {
    started: Instant,
    count: u32,
}

impl RateLimiter {
    pub fn new(config: &Config) -> Self {
        Self {
            auth_requests: config.auth_rate_limit_requests,
            auth_window: config.auth_rate_limit_window,
            sync_requests: config.sync_rate_limit_requests,
            sync_window: config.sync_rate_limit_window,
            trusted_proxy_cidrs: config.trusted_proxy_cidrs.clone(),
            windows: Mutex::new(HashMap::new()),
        }
    }

    fn check(&self, key: String, sync: bool) -> Result<(), u64> {
        let (maximum, duration) = if sync {
            (self.sync_requests, self.sync_window)
        } else {
            (self.auth_requests, self.auth_window)
        };
        let now = Instant::now();
        let mut windows = self
            .windows
            .lock()
            .unwrap_or_else(|error| error.into_inner());
        if windows.len() > 10_000 {
            windows.retain(|_, window| now.duration_since(window.started) < duration);
        }
        let window = windows.entry(key).or_insert(Window {
            started: now,
            count: 0,
        });
        if now.duration_since(window.started) >= duration {
            window.started = now;
            window.count = 0;
        }
        if window.count >= maximum {
            let remaining = duration.saturating_sub(now.duration_since(window.started));
            return Err(remaining.as_secs().max(1));
        }
        window.count += 1;
        Ok(())
    }

    fn client_key(&self, request: &Request<Body>) -> String {
        let peer = request
            .extensions()
            .get::<ConnectInfo<SocketAddr>>()
            .map(|info| info.0.ip());
        let trusted = peer.is_some_and(|peer| {
            self.trusted_proxy_cidrs
                .iter()
                .any(|cidr| cidr.contains(&peer))
        });
        if trusted {
            let forwarded = request
                .headers()
                .get("cf-connecting-ip")
                .and_then(|value| value.to_str().ok())
                .and_then(|value| value.parse::<IpAddr>().ok())
                .or_else(|| {
                    request
                        .headers()
                        .get("x-forwarded-for")
                        .and_then(|value| value.to_str().ok())
                        .and_then(|value| value.split(',').next()?.trim().parse().ok())
                });
            if let Some(forwarded) = forwarded {
                return forwarded.to_string();
            }
        }
        peer.map_or_else(|| "local".into(), |ip| ip.to_string())
    }
}

pub async fn rate_limit(
    State(limiter): State<Arc<RateLimiter>>,
    request: Request<Body>,
    next: Next,
) -> Response {
    let path = request.uri().path();
    let (sync, limited) = (
        path.starts_with("/v1/sync/"),
        path.starts_with("/v1/auth/")
            || path.starts_with("/v1/account/")
            || path.starts_with("/v1/sync/"),
    );
    if !limited {
        return next.run(request).await;
    }
    let key = format!(
        "{}:{}",
        if sync { "sync" } else { "auth" },
        limiter.client_key(&request)
    );
    match limiter.check(key, sync) {
        Ok(()) => next.run(request).await,
        Err(retry_after) => {
            let mut response = ApiError::new(
                StatusCode::TOO_MANY_REQUESTS,
                "RATE_LIMITED",
                "Too many requests",
            )
            .into_response();
            if let Ok(value) = HeaderValue::from_str(&retry_after.to_string()) {
                response.headers_mut().insert(RETRY_AFTER, value);
            }
            response
        }
    }
}
