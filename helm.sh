#!/usr/bin/env bash
# =============================================================================
#  helm.sh — Helmet Engine  v1.0.0
#  Unified CLI for the Helmet personal knowledge + automation system.
#
#  Usage:  bash helm.sh <command>
#
#  Commands:
#    install     Guided step-by-step installation wizard
#    uninstall   Remove scheduled jobs and system integrations
#    verify      Run 55-point system health check
#    status      Show vault location, schedules, and last activity
#    logs        View event and security logs
#    help        Show this help message
# =============================================================================
set -euo pipefail

HELMET_VERSION="1.0.0"
REPO_URL="https://github.com/rizi85/helmet"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VAULT_ROOT="$SCRIPT_DIR"   # may be updated during install

# ── Colour output (only when stdout is a real terminal) ──────────────────────
if [ -t 1 ]; then
  RED='\033[0;31m';  GREEN='\033[0;32m';  YELLOW='\033[1;33m'
  BLUE='\033[0;34m'; CYAN='\033[0;36m';   BOLD='\033[1m'
  DIM='\033[2m';     NC='\033[0m'
else
  RED=''; GREEN=''; YELLOW=''; BLUE=''; CYAN=''; BOLD=''; DIM=''; NC=''
fi

# ── Output helpers ────────────────────────────────────────────────────────────
STEP_NUM=0
header()  { printf "\n${BOLD}${BLUE}%s${NC}\n" "$*"; }
h2()      { printf "\n${BOLD}%s${NC}\n" "$*"; }
ok()      { printf "  ${GREEN}✓${NC}  %s\n"              "$*"; }
warn()    { printf "  ${YELLOW}⚠${NC}  %s\n"             "$*"; }
err()     { printf "  ${RED}✗${NC}  %s\n" "$*" >&2;             }
info()    { printf "  ${CYAN}→${NC}  %s\n"               "$*"; }
dim()     { printf "  ${DIM}%s${NC}\n"                   "$*"; }
divider() { printf "${DIM}──────────────────────────────────────────────────${NC}\n"; }
step()    { STEP_NUM=$(( STEP_NUM + 1 ))
            printf "\n${BOLD}  Step %d — %s${NC}\n" "$STEP_NUM" "$*"
            divider; }

ask_yn() {   # ask_yn "prompt" y|n → 0 for yes, 1 for no
  local prompt="$1" default="${2:-y}" hint answer
  [ "$default" = "y" ] && hint="[Y/n]" || hint="[y/N]"
  printf "\n  ${BOLD}?${NC}  %s %s " "$prompt" "$hint"
  read -r answer
  answer="${answer:-$default}"
  answer="$(printf '%s' "$answer" | tr '[:upper:]' '[:lower:]')"
  [ "$answer" = "y" ] || [ "$answer" = "yes" ]
}

ask_input() {  # ask_input "prompt" → prints user input
  printf "  ${BOLD}›${NC}  %s: " "$1"
  local val; read -r val; printf '%s' "$val"
}

choose() {   # choose N → prints chosen number 1..N
  local max="$1" choice
  while true; do
    printf "\n  ${BOLD}›${NC}  Your choice [1-%s]: " "$max"
    read -r choice
    if printf '%s' "$choice" | grep -qE '^[0-9]+$' \
       && [ "$choice" -ge 1 ] && [ "$choice" -le "$max" ]; then
      printf '%s' "$choice"; return
    fi
    warn "Please enter a number between 1 and ${max}."
  done
}

# =============================================================================
#  Banner
# =============================================================================

