#!/usr/bin/env bash
# Helmet system verification script.
# Checks every key invariant: folder contract, skills, hook, secrets, FileVault.
# Idempotent — safe to run at any time.
# Exit 0 if all checks pass (WARNs do not count as failure).
# Exit 1 if any FAIL.
set -euo pipefail

VAULT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PASS=0; FAIL=0; WARN=0

pass() { printf '  ✓  %s\n' "$1";        PASS=$(( PASS + 1 )); }
fail() { printf '  ✗  %s\n' "$1 — $2";   FAIL=$(( FAIL + 1 )); }
warn() { printf '  ⚠  %s\n' "$1 — $2";   WARN=$(( WARN + 1 )); }

cd "${VAULT_ROOT}"
echo "Helmet verify — vault: ${VAULT_ROOT}"
echo "$(date -u '+%Y-%m-%dT%H:%M:%SZ')  host: $(hostname -s)"
echo "────────────────────────────────────────────────────────"

# ── CHECK 1: FileVault ────────────────────────────────────────────────────────
echo ""
echo "[ Security ]"
fv="$(fdesetup status 2>/dev/null || echo 'unknown')"
if [[ "$fv" == *"On"* ]]; then
  pass "FileVault is On"
else
  fail "FileVault" "status: $fv — enable in System Settings → Privacy & Security"
fi

# ── CHECK 2: No evicted iCloud placeholder files ──────────────────────────────
evicted="$(find . -name '*.icloud' -not -path './.git/*' 2>/dev/null | head -5)"
if [ -z "$evicted" ]; then
  pass "No evicted iCloud placeholder files"
else
  fail "Evicted files found" "$(printf '%s' "$evicted" | tr '\n' ' ')"
  echo "     Fix: right-click the vault folder in Finder → Keep Downloaded"
fi

