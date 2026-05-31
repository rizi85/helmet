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
- **Applies to**: <scope — e.g. "all machines", "automation host only", "process-inbox skill">
- **Source**: <trusted | inferred | connector>
```

---

## Entity notes

For recurring entities (people, projects, recurring vendors), create a dedicated note in the
appropriate PARA folder rather than appending here. Link to it from this file if useful.

---

## Log

<!-- Add entries below as you learn things worth preserving across machines and sessions. -->
