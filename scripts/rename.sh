#!/usr/bin/env bash
# Rename this template to a new project.
#
#   make rename NAME=my-project            (or scripts/rename.sh my-project)
#   make rename NAME=my-project DRY_RUN=1  preview only, changes nothing
#   make rename NAME=my-project DIR=1      also rename the containing folder
#
# What changes (current name is read from Cargo.toml, never hard-coded, so
# this can be re-run to rename an already-renamed project):
#   Cargo.toml          [package].name, [lib].name (crate), [[bin]].name (binary)
#   src/**/*.rs, tests/**/*.rs   `use <crate>::...` imports
#   src/config.rs       DEFAULT_APP_NAME
#   Makefile            BIN_NAME, CARGO_TARGET_DIR (/tmp/<name>)
#   .env.example        APP_NAME=
#   README.md           release output path + APP_NAME default
#   webui/package.json  "name": "<name>-webui"
# Cargo.lock is not edited by hand; `cargo update -w` refreshes it (best-effort).
#
# Naming: input is lower-cased. Package/binary keep hyphens (my-cool-app),
# the Rust crate replaces `-` with `_` (my_cool_app).

set -euo pipefail

usage() {
    cat >&2 <<'EOF'
Usage:
  make rename NAME=my-project [DIR=1] [DRY_RUN=1] [SKIP_CARGO=1]
  scripts/rename.sh <new-name> [--name=<new-name>] [--dir] [--dry-run] [--skip-cargo]

Examples:
  make rename NAME=my-cool-app
  make rename NAME=my-cool-app DRY_RUN=1
  make rename NAME=my-cool-app DIR=1

Rules: starts with a letter, then letters/digits/-/_ (no spaces, no trailing
- or _), and must not be a Rust keyword (type, crate, self, ...).
EOF
}

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd -- "$SCRIPT_DIR/.." && pwd)"
cd "$ROOT"

NEW_NAME_INPUT=""
DRY_RUN="${DRY_RUN:-0}"
RENAME_DIR="${RENAME_DIR:-${DIR:-0}}"
SKIP_CARGO="${SKIP_CARGO:-0}"

for arg in "$@"; do
    case "$arg" in
        --dry-run) DRY_RUN=1 ;;
        --dir) RENAME_DIR=1 ;;
        --skip-cargo) SKIP_CARGO=1 ;;
        --name=*) NEW_NAME_INPUT="${arg#--name=}" ;;
        -h|--help) usage; exit 0 ;;
        -*)
            echo "error: unknown option '$arg'" >&2
            usage
            exit 2
            ;;
        *)
            if [ -n "$NEW_NAME_INPUT" ]; then
                echo "error: unexpected extra argument '$arg'" >&2
                exit 2
            fi
            NEW_NAME_INPUT="$arg"
            ;;
    esac
done
NEW_NAME_INPUT="${NEW_NAME_INPUT:-${NAME:-${PROJECT:-}}}"

if [ -z "$NEW_NAME_INPUT" ]; then
    echo "error: no new project name given" >&2
    usage
    exit 2
fi

# --- normalize + validate ---------------------------------------------------
NEW_PKG="$(printf '%s' "$NEW_NAME_INPUT" | tr '[:upper:]' '[:lower:]')"
NEW_CRATE="${NEW_PKG//-/_}"

if ! printf '%s' "$NEW_PKG" | grep -Eq '^[a-z][a-z0-9]*([_-][a-z0-9]+)*$'; then
    echo "error: invalid project name '$NEW_NAME_INPUT'" >&2
    echo "       use a letter, then letters/digits/-/_, e.g. my-project or my_project" >&2
    exit 2
fi
if [ "${#NEW_PKG}" -gt 64 ]; then
    echo "error: project name is longer than 64 characters" >&2
    exit 2
fi
case "$NEW_CRATE" in
    as|break|const|continue|crate|else|enum|extern|false|fn|for|if|impl|in|let|loop|match|mod|move|mut|pub|ref|return|self|Self|static|struct|super|trait|true|type|unsafe|use|where|while|async|await|dyn|abstract|become|box|do|final|macro|override|priv|typeof|unsized|virtual|yield|try|union)
        echo "error: '$NEW_CRATE' is a Rust keyword and cannot be a crate name" >&2
        exit 2
        ;;
esac