print_banner() {
  printf "\n"
  printf "${BOLD}${BLUE}"
  printf "  ██╗  ██╗███████╗██╗     ███╗   ███╗███████╗████████╗\n"
  printf "  ██║  ██║██╔════╝██║     ████╗ ████║██╔════╝╚══██╔══╝\n"
  printf "  ███████║█████╗  ██║     ██╔████╔██║█████╗     ██║   \n"
  printf "  ██╔══██║██╔══╝  ██║     ██║╚██╔╝██║██╔══╝     ██║   \n"
  printf "  ██║  ██║███████╗███████╗██║ ╚═╝ ██║███████╗   ██║   \n"
  printf "  ╚═╝  ╚═╝╚══════╝╚══════╝╚═╝     ╚═╝╚══════╝   ╚═╝   \n"
  printf "${NC}"
  printf "  ${DIM}Personal Knowledge + Automation  —  v%s${NC}\n\n" "$HELMET_VERSION"
}

# =============================================================================
#  Helpers
# =============================================================================

is_installed() {
  [ -f "${VAULT_ROOT}/.claude/CLAUDE.md" ] \
  && [ -f "${VAULT_ROOT}/.obsidian/app.json" ] \
  && [ -d "${VAULT_ROOT}/00 - Inbox" ]
}

require_installed() {
  if ! is_installed; then
    err "No Helmet vault found at: ${VAULT_ROOT}"
    info "Run 'bash helm.sh install' first."
    exit 1
  fi
}

# =============================================================================
#  COMMAND: help
# =============================================================================

cmd_help() {
  print_banner
  printf "${BOLD}USAGE${NC}\n"
  printf "  bash helm.sh <command>\n\n"
  printf "${BOLD}COMMANDS${NC}\n"
  printf "  ${GREEN}install${NC}    Guided step-by-step installation wizard\n"
  printf "  ${GREEN}uninstall${NC}  Remove scheduled jobs and system integrations\n"
  printf "  ${GREEN}verify${NC}     Run 55-point system health check\n"
  printf "  ${GREEN}status${NC}     Show vault, schedules, and last activity\n"
  printf "  ${GREEN}logs${NC}       View event and security logs\n"
  printf "             Options: --tail N  --host <h>  --type <t>  --since DATE  --security\n"
  printf "  ${GREEN}help${NC}       Show this message\n\n"
  printf "${BOLD}EXAMPLES${NC}\n"
  printf "  bash helm.sh install          # first-time setup\n"
  printf "  bash helm.sh verify           # 55-point health check\n"
  printf "  bash helm.sh status           # what is running?\n"
  printf "  bash helm.sh logs             # all recent events\n"
  printf "  bash helm.sh logs --security  # security gate log\n"
  printf "  bash helm.sh logs --tail 10   # last 10 events\n\n"
  printf "  ${DIM}%s${NC}\n\n" "$REPO_URL"
}

# =============================================================================
#  COMMAND: install  —  guided wizard
# =============================================================================

