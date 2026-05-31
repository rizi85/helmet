# /archive — Guarded file move helper

Moves a file from its current location to a destination inside `50 - Archive/`.
Guards: source must exist, destination must not exist (no clobber), basename is preserved
so Obsidian `[[wikilink]]` resolution continues to work.

Usage (interactive): `/archive`  — will prompt for source and destination.
Usage (programmatic): called by other skills passing SOURCE and DEST as context.

---

## Steps

### 1. Determine source and destination

If SOURCE and DEST are already provided as arguments or in context, use them.
Otherwise, prompt:
- `"Source file path (relative to vault root or absolute):"`
- `"Destination path (relative to vault root or absolute; must be inside 50 - Archive/):"`

```bash
VAULT_ROOT=$(pwd)
SOURCE="${SOURCE_ARG}"       # resolved absolute path
DEST="${DEST_ARG}"           # resolved absolute path
```

Resolve relative paths to absolute using `${VAULT_ROOT}` as base.

### 2. Pre-move guards

**Guard A — source exists:**
```bash
[ -f "${SOURCE}" ] || { echo "ERROR: source does not exist: ${SOURCE}"; exit 1; }
```

**Guard B — destination does not exist (no clobber):**
```bash
[ -e "${DEST}" ] && { echo "ERROR: destination already exists (would clobber): ${DEST}"; exit 1; }
```

**Guard C — destination is inside 50 - Archive/:**
```bash
ARCHIVE_DIR="${VAULT_ROOT}/50 - Archive"
[[ "${DEST}" == "${ARCHIVE_DIR}"* ]] || {
  echo "ERROR: destination must be inside 50 - Archive/: ${DEST}"
  exit 1
}
```

**Guard D — basename is preserved (Obsidian link safety):**
```bash
SRC_BASENAME="$(basename "${SOURCE}")"
DEST_BASENAME="$(basename "${DEST}")"
[ "${SRC_BASENAME}" = "${DEST_BASENAME}" ] || {
  echo "ERROR: basename must be unchanged. source='${SRC_BASENAME}' dest='${DEST_BASENAME}'"
  echo "Obsidian [[wikilinks]] resolve by filename — renaming during archive breaks them."
  exit 1
}
```

**Guard E — no path-style wikilinks in the file:**
```bash
if rg --quiet '\[\[.*\/.*\]\]' "${SOURCE}" 2>/dev/null; then
  echo "WARNING: file contains path-style wikilinks ([[folder/note]]). These may break after move."
  echo "Convert to shortest-basename links before archiving."
  # Warn but do not abort — let the human decide.
fi
```

### 3. Create destination directory

```bash
mkdir -p "$(dirname "${DEST}")"
```

### 4. Move the file

```bash
mv "${SOURCE}" "${DEST}"
```

### 5. Log the event

```bash
bash "${VAULT_ROOT}/scripts/log_event.sh" \
  "file_archived" "skill:archive" "${SOURCE} → ${DEST}" "ok"
```

### 6. Output

Print:
```
Archived: <SOURCE_BASENAME>
  from: <SOURCE>
    to: <DEST>
```

---

## Error conditions

- Any guard failure: print the error message, do **not** move the file, exit non-zero.
- `scripts/log_event.sh` missing: warn but do not block the move.
- Never use `--force` or `-f` with `mv`.

---

## Notes

- This skill is the **only** sanctioned way to move files into `50 - Archive/`. Other skills
  call it rather than calling `mv` directly.
- The basename-preservation rule is the key invariant: Obsidian resolves `[[YYYY-MM-DD]]` by
  filename regardless of folder, so moving a file never breaks links as long as the name is
  unchanged.
- Folders inside `50 - Archive/` mirror the source structure:
  - `00 - Inbox` items → `50 - Archive/Inbox/`
  - Project/area items → `50 - Archive/Work/`
