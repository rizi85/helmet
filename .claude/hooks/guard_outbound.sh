#!/usr/bin/env bash
# PreToolUse security gate for Helmet.
# Called by Claude Code before every Bash and mcp__ tool invocation.
# Exit 0 = allow | Exit non-zero = deny
# Always logs blocked/confirmed events to logging/security.jsonl with a hash-chain.
set -euo pipefail

VAULT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SECURITY_LOG="${VAULT_ROOT}/logging/security.jsonl"
mkdir -p "$(dirname "$SECURITY_LOG")"

# ── Parse stdin (Claude Code passes tool call JSON here) ──────────────────────

TOOL_JSON="$(cat)"

TOOL_NAME="$(printf '%s' "$TOOL_JSON" \
  | jq -r '.tool_name // .name // .toolName // "unknown"' 2>/dev/null \
  || echo "unknown")"

BASH_CMD="$(printf '%s' "$TOOL_JSON" \
  | jq -r '.tool_input.command // .input.command // ""' 2>/dev/null \
  || echo "")"

# ── Blocked pattern detection ─────────────────────────────────────────────────

IS_BLOCKED=0
BLOCK_REASON=""

# 1. MCP connector tool names — send / post / delete / write / push
TOOL_LOWER="$(printf '%s' "$TOOL_NAME" | tr '[:upper:]' '[:lower:]')"
case "$TOOL_LOWER" in
  *send*|*post*|*publish*|*email*|*message*|*reply*|*forward*)
    IS_BLOCKED=1; BLOCK_REASON="connector-outbound: ${TOOL_NAME}" ;;
  *delete*|*remove*|*destroy*|*trash*)
    IS_BLOCKED=1; BLOCK_REASON="connector-destructive: ${TOOL_NAME}" ;;
  mcp__*push*|mcp__*write*|mcp__*create*|mcp__*update*|mcp__*patch*)
    IS_BLOCKED=1; BLOCK_REASON="connector-write: ${TOOL_NAME}" ;;
esac

# 2. Bash command — network egress
if [ "$IS_BLOCKED" -eq 0 ] && [ -n "$BASH_CMD" ]; then
  if printf '%s' "$BASH_CMD" | grep -qiE \
      '(^|[[:space:]];|&&|\|)(curl|wget|ncat|nc[[:space:]]|ssh[[:space:]]|scp[[:space:]]|rsync[[:space:]]|mail[[:space:]]|sendmail|mutt)([[:space:]]|$)'; then
    IS_BLOCKED=1
    BLOCK_REASON="network-egress in bash command"
  fi
fi

# 3. Bash command — git push
if [ "$IS_BLOCKED" -eq 0 ] && [ -n "$BASH_CMD" ]; then
  if printf '%s' "$BASH_CMD" | grep -qE 'git[[:space:]]+push'; then
    IS_BLOCKED=1; BLOCK_REASON="git push blocked"
  fi
fi

# 4. Bash command — recursive destructive rm
if [ "$IS_BLOCKED" -eq 0 ] && [ -n "$BASH_CMD" ]; then
  if printf '%s' "$BASH_CMD" | grep -qE '(^|[[:space:]])rm[[:space:]]+-[rRfF]*[rR][fF]?[rRfF]*[[:space:]]'; then
    IS_BLOCKED=1; BLOCK_REASON="destructive rm detected"
  fi
fi

# 5. Bash command — macOS AppleScript / URL send
if [ "$IS_BLOCKED" -eq 0 ] && [ -n "$BASH_CMD" ]; then
  if printf '%s' "$BASH_CMD" | grep -qiE '(osascript.*send|open[[:space:]]+mailto:)'; then
    IS_BLOCKED=1; BLOCK_REASON="macOS send-via-script detected"
  fi
fi

# ── Confirmation token — human must set this explicitly; never in launchd env ─

CONFIRMED=0
[ "${HELMET_ALLOW_OUTBOUND:-0}" = "1" ] && CONFIRMED=1
# Inline token for one-off interactive overrides (never appears in generated scripts)
printf '%s' "$BASH_CMD" | grep -q '# HELMET_CONFIRMED' && CONFIRMED=1

# ── Determine outcome ─────────────────────────────────────────────────────────

if   [ "$IS_BLOCKED" -eq 1 ] && [ "$CONFIRMED" -eq 0 ]; then
  RESULT="DENIED"; EXIT_CODE=1
elif [ "$IS_BLOCKED" -eq 1 ] && [ "$CONFIRMED" -eq 1 ]; then
  RESULT="ALLOWED_CONFIRMED"; EXIT_CODE=0
else
  RESULT="ALLOWED"; EXIT_CODE=0
fi

# ── Write to security log (blocked and confirmed events only) ─────────────────

if [ "$IS_BLOCKED" -eq 1 ]; then
  TS="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  HOST="$(hostname -s)"

  PREV_HASH="genesis"
  if [ -s "$SECURITY_LOG" ]; then
    PREV_HASH="$(tail -1 "$SECURITY_LOG" \
      | /usr/bin/shasum -a 256 | awk '{print $1}')"
  fi

  jq -cn \
    --arg ts             "$TS" \
    --arg schema_version "1" \
    --arg host           "$HOST" \
    --arg event_type     "security_gate" \
    --arg tool           "$TOOL_NAME" \
    --arg result         "$RESULT" \
    --arg reason         "$BLOCK_REASON" \
    --arg prev_hash      "$PREV_HASH" \
    '{ts:$ts, schema_version:$schema_version, host:$host,
      event_type:$event_type, tool:$tool,
      result:$result, reason:$reason, prev_hash:$prev_hash}' \
    >> "$SECURITY_LOG"
fi

# ── Human-readable block message (shown by Claude Code on deny) ───────────────

if [ "$EXIT_CODE" -ne 0 ]; then
  printf '\n╔══ HELMET SECURITY GATE — BLOCKED ══╗\n'
  printf '  Tool   : %s\n' "$TOOL_NAME"
  printf '  Reason : %s\n' "$BLOCK_REASON"
  printf '  Logged : %s\n' "$SECURITY_LOG"
  printf '\nTo allow outbound for a single interactive action:\n'
  printf '  export HELMET_ALLOW_OUTBOUND=1   # in your shell, before running Claude Code\n'
  printf '  Or add "# HELMET_CONFIRMED" in the specific bash command.\n'
  printf '\nAutomated launchd jobs never carry this token — outbound is permanently\n'
  printf 'blocked in headless mode. This is intentional.\n'
fi

exit "$EXIT_CODE"