cmd_install() {
  print_banner
  printf "${BOLD}Welcome to Helmet!${NC}\n"
  printf "This wizard sets up your personal knowledge vault step by step.\n"
  printf "It will explain each action ${BOLD}before${NC} making any changes.\n"

  # ── Step 1: macOS & security ─────────────────────────────────────────────────
  step "System requirements"

  if [ "$(uname)" != "Darwin" ]; then
    err "Helmet requires macOS. Detected: $(uname)"; exit 1
  fi
  ok "macOS $(sw_vers -productVersion)"

  fv="$(fdesetup status 2>/dev/null || true)"
  if printf '%s' "$fv" | grep -q "On"; then
    ok "FileVault is On — disk encryption active"
  else
    warn "FileVault is Off — your vault data will not be encrypted at rest"
    printf "\n  ${DIM}Enable: System Settings → Privacy & Security → FileVault${NC}\n"
    ask_yn "Continue without FileVault?" n || { info "Enable FileVault, then re-run: bash helm.sh install"; exit 0; }
  fi

  printf "\n  ${YELLOW}⚠${NC}  ${BOLD}iCloud Advanced Data Protection (ADP)${NC}\n"
  printf "     Required for end-to-end encryption of your iCloud vault.\n"
  printf "     ${DIM}Enable: Settings → your name → iCloud → Advanced Data Protection${NC}\n"
  ask_yn "Have you enabled ADP (or you are not using iCloud)?" y || true

  # ── Step 2: Tools ────────────────────────────────────────────────────────────
  step "Required tools"

  if ! command -v brew &>/dev/null; then
    err "Homebrew is not installed — required for tool management."
    info "Install Homebrew: https://brew.sh"
    info "Then re-run: bash helm.sh install"
    exit 1
  fi
  ok "Homebrew $(brew --version 2>/dev/null | head -1 | awk '{print $2}')"

  if ! command -v claude &>/dev/null; then
    err "Claude Code (claude) is not installed."
    info "Download and install it from: https://claude.ai/code"
    info "Then run 'claude login', and re-run: bash helm.sh install"
    exit 1
  fi
  ok "Claude Code $(claude --version 2>/dev/null | head -1 || true)"

  install_tool() {
    local name="$1" pkg="${2:-$1}"
    if command -v "$name" &>/dev/null; then
      ok "${name} — $(command -v "$name")"
    else
      warn "${name} — not found"
      ask_yn "  Install ${name} via 'brew install ${pkg}'?" y \
        && brew install "$pkg" && ok "${name} installed" \
        || warn "Skipping ${name} — some features may not work until it is installed"
    fi
  }

  install_tool rg ripgrep
  install_tool jq jq
  install_tool ocrmypdf ocrmypdf
  install_tool tesseract tesseract
  install_tool python3 python3

  # ── Step 3: Vault location ────────────────────────────────────────────────────
  step "Choose your vault location"

  ICLOUD_PATH="${HOME}/Library/Mobile Documents/com~apple~CloudDocs/Helm"
  HOME_PATH="${HOME}/Helm"

  printf "\n"
  printf "  ${BOLD}[1]${NC}  ${GREEN}iCloud Drive  (recommended)${NC}\n"
  printf "       Syncs across all your Macs • protected by ADP encryption\n"
  printf "       ${DIM}%s${NC}\n\n" "$ICLOUD_PATH"
  printf "  ${BOLD}[2]${NC}  Home folder  ${DIM}(local only — no sync)${NC}\n"
  printf "       Simple setup for a single Mac or testing\n"
  printf "       ${DIM}%s${NC}\n\n" "$HOME_PATH"
  printf "  ${BOLD}[3]${NC}  Custom path\n"
  printf "       You specify the exact folder location\n\n"
  printf "  ${BOLD}[4]${NC}  Keep current location\n"
  printf "       ${DIM}%s${NC}\n" "$SCRIPT_DIR"

  loc_choice="$(choose 4)"

  case "$loc_choice" in
    1) TARGET="${ICLOUD_PATH}" ;;
    2) TARGET="${HOME_PATH}" ;;
    3)
      raw="$(ask_input "Enter full path")"
      TARGET="${raw/#\~/$HOME}"   # expand leading tilde
      ;;
    4) TARGET="$SCRIPT_DIR" ;;
  esac

  TARGET="${TARGET%/}"  # strip trailing slash

  if [ "$TARGET" != "$SCRIPT_DIR" ]; then
    printf "\n"
    info "Vault will be set up at:"
    printf "       ${BOLD}%s${NC}\n" "$TARGET"

    if [ -d "$TARGET" ] && is_installed; then
      warn "A Helmet vault already exists there."
      ask_yn "Re-configure it?" y || exit 0
      VAULT_ROOT="$TARGET"
    elif [ -d "$TARGET" ]; then
      warn "Folder exists but is not a Helmet vault."
      ask_yn "Install into it anyway?" n || exit 0
      VAULT_ROOT="$TARGET"
      info "Copying Helmet files..."
      cp -rn "${SCRIPT_DIR}/." "$VAULT_ROOT/" 2>/dev/null || true
      ok "Files copied"
    else
      info "Creating folder and copying Helmet files..."
      mkdir -p "$TARGET"
      cp -r "${SCRIPT_DIR}/." "$TARGET/"
      VAULT_ROOT="$TARGET"
      ok "Vault created at ${VAULT_ROOT}"
    fi
  else
    ok "Using current location: ${VAULT_ROOT}"
  fi

  cd "$VAULT_ROOT"

  # ── Step 4: Seed Projects ────────────────────────────────────────────────────
  step "Your Projects  (20 - Projects/)"
  printf "  Projects are things with a clear goal and end date.\n"
  printf "  ${DIM}e.g.  HomeRenovation, JobSearch, LaunchWebsite${NC}\n"
  printf "  Enter names separated by commas, or press Enter to skip.\n"

  raw_proj="$(ask_input "Projects")"
  if [ -n "$raw_proj" ]; then
    IFS=',' read -r -a proj_arr <<< "$raw_proj"
    for p in "${proj_arr[@]}"; do
      name="$(printf '%s' "$p" | xargs)"
      [ -z "$name" ] && continue
      dir="${VAULT_ROOT}/20 - Projects/${name}"
      [ -d "$dir" ] || { mkdir -p "$dir"; ok "Created: 20 - Projects/${name}"; }
    done
  else
    info "Skipped — add projects anytime by creating folders in 20 - Projects/"
  fi

  # ── Step 5: Seed Areas ────────────────────────────────────────────────────────
  step "Your Areas  (30 - Areas/)"
  printf "  Areas are ongoing responsibilities with no end date.\n"
  printf "  ${DIM}e.g.  Work, Finance, Health, Home${NC}\n"
  printf "  Enter names separated by commas, or press Enter to skip.\n"

  raw_area="$(ask_input "Areas")"
  if [ -n "$raw_area" ]; then
    IFS=',' read -r -a area_arr <<< "$raw_area"
    for a in "${area_arr[@]}"; do
      name="$(printf '%s' "$a" | xargs)"
      [ -z "$name" ] && continue
      dir="${VAULT_ROOT}/30 - Areas/${name}"
      [ -d "$dir" ] || { mkdir -p "$dir"; ok "Created: 30 - Areas/${name}"; }
    done
  else
    info "Skipped — add areas anytime by creating folders in 30 - Areas/"
  fi

  # ── Step 6: Open in Obsidian ─────────────────────────────────────────────────
  step "Open in Obsidian"
  printf "  Obsidian is the editor for your vault.\n"
  printf "  Opening it now lets you see the structure and confirm link settings.\n"

  if ask_yn "Open vault in Obsidian now?" y; then
    if open -a Obsidian "${VAULT_ROOT}" 2>/dev/null; then
      ok "Obsidian opened — approve the vault when prompted"
      info "Let Obsidian reload so wikilink settings (shortest basename) take effect"
    else
      warn "Could not open Obsidian automatically"
      info "Open Obsidian manually and point it at: ${VAULT_ROOT}"
    fi
  fi

  # ── Step 7: Scheduled tasks ───────────────────────────────────────────────────
  step "Scheduled tasks  (automation host only)"
  printf "  Helmet can run automatically:\n"
  printf "    ${BOLD}Daily note${NC}      every morning at 06:00\n"
  printf "    ${BOLD}Weekly review${NC}   every Sunday at 23:59\n"
  printf "    ${BOLD}Monthly review${NC}  on the last day of each month\n\n"
  printf "  ${YELLOW}⚠${NC}  Install these on ${BOLD}ONE machine only${NC} — your automation host.\n"
  printf "     Running on multiple Macs simultaneously can create iCloud conflicts.\n"

  if ask_yn "Set up scheduled tasks on this machine ($(hostname -s))?" y; then
    info "Generating launchd plists..."
    bash "${VAULT_ROOT}/scripts/generate_plists.sh"
    printf "\n"

    if ask_yn "Load the schedules now so they start running?" y; then
      uid_val="$(id -u)"
      la_dir="${HOME}/Library/LaunchAgents"
      loaded=0
      for label in daily weekly monthly; do
        plist="${la_dir}/com.helmet.${label}.plist"
        if [ -f "$plist" ]; then
          launchctl bootstrap "gui/${uid_val}" "$plist" 2>/dev/null \
            && { ok "Scheduled: com.helmet.${label}"; loaded=$(( loaded + 1 )); } \
            || warn "Could not load com.helmet.${label} (may already be loaded)"
        fi
      done
      ok "${loaded}/3 schedule(s) loaded"
    else
      info "Load them later with:"
      info "  launchctl bootstrap gui/\$(id -u) ~/Library/LaunchAgents/com.helmet.daily.plist"
    fi
  else
    info "Skipped — run 'bash helm.sh install' again on your chosen automation host"
  fi

  # ── Step 8: Verify ────────────────────────────────────────────────────────────
  step "Verify installation"
  info "Running system checks..."
  printf "\n"
  bash "${VAULT_ROOT}/scripts/verify.sh" \
    && ok "All checks passed" \
    || warn "Some checks need attention — review the output above"

  # ── Done ──────────────────────────────────────────────────────────────────────
  printf "\n"
  divider
  printf "${BOLD}${GREEN}  Helmet is ready!${NC}\n"
  divider
  printf "\n"
  printf "  ${BOLD}Vault:${NC}    %s\n" "$VAULT_ROOT"
  printf "  ${BOLD}Version:${NC}  %s\n\n" "$HELMET_VERSION"
  printf "  ${BOLD}Open Claude Code in your vault and try:${NC}\n"
  printf "    /daily-note       create today's journal\n"
  printf "    /process-inbox    process files dropped in 00 - Inbox/\n"
  printf "    /weekly-review    summarise the week\n\n"
  printf "  ${BOLD}Manage with:${NC}\n"
  printf "    bash helm.sh status    see what's running\n"
  printf "    bash helm.sh verify    check system health\n"
  printf "    bash helm.sh logs      view activity\n\n"
  printf "  ${DIM}Tip: pin the vault offline in Finder → right-click → Keep Downloaded${NC}\n\n"
}

