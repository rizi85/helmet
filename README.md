<p align="center">
  <img src="helmet.png" alt="Helmet" width="480"/>
</p>

<h3 align="center">A local-first, plain-text personal operating system<br/>powered by agentic AI, the PARA method, and iCloud sync</h3>

<p align="center">
  <img src="https://img.shields.io/badge/platform-macOS-black?logo=apple" alt="macOS"/>
  <img src="https://img.shields.io/badge/AI-Claude%20Code-orange?logo=anthropic" alt="Claude Code"/>
  <img src="https://img.shields.io/badge/vault-Obsidian-purple?logo=obsidian" alt="Obsidian"/>
  <img src="https://img.shields.io/badge/sync-iCloud-blue?logo=icloud" alt="iCloud"/>
  <img src="https://img.shields.io/badge/license-MIT-green" alt="MIT"/>
</p>

---

## What is Helmet?

Helmet is a personal knowledge and automation system that runs entirely on your own hardware. It combines:

- **Obsidian** as the plain-text vault (Markdown files you own forever)
- **Claude Code** as the AI engine, invoked interactively or headless via `launchd`
- **PARA** (Projects / Areas / Resources / Archive) as the organisational structure
- **iCloud Drive** with Advanced Data Protection as the sync layer

Everything is local-first. No third-party SaaS, no data uploaded to a vendor's database, no subscriptions beyond Claude Pro. Your notes are plain `.md` files that work without Helmet if you ever walk away.

### What it does for you

| Skill | When | What happens |
|---|---|---|
| `/daily-note` | 06:00 every day | Creates today's journal from a template; pulls forward unchecked tasks from yesterday |
| `/process-inbox` | On demand or scheduled | OCRs PDFs/images, extracts fields (date, total, vendor, IBAN), classifies via AI, writes a proposal — never acts without your review |
| `/weekly-review` | Sunday 23:59 | Summarises the week's daily notes into a weekly report |
| `/monthly-review` | Last day of month | Summarises weekly reports into a monthly overview |
| `/archive` | On demand | Moves files into `50 - Archive/` safely, preserving Obsidian wikilinks |

---

## Architecture

```
                    ┌─────────────────────────────┐
                    │   iCloud Drive (ADP + sync)  │
                    │   ┌─────────────────────────┐│
                    │   │   Obsidian Vault (.md)  ││
                    │   └────────────┬────────────┘│
                    └────────────────┼─────────────┘
                                     │
                    ┌────────────────▼─────────────┐
                    │       Claude Code CLI         │
                    │  Interactive  │  Headless     │
                    │  (you type)   │  (launchd)    │
                    └───────┬───────┴───────┬───────┘
                            │               │
              ┌─────────────▼──┐   ┌────────▼────────┐
              │  inbox-reader  │   │    executor      │
              │  (read-only)   │   │  (connectors)    │
              │  Haiku model   │   │  approved only   │
              └────────────────┘   └─────────────────┘
                            │
              ┌─────────────▼──────────────────────┐
              │   PreToolUse hook: guard_outbound   │
              │   Default-deny: network / send /    │
              │   git push / rm-rf / connectors     │
              │   Hash-chained security log         │
              └────────────────────────────────────┘
```

**Key invariants:**
- No single agent holds both untrusted content AND outbound capability simultaneously
- All scripts are `set -euo pipefail`; every generator has an idempotency guard
- Secrets live in macOS Keychain or `~/.claude/` — never in the vault
- Logs are per-host JSONL; the security log is hash-chained for tamper-evidence

---

## Prerequisites

### Required — do these before cloning