# --- current name (from Cargo.toml [package].name) --------------------------
OLD_PKG="$(awk '
    /^\[package\]/ { inpkg=1; next }
    /^\[/         { inpkg=0 }
    inpkg && /^name[ \t]*=/ {
        sub(/^name[ \t]*=[ \t]*"/, "")
        sub(/".*/, "")
        print
        exit
    }' Cargo.toml)"
if [ -z "$OLD_PKG" ]; then
    echo "error: could not read [package].name from Cargo.toml" >&2
    exit 1
fi
OLD_CRATE="${OLD_PKG//-/_}"

if [ "$OLD_PKG" = "$NEW_PKG" ]; then
    echo "already named '$OLD_PKG' (crate '$OLD_CRATE'), nothing to do"
    exit 0
fi

# --- collect files to rewrite ----------------------------------------------
declare -a FILES=()
add_file() { [ -f "$1" ] && FILES+=("$1"); }
add_file Cargo.toml
add_file Makefile
add_file .env.example
add_file README.md
add_file webui/package.json
while IFS= read -r f; do
    [ -n "$f" ] && FILES+=("$f")
done < <(grep -rlI --include='*.rs' -e "$OLD_CRATE" -e "$OLD_PKG" src tests 2>/dev/null || true)
# de-duplicate, keep order stable enough for display
mapfile -t FILES < <(printf '%s\n' "${FILES[@]}" | awk '!seen[$0]++')

echo "rename: $OLD_PKG (crate: $OLD_CRATE) -> $NEW_PKG (crate: $NEW_CRATE, binary: $NEW_PKG, webui: $NEW_PKG-webui)"

if [ "$DRY_RUN" = "1" ]; then
    echo "dry-run, would rewrite:"
    printf '  %s\n' "${FILES[@]}"
    [ "$RENAME_DIR" = "1" ] && echo "  would also move folder: $ROOT -> $(dirname "$ROOT")/$NEW_PKG"
    exit 0
fi

# --- rewrite -----------------------------------------------------------------
# Context-aware replacement (package form keeps `-`, crate form uses `_`):
#   Cargo.toml : [package].name + [[bin]].name -> package, [lib].name -> crate
#   *.rs       : `<crate>::` paths -> crate; remaining old-name strings
#                (e.g. DEFAULT_APP_NAME in config.rs) -> package, then any
#                leftover standalone crate mention -> crate
#   other text : old package/crate forms -> package (BIN_NAME, APP_NAME, paths)
replace_in_file() {
    local file="$1" mode="$2"
    local envs="OLD_CRATE=$OLD_CRATE NEW_CRATE=$NEW_CRATE OLD_PKG=$OLD_PKG NEW_PKG=$NEW_PKG"
    case "$mode" in
        cargo)
            env $envs perl -i -pe '
                BEGIN { $s = "" }
                if (/^\[package\]/)    { $s = "pkg" }
                elsif (/^\[lib\]/)    { $s = "lib" }
                elsif (/^\[\[bin\]\]/) { $s = "bin" }
                elsif (/^\[/)         { $s = "" }
                if    ($s eq "pkg") { s/^(\s*name\s*=\s*)"[^"]*"/${1}"$ENV{NEW_PKG}"/ }
                elsif ($s eq "lib") { s/^(\s*name\s*=\s*)"[^"]*"/${1}"$ENV{NEW_CRATE}"/ }
                elsif ($s eq "bin") { s/^(\s*name\s*=\s*)"[^"]*"/${1}"$ENV{NEW_PKG}"/ }
            ' "$file"
            ;;
        rust)
            env $envs perl -i -pe '
                s/\Q$ENV{OLD_CRATE}\E(?=::)/$ENV{NEW_CRATE}/g;
                s/\Q$ENV{OLD_PKG}\E/$ENV{NEW_PKG}/g;
                s/\Q$ENV{OLD_CRATE}\E/$ENV{NEW_CRATE}/g;
            ' "$file"
            ;;
        *)
            env $envs perl -i -pe '
                s/\Q$ENV{OLD_PKG}\E/$ENV{NEW_PKG}/g;
                s/\Q$ENV{OLD_CRATE}\E/$ENV{NEW_PKG}/g;
            ' "$file"
            ;;
    esac
}
for f in "${FILES[@]}"; do
    case "$f" in
        Cargo.toml) replace_in_file "$f" cargo ;;
        *.rs)       replace_in_file "$f" rust ;;
        *)          replace_in_file "$f" text ;;
    esac
    echo "  updated $f"
done

if [ -f webui/package.json ]; then
    NEW_WEBUI_NAME="${NEW_PKG}-webui" \
        perl -i -pe 's/"name"\s*:\s*"[^"]*"/"name": "$ENV{NEW_WEBUI_NAME}"/' webui/package.json
fi

# Verify nothing stale is left in the rewritten files (Cargo.lock excluded:
# cargo rewrites the package entry itself on the next cargo command).
if grep -nI -e "$OLD_CRATE" -e "$OLD_PKG" "${FILES[@]}" >/dev/null 2>&1; then
    echo "error: old name still present after rename:" >&2
    grep -nI -e "$OLD_CRATE" -e "$OLD_PKG" "${FILES[@]}" >&2 || true
    echo "fix manually or restore with: git checkout -- ." >&2
    exit 1
fi

# --- refresh Cargo.lock (best-effort) ----------------------------------------
if [ "$SKIP_CARGO" != "1" ]; then
    if command -v cargo >/dev/null 2>&1; then
        if cargo update -w >/dev/null 2>&1; then
            echo "  Cargo.lock refreshed (cargo update -w)"
        else
            echo "warning: 'cargo update -w' failed; run 'cargo check' once to refresh Cargo.lock" >&2
        fi
    fi
fi

# --- optional: rename the folder itself (last, after all edits) --------------
if [ "$RENAME_DIR" = "1" ]; then
    DEST="$(dirname "$ROOT")/$NEW_PKG"
    if [ "$ROOT" = "/" ] || [ -e "$DEST" ]; then
        echo "error: cannot move project folder, destination already exists: $DEST" >&2
        exit 1
    fi
    mv "$ROOT" "$DEST"
    echo "renamed folder: $ROOT -> $DEST"
    ROOT="$DEST"
fi

echo "done: package=$NEW_PKG crate=$NEW_CRATE bin=$NEW_PKG"
echo "next: make test   (or: cargo check)"
