# /monthly-review — Summarize the month's weekly reports

Generates `10 - Journal/Monthly/YYYY-MM.md` from the weekly notes that fall within the current
calendar month. Intended to run at month-end. Idempotent.

---

## Steps

### 1. Set variables

```bash
VAULT_ROOT=$(pwd)
# HELMET_MONTH may be set by launchd_monthly.sh for catch-up runs
YEAR_MONTH="${HELMET_MONTH:-$(date +%Y-%m)}" # e.g. 2026-05
MONTH_NOTE="${VAULT_ROOT}/10 - Journal/Monthly/${YEAR_MONTH}.md"
WEEKLY_DIR="${VAULT_ROOT}/10 - Journal/Weekly"
```

### 2. Idempotency guard

```bash
[ -f "${MONTH_NOTE}" ] && echo "EXISTS" || echo "ABSENT"
```

If `${MONTH_NOTE}` **exists and is non-empty beyond a template skeleton**: print
`"Monthly note for ${YEAR_MONTH} already exists — skipping."` and **stop**.

### 3. Collect this month's weekly notes

List all files in `10 - Journal/Weekly/` matching `YYYY-WW.md` where the Monday of that ISO week
falls within `${YEAR_MONTH}`:

```bash
YEAR="${YEAR_MONTH%-*}"
MONTH="${YEAR_MONTH#*-}"

python3 - <<'PYEOF'
import os, datetime, glob, sys

year_month = os.environ.get('YEAR_MONTH', '')
year, month = map(int, year_month.split('-'))
weekly_dir = os.environ.get('WEEKLY_DIR', '')

matches = []
for f in sorted(glob.glob(f"{weekly_dir}/*.md")):
    stem = os.path.basename(f).replace('.md', '')  # e.g. 2026-22
    try:
        y, w = stem.split('-')
        monday = datetime.datetime.strptime(f'{y}-W{w}-1', '%G-W%V-%u').date()
        if monday.year == year and monday.month == month:
            matches.append(f)
    except Exception:
        pass

print('\n'.join(matches))
PYEOF
```

Export `YEAR_MONTH` and `WEEKLY_DIR` before running that block.

If no weekly notes found: print `"No weekly notes found for ${YEAR_MONTH}."` and stop.

### 4. Summarize

For each collected weekly note:
- Read the `## Highlights` section.
- Read the `## Completed Tasks` section.
- Read the `## Reflection` section (especially "What went well" and "Next week focus").

Compose the monthly summary with this structure:

```markdown
---
created: <current date>
source: monthly-review
trust: trusted
month: <YEAR_MONTH>
tags:
  - journal
  - monthly
---

# <YEAR_MONTH> — Monthly Review

## Summary
<3–7 sentence narrative of the month: themes, progress, blockers>

## Key Completions
<aggregated notable completed tasks / milestones across all weekly notes>

## Patterns & Reflection
- Recurring themes: 
- What worked: 
- What to change: 
- Next month focus: 

## Weeks Covered
<list of YYYY-WW files that fed this summary>
```

Keep the summary grounded in the weekly notes. Do not invent content.
Use the Sonnet model for summarization.

### 5. Write the monthly note

Write the composed content to `${MONTH_NOTE}`.

### 6. Log the event

```bash
bash "${VAULT_ROOT}/scripts/log_event.sh" \
  "monthly_review_created" "skill:monthly-review" "${MONTH_NOTE}" "ok"
```

### 7. Output

Print: `"Created: ${MONTH_NOTE}"`

---

## Notes

- Reads only from `10 - Journal/Weekly/`. No network calls, no connectors.
- Safe to invoke headless from launchd at month-end.
- If run mid-month, it summarizes only the complete weeks available — this is intentional.
