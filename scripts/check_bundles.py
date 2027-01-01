#!/usr/bin/env python3
"""Validate question-set bundles in content/bundles/ (docs/Content_Pipeline.md §3).

  python scripts/check_bundles.py                 validate every bundle (0 bundles is OK before F015)
  python scripts/check_bundles.py --require-demo  also require a bundle for every set in content/catalog/demo_sets.json

Mirrors content/catalog/bundle.schema.json with the standard library only, plus content rules:
answer keys A-D (null only on a held/bonus question), unique ids, subjects from content/catalog/subjects.json, safe HTML subset.
Exit 1 on any ERROR.
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path
from typing import Any

ROOT = Path(__file__).resolve().parent.parent
BUNDLES = ROOT / "content/bundles"
FILE_PAPERS = ROOT / "content/file_papers"  # F115: papers of our own file
SUBJECTS = ROOT / "content/catalog/subjects.json"
DEMO = ROOT / "content/catalog/demo_sets.json"
if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8")

REQUIRED = ("schema", "note_code", "release", "source_hash", "university", "unit", "academic_year", "language",
            "duration_min", "negative_marking", "source", "subjects", "questions")
Q_REQUIRED = ("id", "num", "subject", "stem", "options", "answer", "explanation", "held")
NOTE_CODE = re.compile(r"[A-Z]{2,6}_[A-Z]{1,4}_[0-9]{4}-[0-9]{2}(_[A-Z0-9]+)*")
UNSAFE = [
    (re.compile(r"<\s*script", re.I), "a <script> tag"),
    (re.compile(r"<[^<>]*\son[a-z]+\s*=", re.I), "an inline event attribute (onclick= ...)"),  # inside a tag only
    (re.compile(r"(src|href)\s*=\s*['\"]?\s*(https?:|javascript:)", re.I), "an external URL or javascript: link"),
    (re.compile(r"<\s*(iframe|object|embed|style|link)\b", re.I), "a disallowed tag"),
]


def rich_errors(where: str, value: Any) -> list[str]:
    if not isinstance(value, dict) or not isinstance(value.get("html"), str):
        return [f"{where}: must be an object with an 'html' string"]
    out = []
    extra = set(value) - {"html", "latex_ok"}
    if extra:
        out.append(f"{where}: unexpected keys {sorted(extra)}")
    if not isinstance(value.get("latex_ok"), bool):
        out.append(f"{where}: latex_ok must be true/false")
    for rx, what in UNSAFE:
        if rx.search(value["html"]):
            out.append(f"{where}: contains {what}")
    return out


def check_bundle(path: Path, subject_ids: set[str]) -> list[str]:
    try:
        b = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as e:
        return [f"{path.name}: not valid JSON ({e})"]
    errs = [f"{path.name}: missing '{k}'" for k in REQUIRED if k not in b]
    if errs:
        return errs
    name = path.name
    if b["schema"] != "studyroom.bundle/1":
        errs.append(f"{name}: schema must be 'studyroom.bundle/1'")
    expected_name = f"{b['note_code']}@{b['release']}.json"
    if name != expected_name:
        errs.append(f"{name}: file name must be {expected_name}")
    if not re.fullmatch(r"v[0-9]+(-[0-9]{4}-[0-9]{2}-[0-9]{2})?(-f[0-9a-f]{8})?", str(b["release"])):
        errs.append(f"{name}: release '{b['release']}' must look like v2-2026-12-13")
    if not re.fullmatch(r"sha256:[0-9a-f]{64}", str(b["source_hash"])):
        errs.append(f"{name}: source_hash must be sha256:<64 hex>")
    twin = b.get("twin_note_code")
    if twin is not None and not (isinstance(twin, str) and NOTE_CODE.fullmatch(twin) and twin != b["note_code"]):
        errs.append(f"{name}: twin_note_code {twin!r} must be another set's note code or null")
    if not NOTE_CODE.fullmatch(str(b["note_code"])):
        errs.append(f"{name}: note_code {b['note_code']!r} is not like DU_A_2025-26")
    if b["language"] not in ("bn", "en"):
        errs.append(f"{name}: language must be bn or en")
    if not isinstance(b["duration_min"], int) or not 1 <= b["duration_min"] <= 300:
        errs.append(f"{name}: duration_min must be an integer 1-300 (from the set, never assumed)")
    if not isinstance(b["negative_marking"], (int, float)) or not 0 <= b["negative_marking"] <= 1:
        errs.append(f"{name}: negative_marking must be between 0 and 1")
    own = b.get("mark_per_correct")  # F115: only a paper that gives other than 1 mark per right answer
    if own is not None and (isinstance(own, bool) or not isinstance(own, (int, float)) or not 0 < own <= 10
                            or round(own, 2) != own):
        errs.append(f"{name}: mark_per_correct must be above 0, at most 10, with at most 2 decimal places")
    for key in ("academic_year", "source", *(k for k in ("rules_source",) if k in b)):
        if not isinstance(b[key], dict) or not {"en", "bn"} <= set(b[key]):
            errs.append(f"{name}: {key} needs en and bn")
    unknown = set(b["subjects"]) - subject_ids
    if unknown:
        errs.append(f"{name}: subjects {sorted(unknown)} are not in content/catalog/subjects.json")
    ids: set[str] = set()
    for i, q in enumerate(b["questions"], 1):
        where = f"{name} q#{i}"
        missing = [k for k in Q_REQUIRED if k not in q]
        if missing:
            errs.append(f"{where}: missing {missing}")
            continue
        where = f"{name} {q['id']}"
        if q["id"] in ids:
            errs.append(f"{where}: duplicate question id")
        ids.add(q["id"])
        keys = sorted(q["options"]) if isinstance(q["options"], dict) else []
        opts = set(keys) if keys in (["A", "B", "C", "D"], ["A", "B", "C", "D", "E"]) else {"A", "B", "C", "D"}
        if q["answer"] is None:
            if q.get("held") is not True and q.get("bonus_reason") is None:
                errs.append(f"{where}: answer is null but the question is neither held nor bonus (D-018)")
        elif q["answer"] not in opts:
            errs.append(f"{where}: answer must be one of its options (or null on a held/bonus question), got {q['answer']!r}")
        if "not_scored" in q and q["not_scored"] not in ("figure_missing", "display_broken", "blank_option"):
            errs.append(f"{where}: not_scored must be figure_missing, display_broken or blank_option (F106)")
        if "accepted" in q:  # F104: several right options, the answer among them
            acc = q["accepted"]
            if (
                not isinstance(acc, list) or len(acc) < 2 or len(set(map(str, acc))) != len(acc)
                or not set(acc) <= opts or q["answer"] not in acc
            ):
                errs.append(f"{where}: accepted must list two or more distinct options of the question including the answer")
        if keys not in (["A", "B", "C", "D"], ["A", "B", "C", "D", "E"]):  # F105: A-E on a five-option question
            errs.append(f"{where}: options must have exactly A, B, C, D (or A-E)")
        else:
            for k, v in q["options"].items():
                errs += rich_errors(f"{where} option {k}", v)
        errs += rich_errors(f"{where} stem", q["stem"])
        if q["explanation"] is not None:
            errs += rich_errors(f"{where} explanation", q["explanation"])
        if not isinstance(q["held"], bool):
            errs.append(f"{where}: held must be true/false")
        if q["subject"] not in b["subjects"]:
            errs.append(f"{where}: subject '{q['subject']}' is not in the bundle's subjects list")
        if q.get("svg") and re.search(r"<\s*script|\son[a-z]+\s*=", q["svg"], re.I):
            errs.append(f"{where}: svg contains script or event attributes")
    return errs


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--require-demo", action="store_true")
    a = ap.parse_args()
    subject_ids = set(json.loads(SUBJECTS.read_text(encoding="utf-8"))["subjects"])
    files = sorted(p for p in BUNDLES.glob("*.json")) if BUNDLES.exists() else []
    files += sorted(FILE_PAPERS.glob("*.json"))
    errors: list[str] = []
    for f in files:
        errors += check_bundle(f, subject_ids)
    if a.require_demo:
        demo = json.loads(DEMO.read_text(encoding="utf-8"))
        have = {f.name.split("@", 1)[0] for f in files}
        for s in demo["sets"]:
            if s["note_code"] not in have:
                errors.append(f"demo set {s['note_code']} has no bundle in content/bundles/")
    if errors:
        print("\n".join(f"ERROR  {e}" for e in errors))
        print("WHY    The app grades and renders straight from these bundles; a bad bundle means wrong marks or broken screens.")
        print("FIX    Re-run the importer (uv run python -m app.importer import --demo --write-bundles); never hand-edit a bundle (Rule A1).")
        return 1
    note = " (none imported yet; F015 adds them)" if not files else ""
    print(f"bundles: OK  ({len(files)} bundle(s){note})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