# ── CHECK 3: No token-shaped secrets in .claude/ ─────────────────────────────
echo ""
echo "[ Secrets ]"
secret_hits="$(rg --no-filename -l \
  -e 'sk-[A-Za-z0-9]{20,}' \
  -e 'AKIA[0-9A-Z]{16}' \
  -e 'ghp_[A-Za-z0-9]{36}' \
  -e 'ya29\.[A-Za-z0-9_-]{30,}' \
  -e '"(?:password|api_key|secret|private_key)"\s*:\s*"[^"]{8,}"' \
  .claude/ scripts/ 2>/dev/null || true)"
if [ -z "$secret_hits" ]; then
  pass "No token-shaped strings detected in .claude/ or scripts/"
else
  fail "Potential secrets found" "$(printf '%s' "$secret_hits" | tr '\n' ' ')"
fi

# ── CHECK 4: settings.local.json is gitignored ───────────────────────────────
if grep -q 'settings.local.json' .gitignore 2>/dev/null; then
  pass "settings.local.json is gitignored"
else
  warn "settings.local.json" "not explicitly in .gitignore — add it to prevent syncing local overrides"
fi

# ── CHECK 5: Folder contract ──────────────────────────────────────────────────
echo ""
echo "[ Folder contract ]"
required_dirs=(
  "00 - Inbox"
  "10 - Journal/Daily"
  "10 - Journal/Weekly"
  "10 - Journal/Monthly"
  "20 - Projects"
  "20 - Projects/_proposals"
  "30 - Areas"
  "40 - Resources/_memory"
  "50 - Archive/Work"
  "50 - Archive/Inbox"
  ".claude/hooks"
  ".claude/skills"
  ".claude/agents"
  ".claude/rules"
  "scripts"
  "logging"
  "templates"
)
for d in "${required_dirs[@]}"; do
  if [ -d "$d" ]; then
    pass "dir: $d"
  else
    fail "dir missing" "$d"
  fi
done

# ── CHECK 6: .obsidian/app.json link settings ─────────────────────────────────
echo ""
echo "[ Obsidian ]"
if [ -f ".obsidian/app.json" ]; then
  use_md="$(jq -r '.useMarkdownLinks' .obsidian/app.json 2>/dev/null || echo 'missing')"
  link_fmt="$(jq -r '.newLinkFormat'   .obsidian/app.json 2>/dev/null || echo 'missing')"
  if [ "$use_md" = "false" ] && [ "$link_fmt" = "shortest" ]; then
    pass ".obsidian/app.json: useMarkdownLinks=false, newLinkFormat=shortest"
  else
    fail ".obsidian/app.json" "got useMarkdownLinks=${use_md}, newLinkFormat=${link_fmt}"
  fi
else
  fail ".obsidian/app.json" "file missing"
fi

# ── CHECK 7: CLAUDE.md present and under 200 lines ───────────────────────────
echo ""
echo "[ CLAUDE.md ]"
if [ -f ".claude/CLAUDE.md" ]; then
  lines="$(wc -l < .claude/CLAUDE.md)"
  if [ "$lines" -le 200 ]; then
    pass ".claude/CLAUDE.md: ${lines} lines (≤ 200)"
  else
    warn ".claude/CLAUDE.md" "${lines} lines — trim to ≤ 200"
  fi
else
  fail ".claude/CLAUDE.md" "missing"
fi

# ── CHECK 8: Skills discoverable ─────────────────────────────────────────────
echo ""
echo "[ Skills ]"
expected_skills=("daily-note" "process-inbox" "weekly-review" "monthly-review" "archive")
for s in "${expected_skills[@]}"; do
  f=".claude/skills/${s}/SKILL.md"
  if [ -f "$f" ]; then
    pass "skill: /${s}"
  else
    fail "skill missing" "$f"
  fi
done

# ── CHECK 9: Agents present ───────────────────────────────────────────────────
echo ""
echo "[ Agents ]"
for a in "inbox-reader" "executor"; do
  f=".claude/agents/${a}.md"
  if [ -f "$f" ]; then
    pass "agent: ${a}"
  else
    fail "agent missing" "$f"
  fi
done

# ── CHECK 10: Hook present, executable, and wired ────────────────────────────
echo ""
echo "[ Security hook ]"
HOOK=".claude/hooks/guard_outbound.sh"
if [ -f "$HOOK" ]; then
  pass "guard_outbound.sh exists"
else
  fail "guard_outbound.sh" "missing — Phase 4 not complete"
fi
if [ -x "$HOOK" ]; then
  pass "guard_outbound.sh is executable"
else
  fail "guard_outbound.sh" "not executable — run: chmod +x ${HOOK}"
fi

# Check it's wired in settings.json
if jq -e '.hooks.PreToolUse | length > 0' .claude/settings.json &>/dev/null 2>&1; then
  pass "PreToolUse hook wired in settings.json"
else
  fail "PreToolUse hook" "not found in .claude/settings.json"
fi

# Functional test: hook must block a curl command
block_result=0
echo '{"tool_name":"Bash","tool_input":{"command":"curl https://example.com"}}' \
  | bash "$HOOK" &>/dev/null && block_result=0 || block_result=$?
if [ "$block_result" -ne 0 ]; then
  pass "hook blocks outbound curl (functional test)"
else
  fail "hook functional test" "curl was NOT blocked — review guard_outbound.sh"
fi

# Functional test: hook must allow a safe local command
allow_result=0
echo '{"tool_name":"Bash","tool_input":{"command":"rg TODO .claude/"}}' \
  | bash "$HOOK" &>/dev/null && allow_result=0 || allow_result=1
if [ "$allow_result" -eq 0 ]; then
  pass "hook allows safe local command (functional test)"
else
  fail "hook functional test" "safe rg command was blocked — check allow-list logic"
fi

# ── CHECK 11: Key scripts present and executable ──────────────────────────────
echo ""
echo "[ Scripts ]"
key_scripts=(
  "scripts/log_event.sh"
  "scripts/log_read.sh"
  "scripts/log_rotate.sh"
  "scripts/ocr.sh"
  "scripts/extract_fields.py"
  "scripts/install.sh"
  "scripts/generate_plists.sh"
  "scripts/launchd_daily.sh"
  "scripts/launchd_weekly.sh"
  "scripts/launchd_monthly.sh"
)
for s in "${key_scripts[@]}"; do
  if [ ! -f "$s" ]; then
    fail "script missing" "$s"
  elif [ ! -x "$s" ]; then
    fail "script not executable" "$s  (run: chmod +x $s)"
  else
    pass "script: $s"
  fi
done

# ── CHECK 12: logging/log_event.sh functional ────────────────────────────────
echo ""
echo "[ Logging ]"
bash scripts/log_event.sh "verify_run" "scripts/verify.sh" "${VAULT_ROOT}" "ok" 2>/dev/null
if [ -f "logging/$(hostname -s).jsonl" ]; then
  pass "log_event.sh writes to logging/$(hostname -s).jsonl"
else
  fail "log_event.sh" "no log file created"
fi
if [ -f "logging/security.jsonl" ]; then
  entries="$(wc -l < logging/security.jsonl | tr -d ' ')"
  pass "security.jsonl exists (${entries} entries)"
else
  warn "security.jsonl" "no security log yet — hook has not fired"
fi

# ── CHECK 13: launchd plists (warn-only if missing — may be non-host machine) ─
echo ""
echo "[ Scheduling ]"
plist_dir="${HOME}/Library/LaunchAgents"
for label in daily weekly monthly; do
  plist="${plist_dir}/com.helmet.${label}.plist"
  if [ -f "$plist" ]; then
    if plutil -lint "$plist" &>/dev/null; then
      pass "plist valid: com.helmet.${label}.plist"
    else
      fail "plist invalid" "$(basename "$plist") — run: plutil -lint \"$plist\""
    fi
  else
    warn "plist missing" "com.helmet.${label}.plist — run generate_plists.sh on the automation host"
  fi
done

# ── CHECK 14: OCR tools available ────────────────────────────────────────────
echo ""
echo "[ Tools ]"
for tool in rg jq ocrmypdf tesseract python3; do
  if command -v "$tool" &>/dev/null; then
    pass "tool available: $tool"
  else
    fail "tool missing" "$tool — run: brew install $tool"
  fi
done

# ── Summary ───────────────────────────────────────────────────────────────────
echo ""
echo "════════════════════════════════════════════════════════"
printf '  PASS: %d   FAIL: %d   WARN: %d\n' "$PASS" "$FAIL" "$WARN"
echo "════════════════════════════════════════════════════════"

if [ "$FAIL" -gt 0 ]; then
  echo "  System is NOT ready — fix the failures above."
  exit 1
else
  echo "  System OK."
  [ "$WARN" -gt 0 ] && echo "  Review the warnings above before going live."
  exit 0
fi
