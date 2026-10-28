//! Application configuration.
//!
//! All environment-specific values are centralized here. The rest of the app receives
//! a fully validated `Settings` object and never reads `std::env` directly.
//!
//! Variables are read from the process environment with the prefix `APP_`:
//!
//! - `APP_NAME=templatenextjs_rustserver`
//! - `APP_SERVER_HOST=127.0.0.1`
//! - `APP_SERVER_PORT=5790`
//!
//! A `.env` file is loaded in `main.rs` before this module is called, so local development
//! can keep values in a file while production uses real environment variables.

use std::env;

/// Default values used when the environment does not provide them.
const DEFAULT_HOST: &str = "127.0.0.1";
const DEFAULT_PORT: u16 = 3000;
const DEFAULT_APP_NAME: &str = "templatenextjs_rustserver";

/// Root configuration object.
#[derive(Debug, Clone)]
pub struct Settings {
    pub app: AppSettings,
    pub server: ServerSettings,
}

#[derive(Debug, Clone)]
pub struct AppSettings {
    pub name: String,
}

#[derive(Debug, Clone)]
pub struct ServerSettings {
    pub host: String,
    pub port: u16,
}

impl Settings {
    /// Build configuration from defaults and environment variables.
    pub fn new() -> Self {
        Self {
            app: AppSettings {
                name: env::var("APP_NAME").unwrap_or_else(|_| DEFAULT_APP_NAME.to_string()),
            },
            server: ServerSettings {
                host: env::var("APP_SERVER_HOST").unwrap_or_else(|_| DEFAULT_HOST.to_string()),
                port: env::var("APP_SERVER_PORT")
                    .ok()
                    .and_then(|s| s.parse().ok())
                    .unwrap_or(DEFAULT_PORT),
            },
        }
    }

    /// Convenience helper for binding the TCP listener.
    pub fn bind_address(&self) -> String {
        format!("{}:{}", self.server.host, self.server.port)
    }
}

impl Default for Settings {
    fn default() -> Self {
        Self::new()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn one_equals_one() {
        assert_eq!(1, 1);
    }

    #[test]
    fn default_settings_are_valid() {
        let settings = Settings::default();
        assert_eq!(settings.app.name, DEFAULT_APP_NAME);
        assert!(settings.bind_address().contains(':'));
    }
}
