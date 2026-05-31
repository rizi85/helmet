#!/usr/bin/env bash
# Headless wrapper for /monthly-review — invoked by com.helmet.monthly.plist.
# Scheduled: 23:59 on days 28–31 of each month.
# Catch-up-aware: handles two cases:
#   (a) Normal: today is the last day of the month (tomorrow is the 1st).
#   (b) Catch-up: today is the 1st (machine missed last night); reviews prev month.
# All other days: exits silently (plist fires on days 28–31; script guards the rest).
set -euo pipefail

VAULT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# ── Determine target month ────────────────────────────────────────────────────
TODAY_DAY="$(date +%d)"
TOMORROW_DAY="$(date -v+1d +%d)"

if [ "$TOMORROW_DAY" = "01" ]; then
  # Today IS the last day of the month
  HELMET_MONTH="$(date +%Y-%m)"
elif [ "$TODAY_DAY" = "01" ]; then
  # Catch-up: today is the 1st; review yesterday's (last) month
  HELMET_MONTH="$(date -v-1d +%Y-%m)"
else
  # Neither last day nor catch-up day — skip silently
  exit 0
fi
export HELMET_MONTH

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
    "launchd_error" "com.helmet.monthly" "claude" "binary_not_found"
  exit 1
fi

cd "${VAULT_ROOT}"
bash "${VAULT_ROOT}/scripts/log_event.sh" \
  "launchd_start" "com.helmet.monthly" "${HELMET_MONTH}" "started"

"$CLAUDE_BIN" -p "/monthly-review" --output-format text

bash "${VAULT_ROOT}/scripts/log_event.sh" \
  "launchd_done" "com.helmet.monthly" "${HELMET_MONTH}" "ok"
