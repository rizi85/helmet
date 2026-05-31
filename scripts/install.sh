#!/usr/bin/env bash
# Helmet install script — run once after cloning.
# Idempotent: re-running converges to the desired state, never clobbers content.
set -euo pipefail

VAULT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
echo "Helmet installer"
echo "Vault root: ${VAULT_ROOT}"
echo ""

# ── 1. Tool check ──────────────────────────────────────────────────────────────
check_tool() {
  local name="$1" brew_pkg="${2:-$1}"
  if ! command -v "$name" &>/dev/null; then
    echo "Missing: $name"
    read -r -p "  Install via 'brew install ${brew_pkg}'? [y/N] " yn
    if [[ "${yn,,}" == "y" ]]; then
      brew install "$brew_pkg"
    else
      echo "  Skipped — install $name manually before running OCR/extraction."
    fi
  else
    echo "OK:      $name ($(command -v "$name"))"
  fi
}

echo "=== Checking required tools ==="
check_tool brew brew
check_tool rg ripgrep
check_tool jq jq
check_tool ocrmypdf ocrmypdf
check_tool tesseract tesseract
echo ""

# ── 2. FileVault check ─────────────────────────────────────────────────────────
echo "=== Security checks ==="
fv_status="$(fdesetup status 2>/dev/null || echo 'unknown')"
echo "FileVault: ${fv_status}"
if [[ "$fv_status" != *"On"* ]]; then
  echo "WARNING: FileVault is OFF. Enable it in System Settings → Privacy & Security → FileVault."
fi
echo ""

# ── 3. Seed Projects ──────────────────────────────────────────────────────────
echo "=== Seed Projects (20 - Projects/) ==="
echo "Enter project names, comma-separated (e.g. HomeReno, JobSearch). Leave blank to skip."
read -r -p "Projects: " projects_raw
if [[ -n "$projects_raw" ]]; then
  IFS=',' read -ra projects <<< "$projects_raw"
  for p in "${projects[@]}"; do
    name="$(echo "$p" | xargs)"  # trim whitespace
    dir="${VAULT_ROOT}/20 - Projects/${name}"
    if [ -d "$dir" ]; then
      echo "  exists:  ${dir}"
    else
      mkdir -p "$dir"
      echo "  created: ${dir}"
    fi
  done
else
  echo "  Skipped."
fi
echo ""

# ── 4. Seed Areas ─────────────────────────────────────────────────────────────
echo "=== Seed Areas (30 - Areas/) ==="
echo "Enter area names, comma-separated (e.g. Work, Finance, Health). Leave blank to skip."
read -r -p "Areas: " areas_raw
if [[ -n "$areas_raw" ]]; then
  IFS=',' read -ra areas <<< "$areas_raw"
  for a in "${areas[@]}"; do
    name="$(echo "$a" | xargs)"
    dir="${VAULT_ROOT}/30 - Areas/${name}"
    if [ -d "$dir" ]; then
      echo "  exists:  ${dir}"
    else
      mkdir -p "$dir"
      echo "  created: ${dir}"
    fi
  done
else
  echo "  Skipped."
fi
echo ""

# ── 5. Keychain stubs — print commands, do NOT insert secrets ─────────────────
echo "=== Keychain secret setup ==="
echo "Claude Code (claude -p) uses your Claude.ai session from ~/.claude/ — no API key needed."
echo "If you add MCP connectors (Gmail/Calendar), store their OAuth secrets in Keychain:"
echo ""
echo "  # Google OAuth client secret (Gmail/Calendar MCP):"
echo "  security add-generic-password -a helmet -s GOOGLE_CLIENT_SECRET -w '<your-secret>'"
echo ""
echo "  # To retrieve at runtime:"
echo "  security find-generic-password -a helmet -s GOOGLE_CLIENT_SECRET -w"
echo ""

# ── 6. Automation host: launchd instructions ──────────────────────────────────
echo "=== Scheduling (automation host only) ==="
current_host="$(hostname -s)"
echo "This machine: ${current_host}"
echo ""
echo "If this is the automation host, load the launchd agents after Phase 6 is built:"
echo "  launchctl bootstrap gui/\$(id -u) ~/Library/LaunchAgents/com.helmet.daily.plist"
echo "  launchctl bootstrap gui/\$(id -u) ~/Library/LaunchAgents/com.helmet.weekly.plist"
echo "  launchctl bootstrap gui/\$(id -u) ~/Library/LaunchAgents/com.helmet.monthly.plist"
echo ""
echo "Do NOT load these on non-automation machines."
echo ""

# ── 7. Obsidian reminder ──────────────────────────────────────────────────────
echo "=== Obsidian ==="
echo "After opening the vault in Obsidian, reload it so .obsidian/app.json link settings take effect."
echo ""

echo "=== Install complete ==="
echo "Next steps:"
echo "  1. Insert secrets into Keychain (commands above)."
echo "  2. Enable iCloud Advanced Data Protection on your Apple ID."
echo "  3. Pin this vault folder offline in Finder (right-click → Keep Downloaded)."
echo "  4. Open in Obsidian and reload."