# =============================================================================
#  COMMAND: uninstall
# =============================================================================

cmd_uninstall() {
  print_banner
  header "Uninstall Helmet"
  printf "\n"
  printf "  This will remove:\n"
  printf "    • The 3 scheduled launchd agents (daily / weekly / monthly)\n"
  printf "    • Their plist files from ~/Library/LaunchAgents/\n\n"
  printf "  This will ${BOLD}NOT${NC} delete your vault, notes, or any data.\n\n"

  ask_yn "Continue with uninstall?" n || { info "Uninstall cancelled."; exit 0; }

  printf "\n"
  uid_val="$(id -u)"
  la_dir="${HOME}/Library/LaunchAgents"
  removed=0

  for label in daily weekly monthly; do
    # Unload — ignore errors if not currently loaded
    launchctl bootout "gui/${uid_val}" "com.helmet.${label}" 2>/dev/null \
      && ok "Unloaded: com.helmet.${label}" \
      || info "Not loaded: com.helmet.${label}"

    plist="${la_dir}/com.helmet.${label}.plist"
    if [ -f "$plist" ]; then
      rm -f "$plist"
      ok "Removed: $(basename "$plist")"
      removed=$(( removed + 1 ))
    fi
  done

  printf "\n"
  ok "${removed} plist file(s) removed from ~/Library/LaunchAgents/"

  # Optional vault deletion — hardened with explicit confirmation
  printf "\n"
  divider
  warn "Your vault and all notes are untouched at: ${VAULT_ROOT}"
  printf "  ${RED}Vault deletion is permanent and cannot be undone.${NC}\n"
  if ask_yn "Delete the vault and ALL its contents?" n; then
    printf "\n  ${BOLD}Type ${RED}DELETE${NC}${BOLD} to confirm permanent deletion: ${NC}"
    read -r confirm
    if [ "$confirm" = "DELETE" ]; then
      rm -rf "${VAULT_ROOT}"
      ok "Vault deleted."
    else
      info "Vault deletion cancelled — data is safe."
    fi
  else
    info "Vault kept at: ${VAULT_ROOT}"
  fi

  printf "\n"
  divider
  ok "Uninstall complete."
  printf "\n"
}

