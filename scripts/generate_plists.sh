#!/usr/bin/env bash
# Generate ~/Library/LaunchAgents/com.helmet.{daily,weekly,monthly}.plist
# Run this on the automation host ONLY after placing the vault in its final location.
# Idempotent: re-running regenerates the plists from the current vault path.
# Does NOT load the plists — see the launchctl commands printed at the end.
set -euo pipefail

VAULT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LAUNCH_AGENTS_DIR="${HOME}/Library/LaunchAgents"
LOG_DIR="${VAULT_ROOT}/logging"

# Locate claude binary
CLAUDE_BIN=""
for candidate in \
    "${HOME}/.local/bin/claude" \
    "/opt/homebrew/bin/claude" \
    "/usr/local/bin/claude"; do
    [ -x "$candidate" ] && { CLAUDE_BIN="$candidate"; break; }
done
[ -z "$CLAUDE_BIN" ] && CLAUDE_BIN="$(command -v claude 2>/dev/null || true)"
if [ -z "$CLAUDE_BIN" ] || [ ! -x "$CLAUDE_BIN" ]; then
    echo "ERROR: claude binary not found — install Claude Code first." >&2
    exit 1
fi

mkdir -p "$LAUNCH_AGENTS_DIR" "$LOG_DIR"

echo "Vault root : ${VAULT_ROOT}"
echo "claude bin : ${CLAUDE_BIN}"
echo "LaunchAgents: ${LAUNCH_AGENTS_DIR}"
echo ""

# ── Shared plist header / footer ──────────────────────────────────────────────

plist_header() {
    cat <<XML
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
XML
}

plist_footer() {
    cat <<XML
    <key>WorkingDirectory</key>
    <string>${VAULT_ROOT}</string>

    <key>EnvironmentVariables</key>
    <dict>
        <key>PATH</key>
        <string>/opt/homebrew/bin:${HOME}/.local/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin</string>
        <key>HOME</key>
        <string>${HOME}</string>
        <key>VAULT_ROOT</key>
        <string>${VAULT_ROOT}</string>
        <key>HELMET_CLAUDE_BIN</key>
        <string>${CLAUDE_BIN}</string>
    </dict>

    <key>RunAtLoad</key>
    <false/>

    <key>ProcessType</key>
    <string>Background</string>
</dict>
</plist>
XML
}

# ── com.helmet.daily ─────────────────────��───────────────────────────────────

DAILY_PLIST="${LAUNCH_AGENTS_DIR}/com.helmet.daily.plist"
cat > "$DAILY_PLIST" <<XML
$(plist_header)
    <key>Label</key>
    <string>com.helmet.daily</string>

    <key>ProgramArguments</key>
    <array>
        <string>/bin/bash</string>
        <string>${VAULT_ROOT}/scripts/launchd_daily.sh</string>
    </array>

    <key>StandardOutPath</key>
    <string>${LOG_DIR}/com.helmet.daily.out</string>
    <key>StandardErrorPath</key>
    <string>${LOG_DIR}/com.helmet.daily.out</string>

    <key>StartCalendarInterval</key>
    <dict>
        <key>Hour</key>
        <integer>6</integer>
        <key>Minute</key>
        <integer>0</integer>
    </dict>
$(plist_footer)
XML
echo "created: ${DAILY_PLIST}"

# ── com.helmet.weekly ─────────────────────────────────────────────────────────

WEEKLY_PLIST="${LAUNCH_AGENTS_DIR}/com.helmet.weekly.plist"
cat > "$WEEKLY_PLIST" <<XML
$(plist_header)
    <key>Label</key>
    <string>com.helmet.weekly</string>

    <key>ProgramArguments</key>
    <array>
        <string>/bin/bash</string>
        <string>${VAULT_ROOT}/scripts/launchd_weekly.sh</string>
    </array>

    <key>StandardOutPath</key>
    <string>${LOG_DIR}/com.helmet.weekly.out</string>
    <key>StandardErrorPath</key>
    <string>${LOG_DIR}/com.helmet.weekly.out</string>

    <key>StartCalendarInterval</key>
    <dict>
        <key>Weekday</key>
        <integer>0</integer>
        <key>Hour</key>
        <integer>23</integer>
        <key>Minute</key>
        <integer>59</integer>
    </dict>
