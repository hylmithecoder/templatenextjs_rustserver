//! Build script: tracks the exported webui so it is re-embedded when rebuilt, and
//! refuses to produce a release binary without it.

use std::path::Path;

fn main() {
    println!("cargo:rerun-if-changed=webui/out");

    let index = Path::new("webui/out/index.html");
    if !index.exists() {
        if std::env::var("PROFILE").as_deref() == Ok("release") {
            panic!(
                "webui/out/index.html not found: run `make webui-build` (or `make release`) first"
            );
        }
        println!("cargo:warning=webui/out/index.html not found; the dashboard UI will be empty");
    }
}
