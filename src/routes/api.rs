//! API v1 routes.
//!
//! This router is mounted at `/api/v1`. Add new resource groups here as nested routers.
//! Keeping each resource in its own module (`users`, `orders`, etc.) prevents this file
//! from becoming a giant list of handlers.

use axum::{Router, routing::get};

use crate::{
    handlers::user::{create_user, get_user, list_users},
    state::AppState,
};

/// Router for the `/api/v1` namespace.
pub fn router() -> Router<AppState> {
    Router::new()
        .route("/users", get(list_users).post(create_user))
        .route("/users/{id}", get(get_user))
}