# =============================================================================
#  COMMAND: verify
# =============================================================================

cmd_verify() {
  require_installed
  bash "${VAULT_ROOT}/scripts/verify.sh"
}

# =============================================================================
#  COMMAND: status
# =============================================================================

cmd_status() {
  require_installed
  print_banner
  header "Status"

  printf "\n  ${BOLD}Vault:${NC}    %s\n" "$VAULT_ROOT"
  printf "  ${BOLD}Version:${NC}  %s\n" "$HELMET_VERSION"
  printf "  ${BOLD}Host:${NC}     %s\n\n" "$(hostname -s)"

  # iCloud check
  if printf '%s' "$VAULT_ROOT" | grep -q "com~apple~CloudDocs"; then
    ok "Vault is inside iCloud Drive (sync enabled)"
  else
    warn "Vault is not in iCloud Drive — changes are local only"
  fi

  # FileVault
  fv="$(fdesetup status 2>/dev/null || true)"
  printf '%s' "$fv" | grep -q "On" && ok "FileVault: On" || warn "FileVault: Off"

  # Obsidian link settings
  if [ -f "${VAULT_ROOT}/.obsidian/app.json" ]; then
    use_md="$(jq -r '.useMarkdownLinks' "${VAULT_ROOT}/.obsidian/app.json" 2>/dev/null || true)"
    [ "$use_md" = "false" ] && ok "Obsidian: wikilinks (shortest basename)" \
                             || warn "Obsidian: link format may not be set correctly"
  fi

  # Scheduled tasks
  h2 "  Scheduled tasks"
  uid_val="$(id -u)"
  for label in daily weekly monthly; do
    plist="${HOME}/Library/LaunchAgents/com.helmet.${label}.plist"
    if launchctl print "gui/${uid_val}/com.helmet.${label}" &>/dev/null 2>&1; then
      ok "com.helmet.${label} — loaded and scheduled"
    elif [ -f "$plist" ]; then
      warn "com.helmet.${label} — plist exists but not loaded"
      info "  Load: launchctl bootstrap gui/${uid_val} \"${plist}\""
    else
      dim "com.helmet.${label} — not configured on this machine"
    fi
  done

  # Recent activity
  log_file="${VAULT_ROOT}/logging/$(hostname -s).jsonl"
  if [ -f "$log_file" ] && [ -s "$log_file" ]; then
    h2 "  Recent activity  (last 5 events)"
    bash "${VAULT_ROOT}/scripts/log_read.sh" --tail 5 2>/dev/null || true
  else
    info "No activity log yet — run a skill to see events here"
  fi

  printf "\n"
}

# =============================================================================
#  COMMAND: logs
# =============================================================================

cmd_logs() {
  require_installed
  bash "${VAULT_ROOT}/scripts/log_read.sh" "$@"
}

# =============================================================================
#  Main dispatcher
# =============================================================================

CMD="${1:-help}"
shift || true   # pop the command; pass remaining args to sub-commands

case "$CMD" in
  install)             cmd_install ;;
  uninstall)           cmd_uninstall ;;
  verify)              cmd_verify ;;
  status)              cmd_status ;;
  logs)                cmd_logs "$@" ;;
  help|-h|--help)      cmd_help ;;
  *)
    err "Unknown command: ${CMD}"
    printf "\n"
    cmd_help
    exit 1
    ;;
esac
