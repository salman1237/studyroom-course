#!/usr/bin/env python3
"""Validate content/grading/rules.json and golden_cases.json (docs/Exam_Engine_Spec.md).

Recomputes every golden case with an independent reference implementation (Decimal, half-up) and
checks the expected values and invariants. The app engines (Python app/domain/grading.py and Dart
lib/domain/grading.dart) must pass the same cases in their own test suites.

  python scripts/check_grading.py
Stdlib only. Exit 1 on any ERROR.
"""
from __future__ import annotations

import json
import sys
from decimal import ROUND_HALF_UP, Decimal
from pathlib import Path
from typing import Any

ROOT = Path(__file__).resolve().parent.parent
RULES = ROOT / "content/grading/rules.json"
GOLDEN = ROOT / "content/grading/golden_cases.json"
if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8")


def q(value: Decimal, places: int) -> str:
    return str(value.quantize(Decimal(1).scaleb(-places), rounding=ROUND_HALF_UP))


def grade(rules: dict[str, Any], inp: dict[str, Any]) -> dict[str, Any]:
    neg = Decimal(inp["negative_marking"])
    per = Decimal(rules["mark_per_correct"])
    bonus_mark = Decimal(rules["bonus_mark"])
    own = inp.get("mark_per_correct")  # a paper may give its own mark per right answer (F115); a bonus gives it too
    worth = Decimal(own) if own is not None else Decimal(1)
    if own is not None:
        per = bonus_mark = worth
    md, pd = rules["mark_decimals"], rules["percent_decimals"]
    answers: dict[str, str | None] = inp["answers"]
    total = Decimal(0)
    scored = 0
    counts = {"right": 0, "wrong": 0, "blank": 0, "bonus": 0, "held": 0}
    subj: dict[str, dict[str, Any]] = {}
    for item in inp["questions"]:
        s = subj.setdefault(item["subject"], {"mark": Decimal(0), "scored": 0, "right": 0, "wrong": 0, "blank": 0})
        choice = answers.get(item["id"])
        if item.get("held"):
            counts["held"] += 1
            continue
        scored += 1
        s["scored"] += 1
        if item.get("bonus") and item["answer"] is None:  # bonus only (rules bonus_without_key, Q-14)
            counts["bonus"] += 1
            total += bonus_mark
            s["mark"] += bonus_mark
            continue
        right = {item["answer"], *item.get("accepted", [])}  # several listed options: any is right (F104)
        outcome = "blank" if choice is None else ("right" if choice in right else "wrong")
        counts[outcome] += 1
        s[outcome] += 1
        if item.get("bonus"):
            counts["bonus"] += 1
            m = bonus_mark
        else:
            m = {"blank": Decimal(0), "right": per, "wrong": -neg}[outcome]
        total += m
        s["mark"] += m

    def pct(mark: Decimal, n: int) -> str:
        if n == 0:
            return q(Decimal(0), pd)
        return q(max(Decimal(0), mark / (Decimal(n) * worth) * 100), pd)

    return {
        "mark": q(total, md),
        "percent": pct(total, scored),
        "scored_total": scored,
        **({"full_marks": q(scored * worth, md)} if own is not None else {}),
        "counts": counts,
        "by_subject": {
            k: {"mark": q(v["mark"], md), "percent": pct(v["mark"], v["scored"]),
                "right": v["right"], "wrong": v["wrong"], "blank": v["blank"]}
            for k, v in subj.items()
        },
    }


def readiness(rules: dict[str, Any], inp: dict[str, Any]) -> int | None:
    r = rules["readiness"]
    mocks = [Decimal(x) for x in inp["mock_percents_oldest_first"]]
    if not mocks and r["null_until_first_mock"]:
        return None
    last = mocks[-r["last_mocks"]:]
    a = sum(last, Decimal(0)) / Decimal(len(last)) if last else Decimal(0)
    c = Decimal(inp["coverage_percent"])
    s = min(Decimal(100), Decimal(inp["minutes_last_7_days"]) / Decimal(r["minutes_for_full_consistency"]) * 100)
    w = r["weights"]
    val = Decimal(w["accuracy"]) * a + Decimal(w["coverage"]) * c + Decimal(w["consistency"]) * s
    return int(val.quantize(Decimal(1), rounding=ROUND_HALF_UP))


