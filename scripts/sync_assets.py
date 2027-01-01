"""Copy grading files, the demo catalogue and demo bundles into the app, or check the copies (F007, F032).

Also copies content/grading/rules.json to apps/backend/app/domain/rules.json: the course-service image ships only
`app/`, and server grading (F020) must use the same rules as the app (D-026).

    python scripts/sync_assets.py sync    # write apps/mobile/assets/{grading,catalog,demo}; remove copies without a source
    python scripts/sync_assets.py check   # fail if a copy is missing, differs, or has no source

Fails closed: the expected file list is built (and validated) before anything is deleted or compared, so a missing or
malformed content/catalog/demo_sets.json is an error, never "no demo sets". Every file in the copy folders except
.gitkeep must have a source: the app bundles the whole folders (pubspec `assets:`), so a stray file would ship.
"""

import argparse
import json
import shutil
import sys
from glob import escape
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
KEEP = ".gitkeep"


class SyncError(Exception):
    pass


def _fail(problem: str, why: str, fix: str) -> SyncError:
    return SyncError(f"ERROR  {problem}\nWHY    {why}\nFIX    {fix}")


def demo_codes(root: Path) -> list[str]:
    path = root / "content" / "catalog" / "demo_sets.json"
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, UnicodeDecodeError, json.JSONDecodeError) as exc:
        raise _fail(
            f"cannot read {path.relative_to(root)} ({type(exc).__name__})",
            "The demo sets decide which bundles the app ships; guessing 'none' would remove them all.",
            "Fix the file (it lists {\"sets\": [{\"note_code\": ...}]}), then run this again.",
        ) from None
    sets = data.get("sets") if isinstance(data, dict) else None
    if not isinstance(sets, list) or not sets:
        raise _fail(
            f'{path.relative_to(root)} has no "sets" list',
            "The demo sets decide which bundles the app ships; an empty list would remove them all.",
            'Add the demo sets as {"sets": [{"note_code": "DU_A_2025-26"}, ...]}.',
        )
    codes = []
    for entry in sets:
        code = entry.get("note_code") if isinstance(entry, dict) else None
        if not isinstance(code, str) or not code.strip():
            raise _fail(
                f"{path.relative_to(root)}: a set has no note_code",
                "Every demo set needs its note_code to find its bundle.",
                "Give each entry a note_code.",
            )
        codes.append(code)
    return codes


def ranked_codes(root: Path) -> list[str]:
    """The ranked-only note codes (F050), validated: a malformed file is an error, never "nothing is ranked"."""
    path = root / "content" / "ranked" / "ranked_sets.json"
    why = "Ranked-only papers decide whose answers course-service withholds; guessing would serve or hide answers."
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, UnicodeDecodeError, json.JSONDecodeError) as exc:
        raise _fail(f"cannot read {path.relative_to(root)} ({type(exc).__name__})", why,
                    "Restore content/ranked/ranked_sets.json from git.") from None  # fmt: skip
    sets = data.get("sets") if isinstance(data, dict) else None
    grace = data.get("grace_hours") if isinstance(data, dict) else None
    if (
        not isinstance(sets, list)
        or not all(isinstance(c, str) and c for c in sets)
        or len(set(sets)) != len(sets)
        or not isinstance(grace, int)
        or isinstance(grace, bool)
        or not 0 <= grace <= 168
    ):
        raise _fail(f"{path.relative_to(root)} is malformed", why,
                    '{"grace_hours": 0-168, "sets": ["<note_code>", ...]} with each code once.')  # fmt: skip
    return list(sets)


