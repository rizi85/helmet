#!/usr/bin/env bash
# Headless wrapper for /daily-note — invoked by com.helmet.daily.plist at 06:00.
# Catch-up-aware: creates today's note regardless of when launchd actually fires.
set -euo pipefail

VAULT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# ── Locate claude binary ───────────────────────────────────────────────────────
# HELMET_CLAUDE_BIN is injected by the plist via EnvironmentVariables.
# Fall back through well-known install locations if not set.
CLAUDE_BIN="${HELMET_CLAUDE_BIN:-}"
if [ -z "$CLAUDE_BIN" ] || [ ! -x "$CLAUDE_BIN" ]; then
  for candidate in \
    "${HOME}/.local/bin/claude" \
    "/opt/homebrew/bin/claude" \
    "/usr/local/bin/claude"; do
    [ -x "$candidate" ] && { CLAUDE_BIN="$candidate"; break; }
  done
fi
if [ -z "$CLAUDE_BIN" ]; then
  CLAUDE_BIN="$(command -v claude 2>/dev/null || true)"
fi
if [ -z "$CLAUDE_BIN" ] || [ ! -x "$CLAUDE_BIN" ]; then
  echo "ERROR: claude binary not found" >&2
  bash "${VAULT_ROOT}/scripts/log_event.sh" \
    "launchd_error" "com.helmet.daily" "claude" "binary_not_found"
  exit 1
fi

cd "${VAULT_ROOT}"
bash "${VAULT_ROOT}/scripts/log_event.sh" \
  "launchd_start" "com.helmet.daily" "$(date +%Y-%m-%d)" "started"

"$CLAUDE_BIN" -p "/daily-note" --output-format text

bash "${VAULT_ROOT}/scripts/log_event.sh" \
  "launchd_done" "com.helmet.daily" "$(date +%Y-%m-%d)" "ok"
