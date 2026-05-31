#!/usr/bin/env bash
# Headless wrapper for /weekly-review — invoked by com.helmet.weekly.plist.
# Scheduled: Sunday 23:59.
# Catch-up-aware: if it fires on a non-Sunday (machine was asleep), computes
# the ISO week of the most recent Sunday and passes it as HELMET_WEEK.
set -euo pipefail

VAULT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# ── Locate claude binary ───────────────────────────────────────────────────────
CLAUDE_BIN="${HELMET_CLAUDE_BIN:-}"
if [ -z "$CLAUDE_BIN" ] || [ ! -x "$CLAUDE_BIN" ]; then
  for candidate in \
    "${HOME}/.local/bin/claude" \
    "/opt/homebrew/bin/claude" \
    "/usr/local/bin/claude"; do
    [ -x "$candidate" ] && { CLAUDE_BIN="$candidate"; break; }
  done
fi
[ -z "$CLAUDE_BIN" ] && CLAUDE_BIN="$(command -v claude 2>/dev/null || true)"
if [ -z "$CLAUDE_BIN" ] || [ ! -x "$CLAUDE_BIN" ]; then
  echo "ERROR: claude binary not found" >&2
  bash "${VAULT_ROOT}/scripts/log_event.sh" \
    "launchd_error" "com.helmet.weekly" "claude" "binary_not_found"
  exit 1
fi

# ── Compute target ISO week (catch-up-aware) ───────────────────────────────────
# ISO weekday: 1=Mon … 7=Sun
DOW="$(date +%u)"
if [ "$DOW" = "7" ]; then
  # Today IS Sunday — review this week
  HELMET_WEEK="$(date +%G-%V)"
else
  # Catch-up: go back to the most recent Sunday and use its ISO week
  # On Monday (DOW=1): -1 day; Tuesday (DOW=2): -2 days; …
  HELMET_WEEK="$(date -v "-${DOW}d" +%G-%V)"
fi
export HELMET_WEEK

cd "${VAULT_ROOT}"
bash "${VAULT_ROOT}/scripts/log_event.sh" \
  "launchd_start" "com.helmet.weekly" "${HELMET_WEEK}" "started"

"$CLAUDE_BIN" -p "/weekly-review" --output-format text

bash "${VAULT_ROOT}/scripts/log_event.sh" \
  "launchd_done" "com.helmet.weekly" "${HELMET_WEEK}" "ok"