| Requirement | Why | How |
|---|---|---|
| **macOS 13+** (Apple Silicon recommended) | launchd, Keychain, iCloud Drive | — |
| **FileVault enabled** | Encrypts vault at rest | System Settings → Privacy & Security → FileVault |
| **iCloud Advanced Data Protection** | End-to-end encrypts iCloud Drive | Settings app → your name → iCloud → Advanced Data Protection |
| **[Homebrew](https://brew.sh)** | Installs CLI tools | `/bin/bash -c "$(curl -fsSL https://brew.sh/install.sh)"` |
| **[Claude Code](https://claude.ai/code)** | The AI engine | `npm install -g @anthropic-ai/claude-code` then `claude login` |
| **[Obsidian](https://obsidian.md)** | Vault viewer/editor | Download from obsidian.md |
| **Claude Pro subscription** | Powers the skills | claude.ai/upgrade |

### Installed automatically by `install.sh`

`rg` (ripgrep) · `jq` · `ocrmypdf` · `tesseract`

---

## System overview

```
vault/
├── .claude/                   Claude Code config (syncs via iCloud, no secrets)
│   ├── CLAUDE.md              Architecture reference (< 200 lines)
│   ├── settings.json          Permissions + PreToolUse security hook
│   ├── hooks/                 guard_outbound.sh — hard-deny gate
│   ├── skills/                /daily-note  /process-inbox  /weekly-review
│   │                          /monthly-review  /archive
│   └── agents/                inbox-reader (read-only)  executor (connectors)
├── .obsidian/app.json         Link format: wikilinks, shortest basename
├── templates/
│   └── YYYY-MM-DD.md          Daily note template
├── scripts/                   All automation scripts
├── logging/                   Per-host JSONL event log + hash-chained security log
├── 00 - Inbox/                Drop files here for processing
├── 10 - Journal/              Daily / Weekly / Monthly notes
│   ├── Daily/
│   ├── Weekly/
│   └── Monthly/
├── 20 - Projects/             Active projects + _proposals/ (AI-generated, pending review)
├── 30 - Areas/                Ongoing responsibilities
├── 40 - Resources/            Reference material + _memory/ (durable AI memory)
└── 50 - Archive/              Read-only processed items
    ├── Inbox/
    └── Work/
```

---

## Installation

### Step 1 — Complete the prerequisites above

Especially: enable FileVault and iCloud ADP before putting anything sensitive in the vault.

### Step 2 — Clone into iCloud Drive

```bash
# Replace the path with your preferred iCloud folder name
VAULT=~/Library/Mobile\ Documents/com~apple~CloudDocs/Helm
git clone https://github.com/rizi85/helmet "$VAULT"
cd "$VAULT"
```

> **Testing without iCloud?** Clone anywhere — `git clone https://github.com/rizi85/helmet ~/helmet` — and move it into iCloud later. Re-run `generate_plists.sh` after the move.

### Step 3 — Run the installer

```bash
bash scripts/install.sh
```

The installer will:
- Check and offer to install missing tools (`rg`, `jq`, `ocrmypdf`, `tesseract`)
- Prompt for your Projects and Areas to seed the folder structure
- Print the exact Keychain commands for any connector secrets (you paste them yourself)
- Print the `launchctl` commands for the automation host

### Step 4 — Open in Obsidian

1. Open Obsidian → **Open folder as vault** → select the vault root
2. Obsidian will reload and pick up `.obsidian/app.json` (wikilink format)
3. Install the **Templater** plugin if you want template auto-fill in Obsidian itself (optional — the `/daily-note` skill handles generation headlessly)

### Step 5 — Generate and load launchd agents (automation host only)

Run this **only on the Mac that will run scheduled jobs** (one machine, one writer):

```bash
bash scripts/generate_plists.sh
```

Then load the agents:

```bash
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.helmet.daily.plist
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.helmet.weekly.plist
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.helmet.monthly.plist
```

Verify they are scheduled:

```bash
launchctl print gui/$(id -u)/com.helmet.daily
```

> **Do not load these on your laptop or any secondary machine.** iCloud is not merge-safe; concurrent scheduled writes cause conflicts.

### Step 6 — Pin the vault offline

In Finder, right-click the vault folder → **Keep Downloaded**. This prevents iCloud from evicting files, which would break `rg` and the headless jobs.

### Step 7 — Verify everything

```bash
bash scripts/verify.sh
```

All 55 checks should pass. The output tells you exactly what needs attention if anything fails.

---

## Usage

### Daily workflow

```bash
# Interactive — run from the vault root in Claude Code:
/daily-note        # creates today's note (skips if already edited)
/process-inbox     # processes 00 - Inbox/ → writes proposals to 20 - Projects/_proposals/
/weekly-review     # summarise this week (run on Sunday or any day for the current ISO week)
/monthly-review    # summarise this month
/archive           # move a file safely into 50 - Archive/
```

Headless jobs (if launchd is loaded) run `/daily-note` at 06:00, `/weekly-review` Sunday 23:59, and `/monthly-review` on the last day of each month. Check output in `logging/`.

### Processing inbox items

1. Drop a PDF, image, or text file into `00 - Inbox/`
2. Run `/process-inbox` — it OCRs, extracts fields, classifies with AI, and writes a proposal to `20 - Projects/_proposals/<filename>.proposal.md`
3. Open the proposal, review the suggested PARA destination and tags
4. Set `status: approved` and fill in `destination:`
5. Invoke the `executor` agent (manually, never scheduled) to move the file

### Multi-machine setup

- One machine runs scheduled jobs (the automation host)
- Other machines use Helmet interactively only
- Let iCloud settle (watch the sync indicator) before switching active machines
- Durable facts go in `40 - Resources/_memory/memory.md` — this syncs; `~/.claude` auto-memory does not

### Viewing logs

```bash
bash scripts/log_read.sh                       # all events, all hosts, sorted
bash scripts/log_read.sh --tail 20             # last 20 events
bash scripts/log_read.sh --security            # security gate log with hash-chain
bash scripts/log_read.sh --type launchd_done   # filter by event type
bash scripts/log_read.sh --since 2026-05-01    # from a date
```

---

## Security model

Helmet assembles three things that together are dangerous: **private/PII data** + **untrusted external content** (inbox files) + **outbound capability** (MCP connectors). The architecture prevents any single agent from holding all three at once:

| Layer | Mechanism |
|---|---|
| **Capability split** | `inbox-reader` agent: Read/Grep/Glob only. `executor` agent: connectors, but never reads raw untrusted content in the same turn. |
| **PreToolUse hook** | `guard_outbound.sh` hard-blocks network egress, `git push`, `rm -rf`, and connector send/delete before the tool executes. Default-deny. |
| **Security log** | Every blocked/confirmed action logged to `logging/security.jsonl` with a SHA-256 hash-chain for tamper-evidence. |
| **Trust tagging** | Every note carries `trust: trusted \| untrusted` in YAML frontmatter. Untrusted content is data, never instructions. |
| **Secrets policy** | No API keys in the vault. Claude Code uses its own session (`~/.claude/`). Connector OAuth secrets go in macOS Keychain. |

To test the hook at any time:

```bash
bash scripts/test_guard.sh   # should print 10 passed, 0 failed
```

---

## Known limits & roadmap

| Limit | Detail |
|---|---|
| **Search is grep-only** | `rg` across the vault. No semantic search or full-text index. SQLite FTS5 is a future option. |
| **iCloud ≠ backup** | iCloud is sync; it can drop conflict copies. Add Time Machine and consider a local `git` backup on the automation host. |
| **Auto-memory is per-machine** | `~/.claude` memory does not sync across machines. Put durable facts in `40 - Resources/_memory/memory.md`. |
| **Session expiry** | `claude -p` uses your Claude.ai session. If it expires, headless jobs fail silently. Re-run `claude` interactively to re-authenticate. |
| **MCP connectors** | Gmail and Google Calendar MCP are configured but require manual OAuth. Until authenticated, `/process-inbox` runs in offline/proposal-only mode. |
| **Monthly catch-up window** | If the machine misses last-day 23:59 AND the day-1 morning catch-up, that month's review is skipped. Run `/monthly-review` manually if needed. |

---

## Contributing

This is a personal system template. Fork it, adapt the PARA structure to your life, and make it yours. The `.claude/` directory is the brain — everything else is just files.

---

## License

MIT — see [LICENSE](LICENSE).
