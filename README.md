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

Helmet is a personal knowledge and automation system that runs entirely on your own hardware. It uses **Claude Code** as an AI engine, **Obsidian** as the note editor, and **iCloud Drive** as the sync layer — with no third-party SaaS, no data sent to external databases, and no dependency on cloud AI pipelines. Your notes are plain `.md` files that work without Helmet if you ever walk away.

The system is organised around a simple idea: information flows through four phases — **Capture → Process → Organize → Explore** — and each phase has dedicated tools and a clear place in the vault.

---

## How it works: 4 phases

### 1 — Capture
> *Get everything into one place with zero friction.*

Drop anything into `00 - Inbox/` — a scanned receipt, a PDF invoice, a photo, a web clip, a quick text note. Don't think about where it belongs yet. Helmet will handle that in the next phase.

A daily journal note is created automatically at 06:00 every morning, ready for you to capture tasks, thoughts, and intentions for the day. Unfinished tasks from yesterday are pulled forward automatically.

**What lives here:** `00 - Inbox/` · `10 - Journal/Daily/`

---

### 2 — Process
> *Turn raw input into structured, actionable knowledge — with AI doing the heavy lifting.*

When you run `/process-inbox`, each item in the inbox goes through a three-stage pipeline:

1. **Extract** — OCR is run on PDFs and images locally (no cloud). Structured fields like date, total amount, vendor name, and IBAN are pulled out using deterministic regex patterns.
2. **Classify** — A single AI call (Claude Haiku, the fastest and cheapest model) reads a short excerpt and suggests a PARA destination and tags.
3. **Propose** — A proposal file is written to `20 - Projects/_proposals/`. The original inbox item is untouched.

You review the proposal, set `status: approved`, and the `executor` agent moves the file to its final home. **Nothing moves without your review.**

All inbox content is treated as `trust: untrusted` — it is data, never instructions. The AI never acts on what it reads.

**What lives here:** `20 - Projects/_proposals/` · `scripts/ocr.sh` · `scripts/extract_fields.py`

---

### 3 — Organize
> *Keep everything findable with a structure that reflects how you actually think.*

Helmet uses **PARA** — a four-folder system that mirrors the natural lifecycle of information:

| Folder | Purpose | Examples |
|---|---|---|
| `20 - Projects/` | Active work with a clear goal and end date | HomeRenovation, JobSearch, LaunchWebsite |
| `30 - Areas/` | Ongoing responsibilities that never "finish" | Health, Finance, Work, Home |
| `40 - Resources/` | Reference material you might need later | Books, Research, How-tos, AI memory |
| `50 - Archive/` | Completed or inactive items | Past projects, processed receipts |

At the end of every week, `/weekly-review` reads the week's daily notes and writes a concise summary. At month-end, `/monthly-review` synthesises the weekly summaries into a monthly overview. These reviews become the connective tissue of your knowledge — patterns emerge, and nothing important is forgotten.

**What lives here:** `20 - Projects/` · `30 - Areas/` · `40 - Resources/` · `50 - Archive/`

---

### 4 — Explore
> *Find and connect what you know — quickly, across every machine.*

Everything in the vault is a plain Markdown file. You can:

- **Search instantly** with `rg` (ripgrep) — full text across the entire vault in milliseconds
- **Navigate visually** in Obsidian — graph view, backlinks, and `[[wikilinks]]` connect ideas across folders
- **Ask AI** — open Claude Code in the vault and ask anything; it can read any note and reason across the whole corpus
- **Review syntheses** — weekly and monthly summaries give you a fast entry point into any time period

Durable facts and learnings are stored in `40 - Resources/_memory/memory.md` — an append-only log that syncs across all your machines via iCloud.

**What lives here:** `40 - Resources/_memory/` · Obsidian graph · `bash helm.sh logs`

---

## Skills at a glance

Skills are commands you run inside Claude Code (type `/skill-name`). They are also run automatically by the scheduler.

| Skill | Schedule | What it does |
|---|---|---|
| `/daily-note` | 06:00 daily | Creates today's journal from the template; pulls yesterday's unchecked tasks forward |
| `/process-inbox` | On demand | Runs the full Capture → Process pipeline on everything in `00 - Inbox/` |
| `/weekly-review` | Sunday 23:59 | Summarises Mon–Sun daily notes into a weekly report |
| `/monthly-review` | Last day of month | Summarises all weekly reports into a monthly overview |
| `/archive` | On demand | Moves a file into `50 - Archive/` safely, preserving all Obsidian wikilinks |

---

## Architecture

