#!/usr/bin/env python3
"""Validate content/figures/ (F106, F107, D-083): figures for "figure in the original paper" questions.

  python scripts/check_figures.py

Every manifest entry names a file inside content/figures/ (png, jpg, webp or svg, at most 400 KB, its content of
its type), an https `source` and a `checked` note saying how it was matched to the question; every figure file is in
the manifest; an svg is one <svg> element with no script, link, foreign object or event attribute. Standard library
only, so it can't run the importer's HTML cleaner: the importer (app/importer/bundle.py) also refuses an svg the
cleaner would change at all, and tests/importer/test_bundle.py loads every committed figure through it.
Exit 1 on any ERROR.
"""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FIGURES = ROOT / "content/figures"
MANIFEST = FIGURES / "manifest.json"
TYPES = {".png": b"\x89PNG\r\n\x1a\n", ".jpg": b"\xff\xd8\xff", ".jpeg": b"\xff\xd8\xff", ".webp": b"RIFF", ".svg": b""}
MAX_BYTES = 400_000
NOTE_CODE = re.compile(r"[A-Z]{2,6}_[A-Z]{1,4}_[0-9]{4}-[0-9]{2}(_[A-Z0-9]+)*")
UNSAFE_SVG = re.compile(r"<\s*(script|foreignobject|a|iframe|image|use)\b|\son[a-z]+\s*=|javascript:|href\s*=", re.I)
if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8")


def check(root: Path = FIGURES) -> tuple[list[str], int]:
    errors: list[str] = []
    manifest = root / "manifest.json"
    if not manifest.exists():
        return [f"{manifest.relative_to(root.parent.parent)} is missing (an empty {{}} is fine)"], 0
    try:
        data = json.loads(manifest.read_text(encoding="utf-8"))
    except json.JSONDecodeError as exc:
        return [f"manifest.json is not JSON: {exc}"], 0
    if not isinstance(data, dict):
        return ["manifest.json must hold an object: note code → question id → entry"], 0
    listed: set[Path] = set()
    count = 0
    for code, entries in data.items():
        if not NOTE_CODE.fullmatch(code) or not isinstance(entries, dict):
            errors.append(f"{code}: not a note code mapping question ids to entries")
            continue
        for qid, entry in entries.items():
            count += 1
            where = f"{code} {qid}"
            if not isinstance(entry, dict):
                errors.append(f"{where}: entry must be an object")
                continue
            file, source, checked = entry.get("file"), entry.get("source"), entry.get("checked")
            if not isinstance(source, str) or not source.startswith("https://"):
                errors.append(f"{where}: `source` must be the https link the figure came from")
            if not isinstance(checked, str) or not checked.strip():
                errors.append(f"{where}: `checked` must say how it was matched to the stem, options and key")
            if not isinstance(file, str):
                errors.append(f"{where}: `file` is missing")
                continue
            path = (root / file).resolve()
            if root.resolve() not in path.parents or not path.is_file():
                errors.append(f"{where}: {file} is not a file inside content/figures")
                continue
            listed.add(path)
            suffix = path.suffix.lower()
            if suffix not in TYPES:
                errors.append(f"{where}: {file} must be png, jpg, webp or svg")
                continue
            body = path.read_bytes()
            if not 0 < len(body) <= MAX_BYTES:
                errors.append(f"{where}: {file} must be 1 B to {MAX_BYTES // 1000} KB")
            if suffix == ".svg":
                text = body.decode("utf-8", errors="replace").strip()
                if not (text.startswith("<svg") and text.endswith("</svg>")) or text.count("<svg") != 1:
                    errors.append(f"{where}: {file} must be one <svg>…</svg> element")
                if UNSAFE_SVG.search(text):
                    errors.append(f"{where}: {file} has a script, link, image, foreign object or event attribute")
            elif not body.startswith(TYPES[suffix]) or (suffix == ".webp" and body[8:12] != b"WEBP"):
                errors.append(f"{where}: {file} is not a {suffix[1:]} file (its content, not its name)")
    for path in sorted(p for p in root.rglob("*") if p.is_file() and p.suffix.lower() in TYPES):
        if path.resolve() not in listed:
            errors.append(f"{path.relative_to(root)} is not in manifest.json (an unchecked figure)")
    return errors, count


def main() -> int:
    errors, count = check()
    if errors:
        print("\n".join(f"ERROR  {e}" for e in errors))
        print("WHY    a figure decides how a question is read; each one must say where it came from and how it was checked.")
        print("FIX    see content/figures/README.md")
        return 1
    print(f"figures: OK  ({count} figure(s))")
    return 0


if __name__ == "__main__":
    sys.exit(main())
