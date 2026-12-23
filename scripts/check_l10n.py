#!/usr/bin/env python3
"""EN/BN parity for the Flutter ARB files (Rule C1).

  python scripts/check_l10n.py

Checks apps/mobile/lib/l10n/app_en.arb and app_bn.arb: same message keys, no empty values,
placeholders match. Skips (exit 0) until the mobile app is scaffolded (F005). Stdlib only.
"""
from __future__ import annotations

import json
import re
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
    return set(re.findall(r"\{(\w+)", text))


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
