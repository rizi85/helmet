#!/usr/bin/env bash
# OCR pipeline for Helmet inbox items.
# Adds a searchable text layer to PDFs (in-place) and writes a .txt sidecar.
# For images, runs tesseract and writes a .txt sidecar.
# Idempotent: skips if sidecar already exists.
# Never makes network calls.
set -euo pipefail

VAULT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
INPUT_PATH="${1:?Usage: ocr.sh <path-to-file>}"

# Resolve to absolute path
INPUT_PATH="$(cd "$(dirname "$INPUT_PATH")" && pwd)/$(basename "$INPUT_PATH")"

EXT="$(printf '%s' "${INPUT_PATH##*.}" | tr '[:upper:]' '[:lower:]')"
SIDECAR="${INPUT_PATH%.*}.txt"

# ── Idempotency guard ─────────────────────────────────────────────────────────
if [ -f "$SIDECAR" ] && [ -s "$SIDECAR" ]; then
  echo "sidecar exists, skipping: $(basename "$SIDECAR")"
  exit 0
fi

# ── Process by type ───────────────────────────────────────────────────────────
case "$EXT" in

  pdf)
    if ! command -v ocrmypdf &>/dev/null; then
      echo "WARNING: ocrmypdf not found — skipping PDF OCR" >&2
      exit 0
    fi
    echo "OCR [pdf]: $(basename "$INPUT_PATH")"

    TMP_PDF="$(mktemp "${TMPDIR:-/tmp}/helmet_ocr_XXXXX.pdf")"
    trap 'rm -f "$TMP_PDF"' EXIT

    ocrmypdf \
      --skip-text \
      --sidecar "$SIDECAR" \
      --quiet \
      "$INPUT_PATH" "$TMP_PDF"

    # Overwrite original with OCR'd version (adds searchable text layer only)
    mv "$TMP_PDF" "$INPUT_PATH"
    trap - EXIT
    ;;

  jpg|jpeg|png|tiff|tif|bmp)
    if ! command -v tesseract &>/dev/null; then
      echo "WARNING: tesseract not found — skipping image OCR" >&2
      exit 0
    fi
    echo "OCR [image]: $(basename "$INPUT_PATH")"

    # tesseract writes to stdout; redirect to sidecar
    tesseract "$INPUT_PATH" stdout -l eng --dpi 300 2>/dev/null > "$SIDECAR"
    ;;

  txt|md)
    # Already text — copy as sidecar for uniform downstream processing
    cp "$INPUT_PATH" "$SIDECAR"
    echo "text file, sidecar created: $(basename "$SIDECAR")"
    ;;

  *)
    echo "INFO: unsupported type '${EXT}' — no OCR sidecar created" >&2
    exit 0
    ;;
esac

# ── Validate output ───────────────────────────────────────────────────────────
if [ ! -s "$SIDECAR" ]; then
  echo "WARNING: OCR produced empty sidecar for $(basename "$INPUT_PATH")" >&2
  rm -f "$SIDECAR"
  exit 1
fi

bash "${VAULT_ROOT}/scripts/log_event.sh" \
  "ocr_completed" "scripts/ocr.sh" "$INPUT_PATH" "ok"

echo "sidecar: $(basename "$SIDECAR") ($(wc -c < "$SIDECAR") bytes)"
