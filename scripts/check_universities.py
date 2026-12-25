#!/usr/bin/env python3
"""Check the university admission guide's data in content/universities/ (FR-21, F075, Q-36).

  python scripts/check_universities.py               coverage and sourcing rules, then course-service's validator
                                                     (`app.importer guide --check`)
  python scripts/check_universities.py --no-schema   coverage and sourcing rules only (standard library only)

The schema itself (every section sourced, dates, bounds) is apps/backend/app/modules/universities/document.py; this
script checks what a schema can't: that the guide covers every public university and the main admission tests, that
no fact comes from a third-party admission portal, and that sources are recent. Exit 1 on any ERROR.
"""

from __future__ import annotations

import argparse
import json
import shutil
import subprocess
import sys
from datetime import date
from pathlib import Path
from typing import Any
from urllib.parse import urlparse

ROOT = Path(__file__).resolve().parent.parent
GUIDE = ROOT / "content/universities"
if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8")

# Every public university (UGC's list as Wikipedia gives it, 2026-12-25), by its id in the guide. Shariatpur
# Agricultural University is left out until a source describes it (no article, no website found).
PUBLIC = set(
    """DU RU CU JU IU KU JNU COU JKKNIU BUP BRUR BU RUB NKU KGU MU TU NAU UB NU BOU DCU IAU
    SUST HSTU MBSTU PSTU NSTU JUST PUST GSTU RMSTU JSTU CSTU SSTU LSTU PRSTU SAUST NGSTU
    BUET MIST RUET KUET CUET DUET BAU GAU SBAU SAU KAU HAU KURIAU CVASU BUTEX BMARU UFTB AAUB
    BMU CMU RMU SMU KMU""".split()
)
# How the main admission tests admit (sources: the GST and agricultural cluster pages, the list of admission tests).
EXPECTED_TEST = {
    **{u: "own" for u in "DU RU CU JU JNU KU BUP COU BUET KUET CUET RUET SUST HSTU".split()},
    **{
        u: "gst"
        for u in """IU BU GSTU NSTU BRUR JKKNIU PUST JUST MBSTU NKU PSTU JSTU RUB UFTB RMSTU PRSTU SSTU KGU CSTU
        NAU MU TU UB""".split()
    },
    **{u: "agricultural" for u in "BAU SBAU GAU SAU CVASU KAU HAU KURIAU".split()},
}
MIN_PRIVATE = 100
# Third-party admission portals: a pointer to where to look, never a source (Q-36).
PORTALS = ("talukdaracademy.com.bd",)
STALE_DAYS = 400


def load(directory: Path) -> tuple[dict[str, dict[str, Any]], list[str]]:
    docs: dict[str, dict[str, Any]] = {}
    errors: list[str] = []
    for path in sorted(directory.glob("*.json")):
        try:
            docs[path.stem] = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError) as e:
            errors.append(f"{path.name}: not readable JSON ({e})")
    return docs, errors


def check(docs: dict[str, dict[str, Any]], today: date) -> tuple[list[str], list[str]]:
    """(errors, warnings) for the guide's documents, keyed by file stem."""
    errors: list[str] = []
    warnings: list[str] = []
    for uid in sorted(PUBLIC - docs.keys()):
        errors.append(f"{uid}.json: missing (every public university is in the guide)")
    for uid, doc in sorted(docs.items()):
        profile = doc.get("profile") or {}
        ownership = profile.get("ownership")
        if uid in PUBLIC and ownership != "public":
            errors.append(f"{uid}.json: ownership is {ownership!r}, expected 'public'")
        if uid not in PUBLIC and ownership == "public":
            errors.append(f"{uid}.json: a public university not in the coverage list (add it to PUBLIC)")
        expected = EXPECTED_TEST.get(uid)
        if expected and profile.get("admission_test") != expected:
            errors.append(f"{uid}.json: admission_test is {profile.get('admission_test')!r}, expected {expected!r}")
        for source in doc.get("sources") or []:
            host = urlparse(str(source.get("url", ""))).hostname or ""
            if any(host == p or host.endswith("." + p) for p in PORTALS):
                errors.append(f"{uid}.json: source {source.get('id')!r} is a third-party admission portal ({host})")
            try:
                age = (today - date.fromisoformat(str(source.get("checked")))).days
            except ValueError:
                continue  # the schema check reports a bad date
            if age > STALE_DAYS:
                warnings.append(f"{uid}.json: source {source.get('id')!r} last checked {age} days ago")
        name = doc.get("name") or {}
        if name.get("bn") == name.get("en"):
            warnings.append(f"{uid}.json: no Bangla name collected yet (shows the English name)")
        short = doc.get("short_name") or {}
        if short and short.get("bn") == short.get("en"):
            warnings.append(f"{uid}.json: no Bangla short name collected yet (shows the English one)")
        address = (doc.get("location") or {}).get("address") or {}
        if address and str(address.get("bn", "")).count(",") < str(address.get("en", "")).count(","):
            warnings.append(f"{uid}.json: the Bangla address gives less detail than the English one")
    private = sum(1 for d in docs.values() if (d.get("profile") or {}).get("ownership") == "private")
    if private < MIN_PRIVATE:
        errors.append(f"only {private} private universities (expected at least {MIN_PRIVATE})")
    return errors, warnings


def schema_check(directory: Path) -> int:
    uv = shutil.which("uv") or str(Path.home() / ".local/bin/uv")
    cmd = [uv, "run", "python", "-m", "app.importer", "guide", "--check", "--dir", str(directory.resolve())]
    return subprocess.run(cmd, cwd=ROOT / "apps/backend", check=False).returncode


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--no-schema", action="store_true", help="skip course-service's schema validator")
    parser.add_argument("--dir", type=Path, default=GUIDE)
    args = parser.parse_args(argv)
    docs, errors = load(args.dir)
    more, warnings = check(docs, date.today())
    errors += more
    if not args.no_schema and schema_check(args.dir) != 0:
        errors.append("the schema check failed (see above)")
    counted = {
        "no Bangla name": "universities have no Bangla name yet (they show the English name)",
        "no Bangla short name": "universities have no Bangla short name yet (they show the English one)",
        "Bangla address gives less detail": "Bangla addresses give less detail than the English ones",
    }
    for w in warnings:
        if not any(k in w for k in counted):
            print(f"WARN  {w}")
    for key, what in counted.items():
        n = sum(1 for w in warnings if key in w)
        if n:
            print(f"WARN  {n} {what}")
    for e in errors:
        print(f"ERROR {e}")
    if errors:
        print("WHY   the guide must cover every public university and the main tests, from citable sources (Q-36).")
        print("FIX   add or correct the file in content/universities/ (see its README.md).")
        return 1
    public = sum(1 for d in docs.values() if (d.get("profile") or {}).get("ownership") == "public")
    print(f"universities: {len(docs)} files ({public} public, {len(docs) - public} private) cover the guide")
    return 0


if __name__ == "__main__":
    sys.exit(main())
