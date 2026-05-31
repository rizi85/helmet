#!/usr/bin/env bash
# Rotate Helmet event logs when they exceed size or age thresholds.
# Archives to logging/archive/<name>-YYYY-MM.jsonl.gz
# Security log: rotated but never discarded; hash-chain is preserved across rotations
# via a "log_rotation" sentinel entry in the new file.
# Idempotent: safe to run at any time (no-op if thresholds not met).
set -euo pipefail

VAULT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOG_DIR="${VAULT_ROOT}/logging"
ARCHIVE_DIR="${LOG_DIR}/archive"

MAX_SIZE_BYTES="${HELMET_LOG_MAX_BYTES:-$((10 * 1024 * 1024))}"  # 10 MB default
MAX_AGE_DAYS="${HELMET_LOG_MAX_DAYS:-90}"

mkdir -p "$ARCHIVE_DIR"

# ── Helper: file size in bytes (macOS) ────────────────────────────────────────

file_size() { stat -f%z "$1" 2>/dev/null || echo 0; }

# ── Helper: age of oldest entry in a JSONL file (days) ───────────────────────

log_age_days() {
  local f="$1"
  local oldest_ts
  oldest_ts="$(head -1 "$f" | jq -r '.ts // empty' 2>/dev/null || true)"
  [ -z "$oldest_ts" ] && { echo 0; return; }
  local oldest_epoch now_epoch
  oldest_epoch="$(date -j -f '%Y-%m-%dT%H:%M:%SZ' "$oldest_ts" +%s 2>/dev/null \
    || python3 -c "import datetime; print(int(datetime.datetime.fromisoformat('${oldest_ts%Z}').timestamp()))" 2>/dev/null \
    || echo 0)"
  now_epoch="$(date +%s)"
  echo $(( (now_epoch - oldest_epoch) / 86400 ))
}

# ── Helper: rotate one log file ───────────────────────────────────────────────

rotate_log() {
  local log_file="$1"
  local is_security="${2:-0}"
  local basename stamp archive

  basename="$(basename "$log_file" .jsonl)"
  stamp="$(date +%Y-%m)"
  archive="${ARCHIVE_DIR}/${basename}-${stamp}.jsonl.gz"

  # Avoid clobbering an existing archive from the same month (append index)
  local idx=1
  while [ -f "$archive" ]; do
    archive="${ARCHIVE_DIR}/${basename}-${stamp}-${idx}.jsonl.gz"
    idx=$(( idx + 1 ))
  done

  echo "  rotating: $(basename "$log_file") → $(basename "$archive")"

  if [ "$is_security" -eq 1 ]; then
    # For the security log:
    # 1. Capture the hash of the last line (for chain continuity)
    # 2. Archive the full file
    # 3. Write a "log_rotation" sentinel as the first entry in the new file
    local last_line last_hash
    last_line="$(tail -1 "$log_file")"
    last_hash="$(printf '%s' "$last_line" | /usr/bin/shasum -a 256 | awk '{print $1}')"

    gzip -c "$log_file" > "$archive"

    local sentinel
    sentinel="$(jq -cn \
      --arg ts             "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
      --arg schema_version "1" \
      --arg host           "$(hostname -s)" \
      --arg event_type     "log_rotation" \
      --arg archive        "$(basename "$archive")" \
      --arg result         "rotated" \
      --arg prev_hash      "$last_hash" \
      '{ts:$ts, schema_version:$schema_version, host:$host,
        event_type:$event_type, archive:$archive, result:$result,
        prev_hash:$prev_hash}')"

    printf '%s\n' "$sentinel" > "$log_file"
    echo "    security chain preserved: prev_hash=${last_hash:0:12}…"

  else
    gzip -c "$log_file" > "$archive"
    # Truncate the active log (keep the file, clear content)
    > "$log_file"
  fi

  bash "${VAULT_ROOT}/scripts/log_event.sh" \
    "log_rotated" "scripts/log_rotate.sh" "$(basename "$log_file")" "ok"
}

# ── Main loop ─────────────────────────────────────────────────────────────────

rotated=0

for log_file in "${LOG_DIR}"/*.jsonl; do
  [ -f "$log_file" ] || continue
  [ -s "$log_file" ] || continue  # skip empty files

  size="$(file_size "$log_file")"
  age="$(log_age_days "$log_file")"
  is_sec=0
  [[ "$(basename "$log_file")" == "security.jsonl" ]] && is_sec=1

  if [ "$size" -gt "$MAX_SIZE_BYTES" ]; then
    echo "$(basename "$log_file"): ${size} bytes > limit (${MAX_SIZE_BYTES}) — rotating"
    rotate_log "$log_file" "$is_sec"
    rotated=$(( rotated + 1 ))
  elif [ "$age" -gt "$MAX_AGE_DAYS" ]; then
    echo "$(basename "$log_file"): ${age} days old > limit (${MAX_AGE_DAYS}) — rotating"
    rotate_log "$log_file" "$is_sec"
    rotated=$(( rotated + 1 ))
  else
    echo "$(basename "$log_file"): ${size} bytes, ${age} days — OK"
  fi
done

echo ""
if [ "$rotated" -eq 0 ]; then
  echo "No rotation needed."
else
  echo "${rotated} file(s) rotated → ${ARCHIVE_DIR}"
fi
