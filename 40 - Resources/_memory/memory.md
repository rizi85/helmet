# Helmet — Durable Memory

This file is the canonical durable memory store for Helmet. It syncs via iCloud across all
machines. Use it instead of `~/.claude` auto-memory for anything that should persist across
machines and sessions.

## Append format

Each entry is a level-3 heading block. Append new entries at the bottom.
Never edit or delete prior entries (treat as an append-only log).
To supersede a fact, add a new entry and mark the old one `[SUPERSEDED by YYYY-MM-DD entry]`.

```markdown
### YYYY-MM-DD — <short title>
- **What**: <the fact, decision, or learning>
- **Why**: <context or motivation>
- **Applies to**: <scope — e.g. "all machines", "Mac-mini only", "process-inbox skill">
- **Source**: <trusted | inferred | connector>
```

---

## Entity notes

For recurring entities (people, projects, recurring vendors), create a dedicated note in the
appropriate PARA folder rather than appending here. Link to it from this file if useful.

---

## Log

### 2026-05-31 — System initialized
- **What**: Helmet framework scaffolded. Vault root is `/Users/razvanserban/Repo/helmet` (framework
  build path; final install path will be an iCloud Drive folder).
- **Why**: Building the framework separately before placing it in iCloud.
- **Applies to**: All machines (once vault is moved to iCloud Drive).
- **Source**: trusted

### 2026-05-31 — Automation host set to Mac-mini
- **What**: `Mac-mini` (hostname) is the designated automation host. launchd agents are installed
  here only.
- **Why**: Single-automation-host rule prevents iCloud conflicts from concurrent scheduled writes.
- **Applies to**: Mac-mini only.
- **Source**: trusted

### 2026-05-31 — v1 connector scope: Gmail + Google Calendar
- **What**: MCP connectors configured for Gmail and Google Calendar. OAuth auth is manual (human
  runs it).
- **Why**: v1 scope decision. Other connectors can be added later.
- **Applies to**: executor subagent, connector MCP config.
- **Source**: trusted
