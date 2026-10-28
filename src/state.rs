//! Shared application state.
//!
//! `AppState` is created once at startup and passed to every request handler through
//! Axum's `State` extractor. Use it for things that must outlive a single request:
//! - database connection pools
//! - external HTTP clients
//! - caches
//! - configuration snapshots
//! - feature flags
//!
//! Cloning `AppState` should be cheap; expensive resources should live behind an `Arc`.

use crate::config::Settings;

/// State shared across all requests.
#[derive(Debug, Clone)]
pub struct AppState {
    /// A snapshot of the validated configuration. Handlers can read it but not mutate it.
    pub config: Settings,
}

impl AppState {
    /// Create the initial state from configuration.
    pub fn new(config: Settings) -> Self {
        Self { config }
    }
}
