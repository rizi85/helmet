#!/usr/bin/env python3
"""
Deterministic field extraction for Helmet inbox items.

Input : path to a plain-text file (typically an OCR sidecar .txt)
Output: JSON with extracted fields and per-field confidence.

Regex-first; no network calls. The caller (process-inbox skill) decides
whether to make a Haiku fallback call for low-confidence fields.

trust: untrusted — output inherits the trust level of its source.
"""
import json
import re
import sys
from pathlib import Path


# ── Field extractors ──────────────────────────────────────────────────────────

def extract_date(text: str) -> dict:
    """Return the most likely document date."""
    patterns = [
        # ISO 8601  2026-05-31
        (r'\b(\d{4}-(?:0[1-9]|1[0-2])-(?:0[1-9]|[12]\d|3[01]))\b', "high"),
        # EU / Romanian  31.05.2026  or  31/05/2026
        (r'\b((?:0[1-9]|[12]\d|3[01])[./](?:0[1-9]|1[0-2])[./](?:19|20)\d{2})\b', "high"),
        # Long-form English  31 May 2026
        (
            r'\b(\d{1,2}\s+'
            r'(?:Jan(?:uary)?|Feb(?:ruary)?|Mar(?:ch)?|Apr(?:il)?|May|Jun(?:e)?|'
            r'Jul(?:y)?|Aug(?:ust)?|Sep(?:tember)?|Oct(?:ober)?|Nov(?:ember)?|Dec(?:ember)?)'
            r'\s+(?:19|20)\d{2})\b',
            "high",
        ),
    ]
    for pattern, confidence in patterns:
        m = re.search(pattern, text, re.IGNORECASE)
        if m:
            return {"value": m.group(1), "confidence": confidence}
    return {"value": None, "confidence": "low"}


def extract_total(text: str) -> dict:
    """Return the most likely monetary total."""
    # Labelled total line (highest confidence) — handles both "EUR 1,234.56" and "1,234.56 EUR"
    label = re.search(
        r'(?:total|amount\s+due|suma\s+de\s+plata|total\s+de\s+plata|'
        r'valoare\s+totala|grand\s+total)[:\s]+'
        r'((?:EUR|USD|RON|GBP|lei|ron|[€$£])\s*\d{1,3}(?:[.,]\d{3})*(?:[.,]\d{2})?'
        r'|\d{1,3}(?:[.,]\d{3})*(?:[.,]\d{2})?\s*(?:EUR|USD|RON|GBP|lei|ron))',
        text, re.IGNORECASE | re.MULTILINE,
    )
    if label:
        return {"value": label.group(1).strip(), "confidence": "high"}

    # Generic: symbol-prefixed amount
    sym = re.search(
        r'([€$£]\s*\d{1,3}(?:[.,]\d{3})*(?:[.,]\d{2})?)',
        text,
    )
    if sym:
        return {"value": sym.group(1).strip(), "confidence": "medium"}

    # Suffix currency code
    suf = re.search(
        r'(\d{1,3}(?:[.,]\d{3})*(?:[.,]\d{2})?\s*(?:EUR|USD|RON|GBP|lei|ron))\b',
        text, re.IGNORECASE,
    )
    if suf:
        return {"value": suf.group(1).strip(), "confidence": "medium"}

    return {"value": None, "confidence": "low"}


def extract_vendor(text: str) -> dict:
    """Best-effort vendor name via company-suffix regex."""
    # Named company (SRL, SA, LLC, Ltd, GmbH, Inc, …)
    m = re.search(
        r'\b([A-Z][A-Za-z0-9&\s.,\'-]{1,50}'
        r'(?:S\.R\.L\.|SRL|S\.A\.|SA|LLC|Ltd\.?|Limited|GmbH|Inc\.?|Corp\.?|PFA|SNC|SCS))\b',
        text,
    )
    if m:
        return {"value": m.group(0).strip(), "confidence": "medium"}

    # First substantive line (often sender header)
    for line in text.splitlines():
        line = line.strip()
        if len(line) > 5 and not re.match(r'^[\d\s/.,:\-]+$', line):
            return {"value": line[:80], "confidence": "low"}

    return {"value": None, "confidence": "low"}


def extract_iban(text: str) -> dict:
    """Extract an IBAN-pattern string (2-letter CC + 2 digits + up to 30 alphanum)."""
    for m in re.finditer(r'\b([A-Z]{2}\d{2}[A-Z0-9]{4,30})\b', text):
        candidate = m.group(1)
        if 15 <= len(candidate) <= 34:
            return {"value": candidate, "confidence": "high"}
    return {"value": None, "confidence": "low"}


def extract_invoice_number(text: str) -> dict:
    """Extract invoice / document reference number."""
    m = re.search(
        r'(?:invoice\s*(?:no|number|nr|#)?|factura\s*(?:nr)?|doc(?:ument)?\s*(?:no|#)?)[:\s#]+'
        r'([A-Z0-9\-/]{3,20})',
        text, re.IGNORECASE,
    )
    if m:
        return {"value": m.group(1).strip(), "confidence": "high"}
    return {"value": None, "confidence": "low"}


# ── Main ──────────────────────────────────────────────────────────────────────

def main() -> None:
    if len(sys.argv) < 2:
        print("Usage: extract_fields.py <text-file>", file=sys.stderr)
        sys.exit(1)

    text_path = Path(sys.argv[1])
    if not text_path.exists():
        print(f"File not found: {text_path}", file=sys.stderr)
        sys.exit(1)

    # Read at most 8000 chars — sufficient for a page of text, safe memory bound
    text = text_path.read_text(encoding="utf-8", errors="replace")[:8000]

    fields = {
        "date":           extract_date(text),
        "total":          extract_total(text),
        "vendor":         extract_vendor(text),
        "iban":           extract_iban(text),
        "invoice_number": extract_invoice_number(text),
    }

    # Flag if any high-priority field failed regex — caller may use Haiku fallback
    high_priority = ["date", "total"]
    needs_fallback = any(fields[f]["confidence"] == "low" for f in high_priority)

    result = {
        "source_file":         str(text_path),
        "trust":               "untrusted",
        "fields":              fields,
        "needs_haiku_fallback": needs_fallback,
    }

    print(json.dumps(result, indent=2, ensure_ascii=False))


if __name__ == "__main__":
    main()