def expected_copies(root: Path) -> dict[Path, Path]:
    """copy path → source path, for every file the app must ship from content/."""
    assets = root / "apps" / "mobile" / "assets"
    grading = sorted((root / "content" / "grading").glob("*.json"))
    if not grading:
        raise _fail(
            "content/grading/ has no *.json files",
            "The app grades with these files (Rule A5); shipping none would break grading.",
            "Restore content/grading/rules.json and golden_cases.json.",
        )
    expected = {assets / "grading" / src.name: src for src in grading}
    rules = root / "content" / "grading" / "rules.json"
    if not rules.is_file():
        raise _fail(
            "content/grading/rules.json is missing",
            "course-service grades every attempt with it (Rule A5).",
            "Restore content/grading/rules.json from git.",
        )
    expected[root / "apps" / "backend" / "app" / "domain" / "rules.json"] = rules
    codes = demo_codes(root)  # validates demo_sets.json before it is shipped
    # course-service withholds these papers' answers until a ranked attempt is submitted (F050): the image ships only
    # app/, like rules.json. A demo paper can't be ranked: its answers ship inside the app.
    ranked = root / "content" / "ranked" / "ranked_sets.json"
    listed = ranked_codes(root)
    demo = json.loads((root / "content" / "catalog" / "demo_sets.json").read_text(encoding="utf-8"))
    twins = {s.get("twin_note_code") for s in demo.get("sets", []) if isinstance(s, dict)} - {None}
    # A ranked paper and its language twin are one ranked mock (D-060): a demo paper's twin can't be ranked either.
    demo_ranked = sorted(set(listed) & (set(codes) | twins))
    if demo_ranked:
        raise _fail(
            f"content/ranked/ranked_sets.json lists demo paper(s) or their twins {', '.join(demo_ranked)}",
            "A demo paper's answers ship inside the app, so a ranked mock of it would hide nothing.",
            "Remove them from ranked_sets.json, or from content/catalog/demo_sets.json.",
        )
    expected[root / "apps" / "backend" / "app" / "domain" / "ranked_sets.json"] = ranked
    # the names of the question bank's universities (F111)
    expected[root / "apps" / "backend" / "app" / "domain" / "bank_universities.json"] = (
        root / "content" / "catalog" / "bank_universities.json"
    )
    # ... and in the app, which names a chosen university offline too (F114)
    expected[assets / "catalog" / "bank_universities.json"] = root / "content" / "catalog" / "bank_universities.json"
    # demo mode lists courses and sets from it (F032): the same titles and twins the importer gives course-service
    expected[assets / "catalog" / "demo_sets.json"] = root / "content" / "catalog" / "demo_sets.json"
    # the subject names (EN and BN) the exam's subject chip and the answer sheet's filter show (F038)
    subjects = root / "content" / "catalog" / "subjects.json"
    if not subjects.is_file():
        raise _fail(
            "content/catalog/subjects.json is missing",
            "The exam screens name each question's subject from it (F038); the importer maps subjects with it.",
            "Restore content/catalog/subjects.json from git.",
        )
    expected[assets / "catalog" / "subjects.json"] = subjects
    for code in codes:
        for src in sorted((root / "content" / "bundles").glob(f"{escape(code)}@*.json")):
            expected[assets / "demo" / src.name] = src
    return expected


def _copy_dirs(root: Path) -> list[Path]:
    assets = root / "apps" / "mobile" / "assets"
    return [assets / "grading", assets / "catalog", assets / "demo"]


def _present(root: Path) -> list[Path]:
    return sorted(p for d in _copy_dirs(root) if d.is_dir() for p in d.rglob("*") if p.is_file() and p.name != KEEP)


def check(root: Path = ROOT) -> list[str]:
    """Problems with the copies; empty when they are in sync."""
    expected = expected_copies(root)
    problems = []
    for copy, src in expected.items():
        if not copy.is_file():
            problems.append(f"{copy.relative_to(root)} is missing (source: {src.relative_to(root)})")
        elif copy.read_bytes() != src.read_bytes():
            problems.append(f"{copy.relative_to(root)} differs from {src.relative_to(root)}")
    for copy in _present(root):
        if copy not in expected:
            problems.append(f"{copy.relative_to(root)} has no source in content/ (stale release, removed set or stray)")
    return problems


def sync(root: Path = ROOT) -> tuple[int, int]:
    """Write every copy and remove copies without a source. Returns (copied, removed)."""
    expected = expected_copies(root)  # validated before anything is deleted
    removed = 0
    for copy in _present(root):
        if copy not in expected:  # a stale release must never ship its old answer keys
            copy.unlink()
            removed += 1
    for folder in _copy_dirs(root):  # folders emptied above (nested strays); the copy folders themselves stay
        if folder.is_dir():
            for sub in sorted((p for p in folder.rglob("*") if p.is_dir()), reverse=True):
                if not any(sub.iterdir()):
                    sub.rmdir()
    for copy, src in expected.items():
        copy.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(src, copy)
    return len(expected), removed


def main(argv: list[str] | None = None, root: Path = ROOT) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("command", choices=["sync", "check"])
    args = parser.parse_args(argv)
    try:
        if args.command == "sync":
            copied, removed = sync(root)
            print(
                f"synced {copied} file(s) into apps/mobile/assets/ and apps/backend/app/domain/ "
                f"(removed {removed} without a source)"
            )
        problems = check(root)
    except (SyncError, OSError) as exc:
        print(exc, file=sys.stderr)
        return 1
    if problems:
        print("ERROR  " + "\n       ".join(problems), file=sys.stderr)
        print("WHY    The app must grade and render exactly what the backend does.", file=sys.stderr)
        print("FIX    bash scripts/verify.sh sync   (never edit the copies)", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
