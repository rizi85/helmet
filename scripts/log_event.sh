#!/usr/bin/env bash
# Shared JSONL event logger. Used by all skills and hooks.
# Usage: log_event.sh <event_type> <actor> <target> <result>
# Writes one JSON line to: logging/<hostname>.jsonl
set -euo pipefail

VAULT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
EVENT_TYPE="${1:?event_type required}"
ACTOR="${2:?actor required}"
TARGET="${3:-}"
RESULT="${4:-ok}"
LOG_DIR="${VAULT_ROOT}/logging"
LOG_FILE="${LOG_DIR}/$(hostname -s).jsonl"

mkdir -p "$LOG_DIR"

jq -cn \
  --arg ts           "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
  --arg schema_version "1" \
  --arg host         "$(hostname -s)" \
  --arg event_type   "$EVENT_TYPE" \
  --arg actor        "$ACTOR" \
  --arg target       "$TARGET" \
  --arg result       "$RESULT" \
  '{ts:$ts, schema_version:$schema_version, host:$host,
    event_type:$event_type, actor:$actor, target:$target, result:$result}' \
  >> "$LOG_FILE"
