# /daily-note — Generate today's daily note

Creates `10 - Journal/Daily/YYYY-MM-DD.md` from `templates/YYYY-MM-DD.md`.
Pulls forward unchecked tasks from yesterday's note.
Skips if today's note already exists and contains non-placeholder content.

---

## Steps

### 1. Set variables
```bash
TODAY=$(date +%Y-%m-%d)
VAULT_ROOT=$(pwd)
NOTE_PATH="${VAULT_ROOT}/10 - Journal/Daily/${TODAY}.md"
TEMPLATE_PATH="${VAULT_ROOT}/templates/YYYY-MM-DD.md"
```

### 2. Idempotency guard
Check whether `${NOTE_PATH}` exists.

```bash
[ -f "${NOTE_PATH}" ] && echo "EXISTS" || echo "ABSENT"
```

- If it **exists** and its content goes beyond template placeholders (i.e. it contains lines that
  are neither blank, YAML frontmatter, nor the literal strings `{{DATE}}`, `{{PULLED_TASKS}}`,
  `<!-- Placeholder`, or section headings from the template): output
  `"Daily note for ${TODAY} already exists and has been edited — skipping."` and **stop**.
- If it **exists** but appears to be an unmodified template copy: proceed (overwrite is safe).
- If it **does not exist**: proceed.

### 3. Pull forward unchecked tasks from yesterday

```bash
YESTERDAY=$(date -v-1d +%Y-%m-%d)           # macOS date math
YESTERDAY_NOTE="${VAULT_ROOT}/10 - Journal/Daily/${YESTERDAY}.md"
```

If `${YESTERDAY_NOTE}` exists, extract unchecked tasks:
```bash
PULLED=$(rg --no-filename '^\- \[ \]' "${YESTERDAY_NOTE}" 2>/dev/null || true)
```

If `${PULLED}` is empty or yesterday's note does not exist, set:
```
PULLED="_No unchecked tasks carried forward._"
```

### 4. Generate the note

Read `${TEMPLATE_PATH}` and perform these exact substitutions (preserve all other lines verbatim):
- `{{DATE}}`         → `${TODAY}` (every occurrence)
- `{{PULLED_TASKS}}` → the value of `${PULLED}`

### 5. Write the note

Write the substituted content to `${NOTE_PATH}`.

Ensure YAML frontmatter sets:
```yaml
created: <today's date>
source: daily-note
trust: trusted
```

### 6. Log the event

```bash
bash "${VAULT_ROOT}/scripts/log_event.sh" \
  "daily_note_created" "skill:daily-note" "${NOTE_PATH}" "ok"
```

### 7. Output

Print: `"Created: ${NOTE_PATH}"`

---

## Error conditions

- Template missing at `${TEMPLATE_PATH}`: abort with a clear error; do not create a blank note.
- `scripts/log_event.sh` missing: warn but do not abort the skill.

---

## Notes

- Calendar and email sections are marked `<!-- Placeholder -->` until connectors are wired.
- Do not call any external API or connector. All data comes from the local vault.
- This skill is safe to invoke headless from launchd (`claude -p "/daily-note"`).
