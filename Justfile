set shell := ["bash", "-euo", "pipefail", "-c"]

# List available recipes
default:
    @just --list

# Install/sync the UV-managed virtualenv (incl. dev dependencies)
uv-sync:
    uv sync --all-groups

# Run the ruff linter
code-lint: uv-sync
    uv run ruff check src tests

# Auto-format the code
code-fmt: uv-sync
    uv run ruff format src tests

# Check formatting without changing files
code-fmt-check: uv-sync
    uv run ruff format --check src tests

# Run the pytest suite
qa-test: uv-sync
    uv run pytest

# Run the bats behavioural tests
qa-test-bats: uv-sync
    bats tests/

# Run the full QA suite: lint, format check, unit tests, bats tests
qa: code-lint code-fmt-check qa-test qa-test-bats

# Show today's forecast (pass extra args after --, e.g. `just yr-today -- --hours 12`)
yr-today *args: uv-sync
    uv run yr today {{ args }}

# Show the 7-day forecast (pass extra args after --, e.g. `just yr-forecast -- --days 3`)
yr-forecast *args: uv-sync
    uv run yr forecast {{ args }}

# `uv tool install`/`uvx --from` below point ~/.local/bin/yr at an isolated
# tool venv instead of this checkout -- run this again afterward to undo that.
# Symlinks ~/.local/bin/yr to this checkout's .venv/bin/yr (idempotent).
yr-deploy-local: uv-sync
    mkdir -p ~/.local/bin
    ln -sf "$(pwd)/.venv/bin/yr" ~/.local/bin/yr

# Extra args go after --, e.g. `just yr-run-from-git-remote -- --hours 12`.
# Runs yr via `uv tool run` (uvx), building a fresh throwaway venv from the GitHub repo's master each time -- no install, no local checkout needed.
yr-run-from-git-remote *args:
    uvx --from git+https://github.com/knowbits/yr-in-the-terminal.git yr {{ args }}

# Overwrites yr-deploy-local's ~/.local/bin/yr symlink (same PATH slot -- only one of them wins); re-run any time to update to the latest master.
# Installs yr on PATH via `uv tool install`, building it from the GitHub repo's master (persists, unlike yr-run-from-git-remote's throwaway venv).
yr-install-from-git-remote *args:
    ./install-from-github.sh {{ args }}

# Same ~/.local/bin/yr slot as the two recipes above -- last one run wins. Extra args are passed to `uv tool install`; `just yr-install-from-local --snapshot` installs a frozen copy instead.
# Installs yr on PATH via `uv tool install`, editable: it runs this checkout's src/ directly, so later edits are live without a re-run.
yr-install-from-local *args:
    ./install-from-local.sh {{ args }}

# Remove the virtualenv and caches
clean:
    rm -rf .venv .pytest_cache .ruff_cache
    find . -type d -name __pycache__ -exec rm -rf {} +

# ============================================================================
# 1-Extract Deterministic Context-Optimization Recipes
# ============================================================================

# Single-file AST structural skeleton (<150 tokens)
[positional-arguments]
dev-code-outline FILE *FLAGS: # Run AST structural skeleton outliner on a source file
    @ai-outline "$@"

# Multi-language structural AST search & pattern query
[positional-arguments]
dev-ast-grep PATTERN *FLAGS: # Run structural AST search across repository
    @ast-grep -p "$@"

# Slices linter / compiler log into a prioritized <500-byte digest
dev-qa-digest LOG="tmp-build-output/qa.log": # Emit grouped linter/compiler digest
    @ai-slicer --tool auto "{{LOG}}"

# Slices test failure log into a <1KB Markdown packet
dev-test-digest LOG="tmp-build-output/test.log": # Emit test failure digest
    @ai-slicer --runner auto "{{LOG}}"

# ============================================================================
# Native ai-tools Recipes (ai-runner / ai-patch / ai-pack / ai-daemon / ai-doctor)
# ============================================================================

# Run a polyglot command through the execution proxy (auto-slices failures)
[positional-arguments]
dev-run *CMD: # ai-runner -- <cmd>
    @ai-runner "$@"

# Re-run the active failing test recorded as the active incident in the runtime dir
dev-retest: # ai-runner --retest
    @ai-runner --retest

# Self-verifying AST symbol replacement (validates before writing; real compiler check where available)
[positional-arguments]
dev-patch TARGET *FLAGS: # ai-patch <file>:<symbol>
    @ai-patch "$@"

# Auto-target and fix the active ai-runner incident
dev-fix-incident: # ai-patch --fix-incident
    @ai-patch --fix-incident

# Assemble multi-symbol context with 1-hop call-tree windowing
[positional-arguments]
dev-pack *TARGETS: # ai-pack <file:symbol> ...
    @ai-pack "$@"

# Manage the resident ai-daemon cache accelerator
dev-daemon ACTION="status": # ai-daemon {start|stop|status|restart} --workspace <repo>
    @ai-daemon {{ACTION}} --workspace .

# Native sub-millisecond workspace health gate
dev-doctor: # ai-doctor (falls back to scripts-AI/ai-workflow-doctor.sh)
    @bash scripts-AI/ai-workflow-doctor.sh

# ── test-after-deps-update ── used by COMMON/scripts/deps-update-all-repos.sh ── DO NOT DELETE ──
# The dependency updater (`deps-update-all-repos.sh --update --test-and-verify`, or the DEV_REPOS
# wrapper script--git--update-outdated-dependencies-in-all-local-repos.sh) runs this recipe in
# every repo it has just updated, to prove the repo still works with the new dependency versions.
# Arguments: one `<ecosystem>:<dir>` per updated part (e.g. `uv:.` `cargo:src-tauri`) so the
# recipe can run only the affected suites; no arguments = this repo's fast suite. Keep it fast
# (minutes, not the full CI); exit non-zero on failure. An empty body is reported by the updater
# as "empty recipe -- nothing tested" -- fill it in once the repo has a fast test gate.
[doc("Fast tests after a dependency update -- run by COMMON/scripts/deps-update-all-repos.sh")]
test-after-deps-update *CHANGED:
    # Minimal: every module still imports against the updated packages (Python's "compile").
    uv run python ../COMMON/scripts/lib/import-all-modules.py yr_in_the_terminal
