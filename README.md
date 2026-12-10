# Next.js + Rust (Axum / Tokio) Project Template

A clean, production-ready full-stack project template combining a **Next.js (`webui/`)** frontend with a **Rust Axum (`src/`)** backend compiled into a single standalone static musl binary.

- **[Axum](https://docs.rs/axum)** – ergonomic HTTP framework built on Tower.
- **[Tokio](https://docs.rs/tokio)** – async runtime.
- **[Tower HTTP](https://docs.rs/tower-http)** – reusable middleware (logging, timeouts, CORS).
- **[rust-embed](https://docs.rs/rust-embed)** – embeds `webui/out` static assets at compile time.
- **[Next.js 16 (Turbopack)](https://nextjs.org)** – static SPA export (`output: "export"`).

---

## Quick Start

### Development Mode (Single Port `3000`)
Runs the Axum backend (`:5790`) and Next.js dev server (`:3000`) concurrently with automatic `/api/*` and `/health/*` rewrites:
```bash
make run
```
Open [http://localhost:3000](http://localhost:3000) in your browser.

### Running Tests
Compiles the Next.js WebUI and runs the Rust unit & integration test suite (using `ServiceExt::oneshot`):
```bash
make test
```

### Static Musl Release Build
Compiles the Next.js WebUI and statically links a standalone binary for Linux `x86_64-unknown-linux-musl`:
```bash
make release
make strip
```
Output: `/tmp/templatenextjs_rustserver/x86_64-unknown-linux-musl/release/templatenextjs_rustserver`

---

## Starting a New Project (`make rename`)

Rename the template to your project — package, Rust crate, and binary names are rewritten automatically (the current name is read from `Cargo.toml`, so it can be re-run):

```bash
make rename NAME=my-project
# Cargo package & binary: my-project | Rust crate ([lib].name + `use my_project::…`): my_project
# Also updates: src/config.rs DEFAULT_APP_NAME, Makefile BIN_NAME + CARGO_TARGET_DIR,
# .env.example APP_NAME, webui/package.json ("my-project-webui"), and this README.

make rename NAME=my-project DRY_RUN=1   # preview only, changes nothing
make rename NAME=my-project DIR=1       # also rename the containing folder
make test-rename                        # sandbox-test the rename script
```

Underscore names work too (`NAME=my_project` → package `my_project`, crate `my_project`). Names starting with a digit, containing spaces, or colliding with a Rust keyword (`type`, `crate`, …) are rejected.

---

## Configuration (`.env`)

Configuration is centralized in `src/config.rs` and loaded from `.env` at startup:

| Variable | Default | Description |
|---|---|---|
| `APP_NAME` | `templatenextjs_rustserver` | Application name used in logs |
| `APP_SERVER_HOST` | `127.0.0.1` | Bind host |
| `APP_SERVER_PORT` | `3000` (`5790` in `make run`) | Bind port |
| `RUST_LOG` | `info,tower_http=debug` | Logging filter |

---

## Project Layout

```text
├── AGENTS.md                # LLM agent rules for this repository
├── AGENT.md                 # LLM agent rules alias
├── Cargo.toml               # Rust dependencies & package manifest
├── build.rs                 # Ensures webui/out is tracked and present for release builds
├── Makefile                 # Unified build, dev, test, check, fmt, strip targets
├── shell.nix                # NixOS development shell
├── src/
│   ├── main.rs              # Entry point: tracing + config + server
│   ├── lib.rs               # Module declarations for library/binary split
│   ├── config.rs            # Environment-based configuration
│   ├── error.rs             # Central `AppError` type with JSON responses
│   ├── state.rs             # Shared application state (`AppState`)
│   ├── server.rs            # TCP listener + graceful shutdown
│   ├── middleware.rs        # Reusable middleware (`x-request-id`)
│   ├── response.rs          # Generic `ApiResponse<T>` JSON response envelopes
│   ├── utils/
│   │   ├── mod.rs
│   │   └── debugger.rs      # Colored console logging macros
│   ├── routes/
│   │   ├── mod.rs           # Root router + global middleware
│   │   ├── health.rs        # `/health` & `/health/ready` routes
│   │   ├── api.rs           # `/api/v1` route namespace
│   │   └── webui.rs         # `rust-embed` static asset & SPA fallback handler
│   ├── handlers/
│   │   ├── mod.rs
│   │   ├── health.rs
│   │   └── user.rs
│   └── models/
│       ├── mod.rs
│       └── user.rs
├── tests/
│   └── integration_test.rs  # Integration tests using `ServiceExt::oneshot`
└── webui/                   # Next.js 16 frontend (`output: "export"`)
```