def main() -> int:
    errors: list[str] = []
    try:
        rules = json.loads(RULES.read_text(encoding="utf-8"))
        golden = json.loads(GOLDEN.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as e:
        print(f"ERROR  cannot read grading files: {e}\nWHY    grading has one source of truth\n"
              "FIX    restore content/grading/*.json from git")
        return 1
    if rules.get("schema") != "studyroom.grading/1":
        errors.append("rules.json: schema must be 'studyroom.grading/1'")
    if rules.get("bonus_without_key") != "bonus_only":
        errors.append("rules.json: bonus_without_key must be 'bonus_only' (Q-14)")
    if rules.get("multiple_keys") != "any_listed_is_right":
        errors.append("rules.json: multiple_keys must be 'any_listed_is_right' (F104)")
    if rules.get("paper_mark_per_correct") != "from_bundle_if_given":
        errors.append("rules.json: paper_mark_per_correct must be 'from_bundle_if_given' (F115)")
    if rules.get("precedence", [None])[0] != "held":
        errors.append("rules.json: 'held' must come first in precedence (held questions are never scored)")
    ids: set[str] = set()
    for case in golden.get("grading", []):
        cid = case.get("id", "?")
        if cid in ids:
            errors.append(f"duplicate case id {cid}")
        ids.add(cid)
        got = grade(rules, case["input"])
        exp = case["expected"]
        for key in ("mark", "percent", "scored_total", "full_marks", "counts", "by_subject"):
            if exp.get(key) != got.get(key):
                errors.append(f"{cid}: expected {key}={exp.get(key)!r}, reference gives {got.get(key)!r}")
        for item in case["input"]["questions"]:  # the engines refuse a bad list of right options (F104): so must a case
            opts = item.get("options", ["A", "B", "C", "D"])  # F105: A-D, or A-E on a five-option question
            if opts not in (["A", "B", "C", "D"], ["A", "B", "C", "D", "E"]):
                errors.append(f"{cid}: {item['id']} options must be A-D or A-E")
            picked = case["input"]["answers"].get(item["id"])
            if (item["answer"] is not None and item["answer"] not in opts) or (picked is not None and picked not in opts):
                errors.append(f"{cid}: {item['id']} answer or choice is not one of its options {opts}")
            acc = item.get("accepted")
            if acc is not None and (
                not isinstance(acc, list) or len(acc) < 2 or len(set(acc)) != len(acc)
                or not set(acc) <= set(opts) or item["answer"] not in acc
            ):
                errors.append(f"{cid}: {item['id']} accepted must be two or more distinct options including the answer")
        c = got["counts"]
        qs = case["input"]["questions"]
        keyless = sum(1 for x in qs if x.get("bonus") and x["answer"] is None and not x.get("held"))
        if c["right"] + c["wrong"] + c["blank"] + c["held"] + keyless != len(case["input"]["questions"]):
            errors.append(f"{cid}: counts don't add up to the number of questions")
    for case in golden.get("readiness", []):
        cid = case.get("id", "?")
        got = readiness(rules, case["input"])
        if case["expected"] != got:
            errors.append(f"{cid}: expected readiness {case['expected']!r}, reference gives {got!r}")
    if len(golden.get("grading", [])) < 10:
        errors.append("need at least 10 grading cases (docs/Exam_Engine_Spec.md §8)")
    if errors:
        print("\n".join(f"ERROR  {e}" for e in errors))
        print("WHY    Python and Dart engines are tested against these cases; a wrong case breaks both.")
        print("FIX    Use the grading-rules skill: fix the case (or the rule), re-run this script.")
        return 1
    print(f"grading: OK  ({len(golden.get('grading', []))} grading cases, {len(golden.get('readiness', []))} readiness cases)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
