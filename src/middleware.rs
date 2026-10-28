//! Reusable middleware.
//!
//! Middleware in Axum is implemented as Tower layers or `from_fn` functions. This module
//! contains examples that are useful for most APIs. Add more middleware here rather than
//! inlining layers inside `routes/mod.rs` so that the router stays readable.

use axum::{
    body::Body,
    extract::Request,
    http::{HeaderName, header::HeaderValue},
    middleware::Next,
    response::Response,
};
use uuid::Uuid;

/// Header used to expose the per-request correlation id to clients.
const REQUEST_ID_HEADER: &str = "x-request-id";

/// Attach a unique request id to every incoming request.
///
/// The id is stored as a response header so clients can quote it in support tickets.
/// A real project may also attach it to the `tracing` span so all logs for one request
/// share the same id.
pub async fn request_id(req: Request<Body>, next: Next) -> Response {
    let request_id = req
        .headers()
        .get(REQUEST_ID_HEADER)
        .and_then(|value| value.to_str().ok())
        .map(|s| s.to_string())
        .unwrap_or_else(|| Uuid::new_v4().to_string());

    let mut response = next.run(req).await;

    if let Ok(value) = HeaderValue::from_str(&request_id) {
        response
            .headers_mut()
            .insert(HeaderName::from_static(REQUEST_ID_HEADER), value);
    }

    response
}
