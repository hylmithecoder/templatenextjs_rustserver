#!/usr/bin/env bash
# Test for scripts/rename.sh (`make rename`).
#
# Copies a minimal-but-compilable skeleton of this template into a temp
# sandbox, runs the rename script there, and asserts that the Cargo package
# name, the Rust crate ([lib].name + every `use <crate>::`), the binary name,
# and all template references (Makefile, .env.example, config, README,
# webui/package.json) follow the new name. Also covers: renaming twice,
# invalid names, --dry-run changing nothing, and --dir moving the folder.
#
# Usage: make test-rename
#        RENAME_TEST_CARGO=1 make test-rename   # also `cargo check` the renamed copy

set -euo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

fail() { echo "FAIL: $*" >&2; exit 1; }

assert_contains() { # file needle
    grep -Fq -- "$2" "$1" || fail "expected '$2' in $1, got:"$'\n'"$(cat "$1")"
}
assert_not_contains() { # file needle
    if grep -Fq -- "$2" "$1"; then fail "did not expect '$2' in $1"; fi
}

make_skeleton() { # dest
    local dest="$1"
    mkdir -p "$dest/src" "$dest/tests" "$dest/webui/out" "$dest/scripts"
    cp "$ROOT/Cargo.toml" "$ROOT/Makefile" "$ROOT/.env.example" "$ROOT/README.md" "$ROOT/build.rs" "$dest/"
    cp -R "$ROOT/src/." "$dest/src/"
    cp -R "$ROOT/tests/." "$dest/tests/"
    rm -f "$dest/tests/rename_test.sh"
    cp "$ROOT/webui/package.json" "$dest/webui/"
    cp "$ROOT/webui/public/next.svg" "$dest/webui/out/next.svg"
    printf '<html><body>stub</body></html>' > "$dest/webui/out/index.html"
    cp "$ROOT/scripts/rename.sh" "$dest/scripts/"
    chmod +x "$dest/scripts/rename.sh"
}

OLD_PKG="$(awk '/^\[package\]/{p=1;next} /^\[/{p=0} p && /^name[ \t]*=/{sub(/^name[ \t]*=[ \t]*"/,""); sub(/".*/,""); print; exit}' "$ROOT/Cargo.toml")"
[ -n "$OLD_PKG" ] || fail "could not read current package name"
echo "current template name: $OLD_PKG"

# --- 1. hyphenated rename -----------------------------------------------------
SBX="$TMP/proj1"
make_skeleton "$SBX"
(cd "$SBX" && bash scripts/rename.sh my-cool-app --skip-cargo >/dev/null)

assert_contains "$SBX/Cargo.toml"      'name = "my-cool-app"'
assert_contains "$SBX/Cargo.toml"      'name = "my_cool_app"'
# exactly one crate-form name ([lib]); package + bin use the hyphenated form
[ "$(grep -c 'name = "my_cool_app"' "$SBX/Cargo.toml")" = "1" ] \
    || fail "expected exactly one lib/crate name in Cargo.toml"
[ "$(grep -c 'name = "my-cool-app"' "$SBX/Cargo.toml")" = "2" ] \
    || fail "expected package+bin names in Cargo.toml"
assert_contains "$SBX/src/main.rs"     'use my_cool_app::config::Settings;'
assert_contains "$SBX/src/main.rs"     'use my_cool_app::server;'
assert_contains "$SBX/tests/integration_test.rs" 'use my_cool_app::{config::Settings'
assert_contains "$SBX/src/config.rs"   'const DEFAULT_APP_NAME: &str = "my-cool-app";'
assert_contains "$SBX/Makefile"        'BIN_NAME          := my-cool-app'
assert_contains "$SBX/Makefile"        'CARGO_TARGET_DIR  ?= /tmp/my-cool-app'
assert_contains "$SBX/.env.example"    'APP_NAME=my-cool-app'
assert_contains "$SBX/README.md"       '/tmp/my-cool-app/x86_64-unknown-linux-musl/release/my-cool-app'
assert_contains "$SBX/webui/package.json" '"name": "my-cool-app-webui"'
for f in "$SBX/Cargo.toml" "$SBX/src/main.rs" "$SBX/src/config.rs" \
         "$SBX/tests/integration_test.rs" "$SBX/Makefile" "$SBX/.env.example" "$SBX/README.md"; do
    assert_not_contains "$f" "$OLD_PKG"
done
echo "PASS 1: hyphenated rename (package=my-cool-app, crate=my_cool_app)"

# --- 2. rename again (current name is read dynamically) -----------------------
(cd "$SBX" && bash scripts/rename.sh second_project --skip-cargo >/dev/null)
assert_contains "$SBX/Cargo.toml"  'name = "second_project"'
assert_contains "$SBX/src/main.rs" 'use second_project::config::Settings;'
assert_contains "$SBX/Makefile"    'BIN_NAME          := second_project'
assert_not_contains "$SBX/Cargo.toml" 'my-cool-app'
assert_not_contains "$SBX/Cargo.toml" 'my_cool_app'
echo "PASS 2: second rename second_project"

# --- 3. invalid names are rejected and change nothing --------------------------
for bad in "123abc" "my project" "type" "-leading" "trailing-" "a/b" "crate"; do
    if (cd "$SBX" && bash scripts/rename.sh "$bad" --skip-cargo >/dev/null 2>&1); then
        fail "invalid name '$bad' was accepted"
    fi
done
if (cd "$SBX" && env -u NAME -u PROJECT bash scripts/rename.sh --skip-cargo >/dev/null 2>&1); then
    fail "empty name was accepted"
fi
assert_contains "$SBX/Cargo.toml" 'name = "second_project"'
echo "PASS 3: invalid names rejected (123abc, 'my project', type, crate, ...)"

# --- 4. --dry-run changes nothing ----------------------------------------------
make_skeleton "$TMP/proj2"
(cd "$TMP/proj2" && bash scripts/rename.sh dryapp --skip-cargo --dry-run >/dev/null)
assert_contains "$TMP/proj2/Cargo.toml" "name = \"$OLD_PKG\""
assert_not_contains "$TMP/proj2/Cargo.toml" 'dryapp'
echo "PASS 4: --dry-run is a no-op"

# --- 5. --dir moves the folder ---------------------------------------------------
mkdir -p "$TMP/parent/original-proj"
make_skeleton "$TMP/parent/original-proj"
(cd "$TMP/parent/original-proj" && bash scripts/rename.sh movedapp --skip-cargo --dir >/dev/null)
[ -f "$TMP/parent/movedapp/Cargo.toml" ] || fail "--dir did not move folder to \$TMP/parent/movedapp"
[ ! -e "$TMP/parent/original-proj" ] || fail "--dir left the old folder behind"
assert_contains "$TMP/parent/movedapp/Cargo.toml" 'name = "movedapp"'
assert_contains "$TMP/parent/movedapp/src/main.rs" 'use movedapp::server;'
echo "PASS 5: --dir moves folder"

# --- 6. optional: renamed copy actually compiles ---------------------------------
if [ "${RENAME_TEST_CARGO:-0}" = "1" ]; then
    echo "running cargo check on renamed copy ($SBX) ..."
    (cd "$SBX" && cargo check --all-targets >/dev/null 2>&1) \
        || fail "cargo check failed on renamed copy"
    echo "PASS 6: cargo check on renamed copy"
else
    echo "SKIP 6: cargo check on renamed copy (set RENAME_TEST_CARGO=1 to enable)"
fi

echo "ALL RENAME TESTS PASSED"