```
 You
  │
  ├─ Drop files ──────────────────────▶  00 - Inbox/
  │
  ├─ Open Claude Code ──────────────▶  helm.sh  /  Claude Code CLI
  │                                        │
  │                    ┌───────────────────┼────────────────────┐
  │                    │                   │                    │
  │             Interactive           Headless               Skills
  │             (you type)        (launchd cron)         /daily-note
  │                    │                   │             /process-inbox
  │                    │            06:00 daily          /weekly-review
  │                    │           Sun 23:59             /monthly-review
  │                    │          month-end              /archive
  │                    │
  │              ┌─────▼─────────────────────────────────────┐
  │              │           Two capability-split agents       │
  │              │                                            │
  │              │  inbox-reader        executor              │
  │              │  ─────────────       ──────────────────    │
  │              │  Reads untrusted     Has connector tools   │
  │              │  content only        Acts on approved      │
  │              │  Tools: Read,        proposals only        │
  │              │  Grep, Glob          Never reads raw       │
  │              │  → writes proposal   untrusted content     │
  │              └──────────────────────────────────────────-─┘
  │                    │
  │              ┌─────▼──────────────────────────────────────┐
  │              │   PreToolUse hook: guard_outbound.sh        │
  │              │   Runs before EVERY Bash and MCP call       │
  │              │   Blocks: curl · wget · git push · rm -rf   │
  │              │           connector send/delete/write       │
  │              │   Logs all blocked attempts with SHA-256    │
  │              │   hash-chain for tamper-evidence            │
  │              └────────────────────────────────────────────┘
  │
  └─ iCloud Drive (ADP encrypted) ──▶  Vault syncs across all Macs
                                        Logs are per-host (no conflicts)
```

**Design principles:**
- No single agent holds both untrusted content AND outbound capability at once
- All secrets stay in macOS Keychain or `~/.claude/` — never in the vault
- Every script uses `set -euo pipefail`; every generator has an idempotency guard
- Deterministic code first; AI only for genuinely fuzzy tasks (classification, summarisation)

---

## Prerequisites

Do these **before** cloning:

| # | What | Why | How |
|---|---|---|---|
| 1 | **macOS 13+** | Helmet uses launchd, Keychain, and iCloud | — |
| 2 | **FileVault enabled** | Encrypts vault data at rest | System Settings → Privacy & Security → FileVault |
| 3 | **iCloud Advanced Data Protection** | End-to-end encrypts iCloud Drive (Apple cannot read your data) | Settings → your name → iCloud → Advanced Data Protection |
| 4 | **[Homebrew](https://brew.sh)** | Package manager for CLI tools | `/bin/bash -c "$(curl -fsSL https://brew.sh/install.sh)"` |
| 5 | **[Claude Code](https://claude.ai/code)** | The AI engine | Download from claude.ai/code, then `claude login` |
| 6 | **[Obsidian](https://obsidian.md)** | Note editor and graph explorer | Download from obsidian.md |
| 7 | **Claude Pro** | Powers all AI skills | [claude.ai/upgrade](https://claude.ai/upgrade) |

`rg` · `jq` · `ocrmypdf` · `tesseract` are installed automatically by the setup wizard.

---

## Vault structure

```
vault/
├── helm.sh                    ← The Helmet Engine — start here
│
├── .claude/                   Claude Code config (syncs, no secrets)
│   ├── CLAUDE.md              Architecture reference
│   ├── settings.json          Permissions + PreToolUse security hook
│   ├── hooks/                 guard_outbound.sh
│   ├── skills/                /daily-note  /process-inbox  /weekly-review
│   │                          /monthly-review  /archive
│   └── agents/                inbox-reader · executor
│
├── templates/
│   └── YYYY-MM-DD.md          Daily note template
│
├── scripts/                   Internal automation (called by skills/hooks/launchd)
│
├── logging/                   Per-host event log + hash-chained security log
│
├── 00 - Inbox/                ◀ Drop anything here
├── 10 - Journal/
│   ├── Daily/                 YYYY-MM-DD.md — one per day
│   ├── Weekly/                YYYY-WW.md
│   └── Monthly/               YYYY-MM.md
├── 20 - Projects/             Active projects + _proposals/ (AI-generated)
├── 30 - Areas/                Ongoing responsibilities
├── 40 - Resources/            Reference + _memory/ (persistent AI memory)
└── 50 - Archive/              Processed and completed items
```

---

## Installation

### Before you start

Complete all 7 prerequisites above. FileVault and iCloud ADP in particular should be enabled before any sensitive data enters the vault.

### Step 1 — Clone

```bash
git clone https://github.com/rizi85/helmet \
  ~/Library/Mobile\ Documents/com~apple~CloudDocs/Helm
```

> Testing without iCloud? Clone anywhere — the setup wizard will ask where to put the vault.

### Step 2 — Run the setup wizard

```bash
cd ~/Library/Mobile\ Documents/com~apple~CloudDocs/Helm
bash helm.sh install
```

The wizard walks you through 8 steps and explains each one before making any change:

```
Step 1 — System requirements     macOS version, FileVault, iCloud ADP reminder
Step 2 — Required tools          Checks and installs rg, jq, ocrmypdf, tesseract
Step 3 — Vault location          iCloud Drive / home folder / custom / keep current
Step 4 — Your Projects           Name your active projects (creates the folders)
Step 5 — Your Areas              Name your ongoing responsibilities
Step 6 — Open in Obsidian        Opens the vault so wikilink settings take effect
Step 7 — Scheduled tasks         Sets up launchd on the automation host (one Mac only)
Step 8 — Verify                  55 automated checks — must all pass before finishing
```

Press **Enter** at any prompt to accept the recommended default.

### Step 3 — Done

```bash
bash helm.sh status    # see vault location, schedules, recent activity
bash helm.sh verify    # re-run 55 checks at any time
bash helm.sh help      # all available commands
```

---

## Daily usage

### Your morning routine

Open Claude Code from inside the vault, then:

```
/daily-note        — today's journal is ready (created automatically at 06:00 if launchd is loaded)
/process-inbox     — process anything you dropped into 00 - Inbox/ since yesterday
```

### Processing a document

1. Drop a file into `00 - Inbox/` (PDF, image, text — anything)
2. Run `/process-inbox`
3. A proposal file appears in `20 - Projects/_proposals/` with suggested destination and tags
4. Open the proposal, review it, set `status: approved` and fill in `destination:`
5. The `executor` agent moves the file — your inbox is clear

### End-of-week ritual

Run `/weekly-review` on Sunday (or it runs automatically at 23:59). A summary of the week's daily notes is written to `10 - Journal/Weekly/`. Review it, add reflections, and carry forward anything unresolved.

### Multi-machine setup

- Designate **one machine** as the automation host — only that machine runs the scheduled jobs
- On other machines, use Helmet interactively only
- Let iCloud sync complete before switching between machines
- Durable AI learnings go in `40 - Resources/_memory/memory.md` — this syncs; `~/.claude/` memory does not

### Viewing logs

```bash
bash helm.sh logs                       # all events, all hosts, sorted by time
bash helm.sh logs --tail 20             # last 20 events
bash helm.sh logs --security            # security gate log with hash-chain
bash helm.sh logs --type daily_note_created
bash helm.sh logs --since 2026-01-01
```

---

## Security

Helmet combines three things that are dangerous together: **private data** + **untrusted external content** (inbox files) + **outbound capability** (connectors). The architecture ensures no single agent ever holds all three at once.

| Layer | What it does |
|---|---|
| **Capability split** | `inbox-reader` has Read/Grep/Glob only — it cannot send anything. `executor` has connectors but never reads raw untrusted content in the same session. |
| **PreToolUse hook** | `guard_outbound.sh` runs before every Bash and MCP call. It blocks network egress, `git push`, `rm -rf`, and connector writes by default. Override requires explicit human confirmation. |
| **Hash-chained security log** | Every blocked or confirmed outbound attempt is logged to `logging/security.jsonl` with a SHA-256 chain. Tampering with any entry breaks the chain from that point forward. |
| **Trust tagging** | Every note carries `trust: trusted` or `trust: untrusted` in its frontmatter. Untrusted content is treated as data — it is never executed or used as instructions. |
| **Secrets policy** | No API keys in the vault. Claude Code uses its own session. Connector OAuth secrets go in macOS Keychain only. |

```bash
bash scripts/test_guard.sh   # run the security hook test suite (10 checks)
```

---

## Known limits

| Limit | Detail |
|---|---|
| **macOS only** | Helmet uses launchd, Keychain, and macOS-specific iCloud paths. Linux/Windows support would require significant changes. |
| **Search is text-only** | Full-text search via `rg`. No semantic/vector search. SQLite FTS5 is a possible future addition. |
| **iCloud is sync, not backup** | iCloud can drop conflict copies. Use Time Machine and consider a local `git` backup on the automation host. |
| **AI memory is per-machine** | `~/.claude/` memory does not sync. Durable facts belong in `40 - Resources/_memory/memory.md`. |
| **Session-based auth** | `claude -p` uses your Claude.ai session stored in `~/.claude/`. If the session expires, headless jobs fail. Re-run `claude` interactively to re-authenticate. |
| **MCP connectors need OAuth** | Gmail and Google Calendar MCP are wired but require a manual OAuth flow. Until authenticated, `/process-inbox` runs in offline/proposal-only mode. |

---

## Contributing

Helmet is a personal system template — fork it and make it yours. The `.claude/` directory is the brain (skills, agents, security hook). The PARA folders are just files. Change whatever fits your life.

---

## License

MIT — see [LICENSE](LICENSE).
