#!/usr/bin/env python3
"""EN/BN parity for the Flutter ARB files (Rule C1).

  python scripts/check_l10n.py

Checks apps/mobile/lib/l10n/app_en.arb and app_bn.arb: same message keys, no empty values,
placeholders match. Skips (exit 0) until the mobile app is scaffolded (F005). Stdlib only.
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
L10N = ROOT / "apps/mobile/lib/l10n"
if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8")


def load(name: str) -> dict[str, str]:
    data = json.loads((L10N / name).read_text(encoding="utf-8"))
    return {k: v for k, v in data.items() if not k.startswith("@")}


def placeholders(text: str) -> set[str]:
    """The argument names of an ICU message, those inside plural and select branches included; never a branch's own
    words ("one{day} other{days}" has no argument)."""
    names: set[str] = set()

    def closing(start: int) -> int:
        depth = 0
        for i in range(start, len(text)):
            depth += {"{": 1, "}": -1}.get(text[i], 0)
            if depth == 0:
                return i
        return len(text)

    def message(start: int, end: int) -> None:
        i = start
        while i < end:
            if text[i] != "{":
                i += 1
                continue
            stop = closing(i)
            name, _, rest = text[i + 1 : stop].partition(",")
            names.add(name.strip())
            if rest:  # {count, plural, one{…} other{…}}: each branch is a message of its own
                j = i
                while (j := text.find("{", j + 1, stop)) != -1:
                    branch = closing(j)
                    message(j + 1, branch)
                    j = branch
            i = stop + 1

    message(0, len(text))
    return names


def main() -> int:
    en_p, bn_p = L10N / "app_en.arb", L10N / "app_bn.arb"
    if not en_p.exists() and not bn_p.exists():
        print("l10n: SKIP (apps/mobile not scaffolded yet, F005)")
        return 0
    errors: list[str] = []
    if not en_p.exists() or not bn_p.exists():
        errors.append("both app_en.arb and app_bn.arb must exist")
    else:
        en, bn = load("app_en.arb"), load("app_bn.arb")
        for k in sorted(set(en) - set(bn)):
            errors.append(f"'{k}' is in app_en.arb but missing from app_bn.arb")
        for k in sorted(set(bn) - set(en)):
            errors.append(f"'{k}' is in app_bn.arb but missing from app_en.arb")
        for k in sorted(set(en) & set(bn)):
            if not str(en[k]).strip() or not str(bn[k]).strip():
                errors.append(f"'{k}' has an empty value")
            elif placeholders(str(en[k])) != placeholders(str(bn[k])):
                errors.append(f"'{k}' placeholders differ: en {sorted(placeholders(str(en[k])))} vs bn {sorted(placeholders(str(bn[k])))}")
    if errors:
        print("\n".join(f"ERROR  {e}" for e in errors))
        print("WHY    Rule C1: every user-facing string exists in English and Bangla.")
        print("FIX    Add the missing key/translation, run `flutter gen-l10n`, and list drafted Bangla in PROGRESS.md 'BN to review'.")
        return 1
    print(f"l10n: OK  ({len(load('app_en.arb'))} keys in EN and BN)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