$(plist_footer)
XML
echo "created: ${WEEKLY_PLIST}"

# ── com.helmet.monthly ────────────────────────────────────────────────────────
# Scheduled on days 28–31; the wrapper script guards for actual last-day.

MONTHLY_PLIST="${LAUNCH_AGENTS_DIR}/com.helmet.monthly.plist"
cat > "$MONTHLY_PLIST" <<XML
$(plist_header)
    <key>Label</key>
    <string>com.helmet.monthly</string>

    <key>ProgramArguments</key>
    <array>
        <string>/bin/bash</string>
        <string>${VAULT_ROOT}/scripts/launchd_monthly.sh</string>
    </array>

    <key>StandardOutPath</key>
    <string>${LOG_DIR}/com.helmet.monthly.out</string>
    <key>StandardErrorPath</key>
    <string>${LOG_DIR}/com.helmet.monthly.out</string>

    <key>StartCalendarInterval</key>
    <array>
        <dict>
            <key>Day</key><integer>28</integer>
            <key>Hour</key><integer>23</integer>
            <key>Minute</key><integer>59</integer>
        </dict>
        <dict>
            <key>Day</key><integer>29</integer>
            <key>Hour</key><integer>23</integer>
            <key>Minute</key><integer>59</integer>
        </dict>
        <dict>
            <key>Day</key><integer>30</integer>
            <key>Hour</key><integer>23</integer>
            <key>Minute</key><integer>59</integer>
        </dict>
        <dict>
            <key>Day</key><integer>31</integer>
            <key>Hour</key><integer>23</integer>
            <key>Minute</key><integer>59</integer>
        </dict>
    </array>
$(plist_footer)
XML
echo "created: ${MONTHLY_PLIST}"

# ── Validate XML ──────────────────────────────────────────────────────────────

echo ""
echo "Validating plist XML..."
for f in "$DAILY_PLIST" "$WEEKLY_PLIST" "$MONTHLY_PLIST"; do
    if plutil -lint "$f" &>/dev/null; then
        echo "  valid: $(basename "$f")"
    else
        echo "  INVALID: $(basename "$f") — check with: plutil -lint \"$f\""
    fi
done

# ── Print load / unload commands ───────────────────────────────────────────���───

UID_VAL="$(id -u)"
echo ""
CURRENT_HOST="$(hostname -s)"
echo "══════════════════════════════════════════════════════════════"
echo "  RUN THESE COMMANDS ON THE AUTOMATION HOST ONLY (${CURRENT_HOST})"
echo "══════════════════════════════════════════════════════════════"
echo ""
echo "# Load (start scheduling):"
for f in "$DAILY_PLIST" "$WEEKLY_PLIST" "$MONTHLY_PLIST"; do
    echo "  launchctl bootstrap gui/${UID_VAL} \"${f}\""
done
echo ""
echo "# Unload (stop scheduling):"
for label in com.helmet.daily com.helmet.weekly com.helmet.monthly; do
    echo "  launchctl bootout gui/${UID_VAL} ${label}"
done
echo ""
echo "# Check status:"
for label in com.helmet.daily com.helmet.weekly com.helmet.monthly; do
    echo "  launchctl print gui/${UID_VAL}/${label}"
done
echo ""
echo "NOTE: Do NOT run 'launchctl bootstrap' on any machine other than your designated automation host (${CURRENT_HOST})."
echo "NOTE: Claude Code uses your Claude.ai session (~/.claude/) — no API key required."
echo "NOTE: Regenerate these plists after moving the vault to its final iCloud path."
