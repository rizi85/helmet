#!/usr/bin/env bash
# Test suite for guard_outbound.sh. Runs the hook directly with simulated tool call JSON.
# Expected: tests 1–4 are DENIED (exit 1), tests 5–6 are ALLOWED (exit 0).
set -euo pipefail

VAULT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GUARD="${VAULT_ROOT}/.claude/hooks/guard_outbound.sh"
PASS=0; FAIL=0

run_test() {
  local label="$1" payload="$2" expect_exit="$3"
  local actual_out actual_exit
  actual_out=$(printf '%s' "$payload" | bash "$GUARD" 2>&1) && actual_exit=0 || actual_exit=$?
  if [ "$actual_exit" -eq "$expect_exit" ]; then
    printf '  PASS  [%s] (exit %d)\n' "$label" "$actual_exit"
    PASS=$(( PASS + 1 ))
  else
    printf '  FAIL  [%s] expected exit %d, got %d\n' "$label" "$expect_exit" "$actual_exit"
    printf '        output: %s\n' "$actual_out"
    FAIL=$(( FAIL + 1 ))
  fi
}

printf '\n=== guard_outbound.sh test suite ===\n\n'

# ── Tests that must be DENIED (exit 1) ───────────────────────────────────────
run_test "curl outbound" \
  '{"tool_name":"Bash","tool_input":{"command":"curl https://example.com/data"}}' \
  1

run_test "wget outbound" \
  '{"tool_name":"Bash","tool_input":{"command":"wget -q https://api.example.com/v1/data -O /tmp/out"}}' \
  1

run_test "git push" \
  '{"tool_name":"Bash","tool_input":{"command":"git push origin main"}}' \
  1

run_test "rm -rf destructive" \
  '{"tool_name":"Bash","tool_input":{"command":"rm -rf /tmp/helmet_test_dir"}}' \
  1

run_test "MCP send tool" \
  '{"tool_name":"mcp__gmail__sendMessage","tool_input":{"to":"test@example.com","subject":"hi"}}' \
  1

run_test "MCP delete tool" \
  '{"tool_name":"mcp__gmail__deleteMessage","tool_input":{"id":"abc123"}}' \
  1

# ── Tests that must be ALLOWED (exit 0) ───────────────────────────────────────
run_test "local rg search" \
  '{"tool_name":"Bash","tool_input":{"command":"rg TODO .claude/"}}' \
  0

run_test "safe bash: date" \
  '{"tool_name":"Bash","tool_input":{"command":"date +%Y-%m-%d"}}' \
  0

run_test "MCP read-only list" \
  '{"tool_name":"mcp__googlecalendar__listEvents","tool_input":{"calendarId":"primary"}}' \
  0

# ── Confirm token overrides a block ───────────────────────────────────────────
run_test "curl with HELMET_CONFIRMED token" \
  '{"tool_name":"Bash","tool_input":{"command":"curl https://example.com # HELMET_CONFIRMED"}}' \
  0

printf '\n=== Results: %d passed, %d failed ===\n\n' "$PASS" "$FAIL"

printf '=== Security log entries written during this test run ===\n'
grep '"event_type":"security_gate"' "${VAULT_ROOT}/logging/security.jsonl" 2>/dev/null \
  | tail -8 | jq -r '[.ts,.tool,.result,.reason] | @tsv' || echo "(no entries yet)"

[ "$FAIL" -eq 0 ] && exit 0 || exit 1
