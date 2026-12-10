# Next.js + Rust Server Template - build helpers
BIN_NAME          := templatenextjs_rustserver
CARGO_TARGET_DIR  ?= /tmp/templatenextjs_rustserver
RUST_TARGET       ?= x86_64-unknown-linux-musl
RELEASE_BIN       := $(CARGO_TARGET_DIR)/$(RUST_TARGET)/release/$(BIN_NAME)
WEBUI_DIR         := webui
CARGO             ?= cargo

# NixOS: system cargo and rustc may come from different packages (cargo 1.95 from
# nixpkgs vs rustc 1.97 from rustup), causing --check-cfg / --diagnostic-width
# errors. When not already inside nix-shell, wrap cargo through nix-shell to
# guarantee a matched toolchain pair.
RUN_CARGO = $(if $(IN_NIX_SHELL),CARGO_TARGET_DIR=$(CARGO_TARGET_DIR) $(CARGO) $(1),nix-shell --run "CARGO_TARGET_DIR=$(CARGO_TARGET_DIR) $(CARGO) $(1)")

RUSTUP_TOOLCHAIN  ?= stable
export RUSTUP_TOOLCHAIN

.DEFAULT_GOAL := build
.PHONY: build release webui-build run strip clean check fmt test rename test-rename help

## build: compile webui and optimized static release binary
build: release

## webui-build: compile Next.js webui
webui-build:
	cd $(WEBUI_DIR) && if command -v bun >/dev/null 2>&1; then bun run build; else nix-shell -p bun --run "bun run build"; fi

## release: build webui then compile static musl release binary
release: webui-build
	@if [ -n "$(RUST_TARGET)" ]; then \
		if command -v rustup >/dev/null 2>&1; then \
			RUSTUP_BIN="$$(dirname "$$(rustup which cargo 2>/dev/null)" 2>/dev/null)"; \
			if [ -n "$$RUSTUP_BIN" ]; then export PATH="$$RUSTUP_BIN:$$PATH"; fi; \
		fi; \
		if command -v x86_64-unknown-linux-musl-gcc >/dev/null 2>&1 || command -v musl-gcc >/dev/null 2>&1; then \
			MUSL_CC=$${CC_x86_64_unknown_linux_musl:-$$(command -v x86_64-unknown-linux-musl-gcc 2>/dev/null || command -v musl-gcc 2>/dev/null)}; \
			CARGO_TARGET_X86_64_UNKNOWN_LINUX_MUSL_LINKER="$$MUSL_CC" CARGO_TARGET_DIR=$(CARGO_TARGET_DIR) $(CARGO) build --release --target $(RUST_TARGET); \
		else \
			nix-shell -p pkgsMusl.stdenv.cc rustup --run "CARGO_TARGET_X86_64_UNKNOWN_LINUX_MUSL_LINKER=x86_64-unknown-linux-musl-gcc CARGO_TARGET_DIR=$(CARGO_TARGET_DIR) $(CARGO) build --release --target $(RUST_TARGET)"; \
		fi \
	else \
		CARGO_TARGET_DIR=$(CARGO_TARGET_DIR) $(CARGO) build --release; \
	fi
	@echo "Static release binary -> $(RELEASE_BIN)"

## run: run Next.js webui and Axum backend concurrently in dev mode on port 3000
run:
	@bash -c 'trap "kill 0" EXIT INT TERM; \
		(if [ -n "$$IN_NIX_SHELL" ]; then APP_SERVER_PORT=5790 CARGO_TARGET_DIR=$(CARGO_TARGET_DIR) cargo run; else nix-shell --run "APP_SERVER_PORT=5790 CARGO_TARGET_DIR=$(CARGO_TARGET_DIR) cargo run"; fi) & \
		(cd $(WEBUI_DIR) && if command -v bun >/dev/null 2>&1; then PORT=3000 bun run dev; else nix-shell -p bun --run "PORT=3000 bun run dev"; fi) & \
		wait'

## strip: build release and strip symbols
strip: release
	strip -s $(RELEASE_BIN)
	@echo "Stripped -> $(RELEASE_BIN)"
	@ls -lh $(RELEASE_BIN) | awk '{print "size:", $$5}'

## check: type-check without producing a binary
check:
	@$(call RUN_CARGO,check)

## fmt: format the source tree
fmt:
	@$(call RUN_CARGO,fmt)

## test: run the Rust test suite
test: webui-build
	@$(call RUN_CARGO,test)

## rename: rename package/crate/binary to a new project (make rename NAME=my-project [DIR=1] [DRY_RUN=1])
rename:
	@bash scripts/rename.sh "$(if $(NAME),$(NAME),$(PROJECT))" $(if $(filter 1,$(DIR) $(RENAME_DIR)),--dir,) $(if $(filter 1,$(DRY_RUN)),--dry-run,) $(if $(filter 1,$(SKIP_CARGO)),--skip-cargo,)

## test-rename: sandbox-test the rename script (make rename)
test-rename:
	@bash tests/rename_test.sh

## clean: remove cargo build artifacts
clean:
	rm -rf $(CARGO_TARGET_DIR) webui/.next webui/out webui/dist

## help: list available targets
help:
	@grep -E '^## ' $(MAKEFILE_LIST) | sed 's/^## /  /'
