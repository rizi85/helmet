#!/usr/bin/env bash
# Helmet log reader — merges per-host JSONL logs, filters, and formats output.
#
# Usage:
#   log_read.sh                       # all events, all hosts, sorted by ts
#   log_read.sh --tail 20             # last N merged events
#   log_read.sh --host <hostname>      # filter by hostname (e.g. $(hostname -s))
#   log_read.sh --type daily_note_created  # filter by event_type
#   log_read.sh --since 2026-05-01    # events at or after this date (UTC)
#   log_read.sh --until 2026-05-31    # events at or before this date (UTC)
#   log_read.sh --security            # show security log only (with chain status)
#   log_read.sh --raw                 # raw JSONL (one object per line, no formatting)
#   log_read.sh --help
#
# Reads: logging/*.jsonl  (excludes logging/archive/)
set -euo pipefail

VAULT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOG_DIR="${VAULT_ROOT}/logging"

# ── Parse arguments ───────────────────────────────────────────────────────────

FILTER_HOST=""
FILTER_TYPE=""
FILTER_SINCE=""
FILTER_UNTIL=""
TAIL_N=""
SECURITY_ONLY=0
RAW=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --host)     FILTER_HOST="$2";   shift 2 ;;
    --type)     FILTER_TYPE="$2";   shift 2 ;;
    --since)    FILTER_SINCE="$2";  shift 2 ;;
    --until)    FILTER_UNTIL="$2";  shift 2 ;;
    --tail)     TAIL_N="$2";        shift 2 ;;
    --security) SECURITY_ONLY=1;    shift   ;;
    --raw)      RAW=1;              shift   ;;
    --help|-h)
      sed -n '2,14p' "${BASH_SOURCE[0]}" | sed 's/^# \?//'
      exit 0
      ;;
    *) echo "Unknown option: $1 (run with --help)" >&2; exit 1 ;;
  esac
done

# ── Collect log files ─────────────────────────────────────────────────────────

LOG_FILES=()
if [ "$SECURITY_ONLY" -eq 1 ]; then
  LOG_FILES=("${LOG_DIR}/security.jsonl")
else
  while IFS= read -r f; do
    LOG_FILES+=("$f")
  done < <(find "${LOG_DIR}" -maxdepth 1 -name '*.jsonl' -type f | sort)
fi

if [ ${#LOG_FILES[@]} -eq 0 ]; then
  echo "No log files found in ${LOG_DIR}" >&2
  exit 0
fi

# ── Build jq filter chain ─────────────────────────────────────────────────────

JQ_FILTER='.'

[ -n "$FILTER_HOST"  ] && JQ_FILTER+=" | select(.host == \"${FILTER_HOST}\")"
[ -n "$FILTER_TYPE"  ] && JQ_FILTER+=" | select(.event_type == \"${FILTER_TYPE}\")"
[ -n "$FILTER_SINCE" ] && JQ_FILTER+=" | select(.ts >= \"${FILTER_SINCE}\")"
[ -n "$FILTER_UNTIL" ] && JQ_FILTER+=" | select(.ts <= \"${FILTER_UNTIL}T23:59:59Z\")"

# ── Merge, sort, filter, output ───────────────────────────────────────────────

MERGED="$(cat "${LOG_FILES[@]}" \
  | jq -c "$JQ_FILTER" 2>/dev/null \
  | jq -s 'sort_by(.ts)[]' -c)"

if [ -z "$MERGED" ]; then
  echo "(no matching log entries)" >&2
  exit 0
fi

# Apply tail
if [ -n "$TAIL_N" ]; then
  MERGED="$(printf '%s\n' "$MERGED" | tail -n "$TAIL_N")"
fi

if [ "$RAW" -eq 1 ]; then
  printf '%s\n' "$MERGED"
  exit 0
fi

# ── Pretty-print ──────────────────────────────────────────────────────────────

if [ "$SECURITY_ONLY" -eq 1 ]; then
  # Security log: show chain status too
  printf '%s\n' "$MERGED" | jq -r '
    [
      .ts,
      (if .result == "DENIED"            then "🔴 DENIED"
       elif .result == "ALLOWED_CONFIRMED" then "🟡 CONFIRMED"
       elif .event_type == "log_rotation"  then "🔄 ROTATED"
       else "✅ " + .result end),
      (.tool // .event_type // "-"),
      (.reason // "-"),
      ("chain:" + (.prev_hash // "?")[0:8])
    ] | @tsv'
else
  printf '%s\n' "$MERGED" | jq -r '
    [.ts, .host, .event_type, .actor, .target, .result] | @tsv'
fi
