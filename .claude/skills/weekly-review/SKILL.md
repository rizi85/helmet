# /weekly-review — Summarize the week's daily notes

Generates `10 - Journal/Weekly/YYYY-WW.md` from the daily notes of the current ISO week.
Intended to run on Sunday. Safe to re-run (idempotent).

---

## Steps

### 1. Set variables

```bash
VAULT_ROOT=$(pwd)
# HELMET_WEEK may be set by launchd_weekly.sh for catch-up runs
YEAR_WEEK="${HELMET_WEEK:-$(date +%G-%V)}"   # ISO week: e.g. 2026-22
WEEK_NOTE="${VAULT_ROOT}/10 - Journal/Weekly/${YEAR_WEEK}.md"
DAILY_DIR="${VAULT_ROOT}/10 - Journal/Daily"
```

### 2. Idempotency guard

```bash
[ -f "${WEEK_NOTE}" ] && echo "EXISTS" || echo "ABSENT"
```

If `${WEEK_NOTE}` **exists and is non-empty beyond a template skeleton**: print
`"Weekly note for ${YEAR_WEEK} already exists — skipping."` and **stop**.

### 3. Collect this week's daily notes

Determine the Monday–Sunday range for the current ISO week:
```bash
# macOS: get Monday of current ISO week
WEEK_NUM=$(date +%V)
YEAR=$(date +%G)
MON=$(date -v "mon" -v "${WEEK_NUM}W${YEAR}" +%Y-%m-%d 2>/dev/null || \
      python3 -c "
import datetime, sys
y,w = ${YEAR}, ${WEEK_NUM}
mon = datetime.datetime.strptime(f'{y}-W{w:02d}-1', '%G-W%V-%u').date()
print(mon)
")
```

Collect files matching `10 - Journal/Daily/YYYY-MM-DD.md` for each day Mon–Sun:
```bash
for i in 0 1 2 3 4 5 6; do
  D=$(date -v "+${i}d" -j -f "%Y-%m-%d" "${MON}" +%Y-%m-%d 2>/dev/null || \
      python3 -c "
import datetime
d = datetime.date.fromisoformat('${MON}') + datetime.timedelta(days=${i})
print(d)
")
  f="${DAILY_DIR}/${D}.md"
  [ -f "$f" ] && DAILY_FILES+=("$f")
done
```

If no daily files found: print `"No daily notes found for week ${YEAR_WEEK}."` and stop.

### 4. Summarize

For each collected daily note:
- Extract the `## Tasks` section (completed tasks: lines matching `^- \[x\]`).
- Extract the `## Notes` section.
- Extract the `## Focus` line.

Compose the weekly summary note with this structure:

```markdown
---
created: <current date>
source: weekly-review
trust: trusted
week: <YEAR_WEEK>
tags:
  - journal
  - weekly
---

# Week <YEAR_WEEK> — Weekly Review

## Highlights
<3–5 bullet summary of the week's focus lines and notable notes>

## Completed Tasks
<aggregated completed task lines from all daily notes>

## Notes & Carry-forwards
<notable notes + any remaining unchecked tasks across the week>

## Reflection
- What went well: 
- What to improve: 
- Next week focus: 
```

Keep the summary factual and brief. Do not invent content not present in the daily notes.
Use the Sonnet model (current default) for summarization — this is a weekly task, cost is low.

### 5. Write the weekly note

Write the composed content to `${WEEK_NOTE}`.

### 6. Log the event

```bash
bash "${VAULT_ROOT}/scripts/log_event.sh" \
  "weekly_review_created" "skill:weekly-review" "${WEEK_NOTE}" "ok"
```

### 7. Output

Print: `"Created: ${WEEK_NOTE}"`

---

## Notes

- This skill reads only from `10 - Journal/Daily/` — no network calls, no connectors.
- The weekly archiving of processed daily notes is a separate future step (use `/archive`).
- Safe to invoke headless from launchd on Sunday.
