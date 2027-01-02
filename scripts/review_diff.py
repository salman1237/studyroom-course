#!/usr/bin/env python3
"""Static review of the current diff: catches what reviewers keep repeating.

  python scripts/review_diff.py              diff of working tree + index vs HEAD (untracked files count as added)
  python scripts/review_diff.py --base main  diff vs merge-base with main (CI / before a PR)
  python scripts/review_diff.py --staged     only staged changes

Output uses ERROR / WHY / FIX. Exit 1 if any ERROR, 0 otherwise (WARNs don't fail).
Promote a review comment into a rule here when it repeats twice (docs/Testing_Standards.md §7).
"""
from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
from dataclasses import dataclass
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SPEC = ROOT / "packages/campus365-openapi/openapi.beta.json"
if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8")

BENGALI = re.compile(r"[ঀ-৿]")
PII_WORDS = r"(phone|email|e_mail|password|passwd|token|secret|authorization|bearer|answers?\b|first_name|last_name|dob\b)"
TEST_PATH = re.compile(r"(^|/)(tests?|integration_test)/|_test\.(py|dart)$|(^|/)test_[^/]*\.py$|\.test\.tsx?$")
TEST_CASE = re.compile(r"\s*(async\s+)?def test_|\s*(test|testWidgets|it)\(")
SAFE_EMAIL = re.compile(r"@(example\.(com|org)|test\.local|campus365\.test)\b", re.I)
# Image scale suffixes in asset file names (Icon-App-20x20@2x.png) are not e-mail addresses.
ASSET_SCALE = re.compile(r"@\d+(\.\d+)?x\.(png|jpe?g|webp|gif|pdf)$", re.I)
# An institution's published helpline in the university guide (FR-21) is not personal data: a role address (helpline@,
# admission@, info@ ...) on a university, government or education domain, on an "email" line in content/universities/.
INSTITUTION_EMAIL = re.compile(
    r"^(helpline|admissions?|info|registrar|office|contact|support)@([a-z0-9-]+\.)+(ac\.bd|edu\.bd|gov\.bd|edu)$",
    re.I,
)
BUNDLE_NAME = re.compile(r"@v\d[\w.-]*\.json$", re.I)  # <note_code>@<release>.json (Content_Pipeline §3), not e-mail


@dataclass
class Finding:
    level: str
    path: str
    line: int
    what: str
    why: str
    fix: str


def git(*args: str) -> str:
    r = subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True, encoding="utf-8")
    if r.returncode != 0:
        raise RuntimeError(r.stderr.strip())
    return r.stdout


def campus365_paths() -> list[re.Pattern[str]]:
    try:
        paths = json.loads(SPEC.read_text(encoding="utf-8"))["paths"]
    except (OSError, ValueError, KeyError):
        return []
    out = []
    for p in paths:
        rx = re.sub(r"\\\{[^}]+\\\}", r"[^/]+", re.escape(p))
        out.append(re.compile(rf"^{rx}$"))
    return out


def parse_diff(diff: str) -> dict[str, dict[str, list[tuple[int, str]]]]:
    """-> {path: {"added": [(line_no, text)], "removed": [(0, text)]}}"""
    files: dict[str, dict[str, list[tuple[int, str]]]] = {}
    cur = None
    new_line = 0
    for raw in diff.splitlines():
        if raw.startswith("diff --git"):
            cur = None
        elif raw.startswith("+++ "):
            p = raw[4:]
            cur = p[2:] if p.startswith("b/") else None
            if cur:
                files.setdefault(cur, {"added": [], "removed": []})
        elif raw.startswith("--- "):
            continue
        elif raw.startswith("@@"):
            m = re.search(r"\+(\d+)", raw)
            new_line = int(m.group(1)) if m else 0
        elif cur and raw.startswith("+") and not raw.startswith("+++"):
            files[cur]["added"].append((new_line, raw[1:]))
            new_line += 1
        elif cur and raw.startswith("-") and not raw.startswith("---"):
            files[cur]["removed"].append((0, raw[1:]))
        elif cur and not raw.startswith("\\"):
            new_line += 1
    return files


def review(files: dict[str, dict[str, list[tuple[int, str]]]], deleted: list[str], modified: list[str]) -> list[Finding]:
    out: list[Finding] = []
    add = out.append
    c365 = campus365_paths()

    for p in deleted:
        if TEST_PATH.search(p):
            add(Finding("ERROR", p, 0, "test file deleted", "Rule G2: never delete tests to get green.",
                        "Restore it; if it is obsolete, explain in PROGRESS.md and leave the decision to the human."))
        if p.startswith("content/bundles/"):
            add(Finding("WARN", p, 0, "question bundle deleted", "Demo/tests may depend on it.",
                        "Only remove bundles by changing content/catalog/demo_sets.json and re-importing."))

    for p in modified:
        if re.match(r"apps/backend/alembic/versions/.+\.py$", p):
            add(Finding("ERROR", p, 0, "committed migration modified", "Rule D5: databases that already ran it diverge.",
                        "Revert it and create a new revision: uv run alembic revision --autogenerate -m '...'"))
        if p.startswith("content/bundles/"):
            add(Finding("ERROR", p, 0, "existing question bundle edited",
                        "Rule A1: answer keys and questions are never hand-edited; a bundle is immutable per release.",
                        "Revert it. A real correction arrives as a new release via the importer."))
        if p.startswith("packages/campus365-openapi/"):
            add(Finding("WARN", p, 0, "Campus365 spec snapshot changed",
                        "It must only change through scripts/refresh_campus365_spec.sh.",
                        "Review the diff it printed and update docs/Campus365_Integration.md if needed."))

    if any(p.startswith("content/grading/rules") for p in files) and "content/grading/golden_cases.json" not in files:
        add(Finding("ERROR", "content/grading/", 0, "grading rules changed without golden cases",
                    "Rule A5: both engines are tested against the golden cases.",
                    "Use the grading-rules skill: update content/grading/golden_cases.json and run check_grading.py."))
    synced = {
        "apps/mobile/assets/grading/": "content/grading/",
        "apps/mobile/assets/catalog/": "content/catalog/",
        "apps/mobile/assets/demo/": "content/bundles/",
    }
    for p in files:
        for copy_dir, src_dir in synced.items():
            if not p.startswith(copy_dir) or p.endswith("/.gitkeep"):
                continue
            # A copy is fine when it is byte-identical to its source (what verify.sh sync writes); anything else was
            # edited by hand, or its source is gone (a deleted copy is fine).
            copy, source = ROOT / p, ROOT / src_dir / p[len(copy_dir):]
            if copy.exists() and not (source.exists() and copy.read_bytes() == source.read_bytes()):
                add(Finding("ERROR", p, 0, "synced copy differs from its source",
                            "apps/mobile/assets/{grading,catalog,demo} are generated copies of content/.",
                            "Edit the source under content/, then run: bash scripts/verify.sh sync"))

    for path, d in files.items():
        if path.startswith(("packages/campus365-openapi/", "content/fixtures/", "packages/api-contract/")):
            continue  # recorded external inputs / generated contract: checked by their own tools
        # A bundled font's licence, verbatim: the OFL requires its copyright line (with the foundry's contact
        # address) to ship unchanged (D-045). Only the e-mail check is skipped there; every other rule still runs.
        is_font_licence = bool(re.match(r"apps/mobile/assets/fonts/OFL-[^/]+\.txt$", path))
        is_test = bool(TEST_PATH.search(path))
        is_py = path.endswith(".py") and path.startswith("apps/backend/app/")
        is_dart = path.endswith(".dart") and path.startswith("apps/mobile/lib/")
        is_l10n = "/l10n/" in path or path.endswith(".arb")
        is_code = path.startswith("apps/") or path.endswith((".py", ".dart", ".sh"))
        is_c365_client = path.startswith("apps/backend/app/clients/campus365/") or path.endswith("campus365_api.dart")
        is_config = bool(re.search(r"(config|settings|env)[^/]*\.(py|dart)$|\.env\.example$|README|docs/", path))

        removed_tests = sum(1 for _, t in d["removed"] if TEST_CASE.match(t))
        added_tests = sum(1 for _, t in d["added"] if TEST_CASE.match(t))
        if is_test and removed_tests > added_tests:
            add(Finding("ERROR", path, 0, f"{removed_tests - added_tests} test case(s) removed",
                        "Rule G2: tests must not be weakened or deleted.", "Restore them, or justify in PROGRESS.md for human review."))
        removed_asserts = sum(1 for _, t in d["removed"] if re.search(r"\bassert\b|expect\(", t))
        added_asserts = sum(1 for _, t in d["added"] if re.search(r"\bassert\b|expect\(", t))
        if is_test and removed_asserts > added_asserts + 1:
            add(Finding("WARN", path, 0, f"net {removed_asserts - added_asserts} assertion(s) removed",
                        "Possibly a weakened test.", "Check the test still proves the behaviour."))

        for ln, t in d["added"]:
            s = t.strip()
            if is_test and re.search(r"@pytest\.mark\.(skip|xfail)|\bskip:\s*true|\bsolo:\s*true|\b(it|test|describe)\.(skip|only|todo)\b|\b[xf](it|describe)\(", s):
                add(Finding("ERROR", path, ln, "skipped/focused test added", "Rule G2.", "Remove skip/solo; fix the code."))
            if is_py and re.match(r"print\(", s):
                add(Finding("ERROR", path, ln, "print() in backend code", "Rules G4/D8: use structlog.",
                            "log = structlog.get_logger(); log.info('event_name', attempt_id=...)"))
            if is_dart and re.search(r"\b(print|debugPrint)\(", s):
                add(Finding("ERROR", path, ln, "print/debugPrint in app code", "Rule G4: no debug output.", "Remove it."))
            if (is_py or is_dart) and re.search(r"(log(ger)?\.\w+|logging\.\w+|structlog\.\w+|print)\(.*" + PII_WORDS, s, re.I):
                add(Finding("ERROR", path, ln, "possible personal data or token in a log call",
                            "Rule B2: logs never contain email, names, tokens, passwords or answers.",
                            "Log an event name and opaque ids only (uid_hash, attempt_id)."))
            if re.search(r"AKIA[0-9A-Z]{16}|-----BEGIN (RSA |EC )?PRIVATE KEY|sk_live_[0-9a-zA-Z]{10,}|gh[pousr]_[A-Za-z0-9]{30,}", s) or \
               re.search(r"\beyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}", s) or \
               (re.search(r"(password|passwd|secret|api_key|token)\s*[:=]\s*['\"][^'\"\s]{6,}['\"]", s, re.I) and not is_test):
                add(Finding("ERROR", path, ln, "possible secret, token or password", "Rule B1: no secrets in git.",
                            "Remove it, load it from env/secure storage, and tell the human to rotate it if it was real."))
            for m in re.finditer(r"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}", s):
                if is_font_licence:
                    break
                if ASSET_SCALE.search(m.group(0)) or BUNDLE_NAME.search(m.group(0)):
                    continue
                if path.startswith("content/universities/") and '"email"' in s and INSTITUTION_EMAIL.search(m.group(0)):
                    continue
                if not SAFE_EMAIL.search(m.group(0)) and "noreply@anthropic.com" not in m.group(0):
                    add(Finding("ERROR", path, ln, f"real-looking email address ({m.group(0)[:3]}…)",
                                "Rule B1/B2: no personal data in the repo.", "Use test@example.com in tests and fixtures."))
                    break
            if is_dart and re.search(r"\bText\(\s*['\"][A-Za-zঀ-৿][^'\"]{2,}['\"]", s):
                add(Finding("ERROR", path, ln, "hardcoded user-facing string in Text()",
                            "Rule C1: all UI strings come from the ARB files (EN+BN).",
                            "Add a key to app_en.arb and app_bn.arb and use context.l10n.<key>."))
            if (is_dart or is_py) and not is_l10n and BENGALI.search(s) and not is_test:
                add(Finding("ERROR", path, ln, "Bangla text in source code",
                            "Rule C1: text belongs in ARB files or content/.", "Move it to l10n or content/catalog."))
            if (is_dart or is_py) and not is_test and "/domain/grading" not in path and \
               re.search(r"(negative|penalty|minus)\w*\s*[:=]\s*-?0?\.(25|2)\b|duration\w*\s*[:=]\s*(90|45|60)\b", s, re.I):
                add(Finding("ERROR", path, ln, "hard-coded negative marking or duration",
                            "Rule A3: they come from each set's bundle.", "Read bundle.negative_marking / bundle.duration_min."))
            if path.startswith("apps/") and not is_c365_client and not is_config and re.search(r"\b(betapi|api)\.campus365\.app", s):
                add(Finding("WARN", path, ln, "Campus365 URL hard-coded", "Use C365_API_BASE / --dart-define.",
                            "Read the base URL from config."))
            if is_code and not is_test and not is_c365_client and re.search(r"campus365\.app/api/v1|['\"]/api/v1/(auth|study-libraries|leaderboard)", s):
                add(Finding("WARN", path, ln, "Campus365 call outside the client", "Rule D7: only the Campus365 client calls Campus365.",
                            "Add a method to app/clients/campus365 (or core/api/campus365_api.dart) and use it."))
            if is_c365_client and c365:
                for m in re.finditer(r"['\"](/api/v1/[^'\"?]+|/health)['\"]", s):
                    cand = re.sub(r"\{[^}]*\}|\$\{[^}]*\}|\$[A-Za-z_]\w*", "x", m.group(1))
                    if not any(rx.match(cand) for rx in c365):
                        add(Finding("ERROR", path, ln, f"Campus365 path {m.group(1)} is not in the spec snapshot",
                                    "Rule I1: never invent Campus365 endpoints.",
                                    "Use a path from packages/campus365-openapi/openapi.beta.json, or ask the human (Open_Questions)."))
            if is_dart and "/theme/" not in path and re.search(r"Color\(0x|#[0-9a-fA-F]{6}\b", s):
                add(Finding("WARN", path, ln, "inline colour", "Rule E7: use theme tokens.", "Use the theme tokens."))
            if is_dart and "SharedPreferences" in s and re.search(r"token|uid|answer", s, re.I):
                add(Finding("ERROR", path, ln, "private data in SharedPreferences", "Rule B3.", "Use flutter_secure_storage or drift."))
            if is_dart and re.search(r"\bWebView", s) and re.search(r"question|option|review|omr", path, re.I):
                add(Finding("WARN", path, ln, "web view in a question screen", "Rule E8: no web views in lists.",
                            "Render through RichQuestion."))
            if is_code and path != "scripts/review_diff.py" and re.search(r"\b(TODO|FIXME|HACK)\b", s):
                add(Finding("WARN", path, ln, "TODO/FIXME added", "Rule G4: leave it clean.",
                            "Do it now, or log it in PROGRESS.md 'Noticed'."))

    if "feature_list.json" in files:
        doc = json.loads((ROOT / "feature_list.json").read_text(encoding="utf-8"))
        for f in doc.get("features", []):
            ev = f.get("evidence") or {}
            if f.get("state") == "passing" and not (ev.get("verified_at") and (ev.get("command") or ev.get("approved_by"))):
                add(Finding("ERROR", "feature_list.json", 0, f"{f.get('id')} is passing without verification evidence",
                            "Only scripts/feature.py verify (or a human approve) may set passing.",
                            f"Restore the file and run: python scripts/feature.py verify {f.get('id')}"))
    return out


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--base", help="compare against merge-base with this ref (e.g. main)")
    ap.add_argument("--staged", action="store_true")
    a = ap.parse_args()
    try:
        git("rev-parse", "--is-inside-work-tree")
    except RuntimeError:
        print("review_diff: SKIP (not a git repository yet)")
        return 0
    has_head = subprocess.run(["git", "rev-parse", "--verify", "HEAD"], cwd=ROOT, capture_output=True).returncode == 0
    if a.base:
        rng = [git("merge-base", "HEAD", a.base).strip()]
    elif a.staged or not has_head:
        rng = ["--cached"]
    else:
        rng = ["HEAD"]
    diff = git("diff", "--no-color", "-U0", *rng)
    names = git("diff", "--name-status", *rng)
    deleted = [ln.split("\t", 1)[1] for ln in names.splitlines() if ln.startswith("D\t")]
    modified = [ln.split("\t", 1)[1] for ln in names.splitlines() if ln.startswith("M\t")]
    if not a.base and not a.staged:
        for p in git("ls-files", "--others", "--exclude-standard").splitlines():
            fp = ROOT / p
            if fp.is_file() and fp.stat().st_size < 512_000 and not p.startswith(("packages/campus365-openapi/", "content/fixtures/")):
                try:
                    lines = fp.read_text(encoding="utf-8").splitlines()
                except UnicodeDecodeError:
                    continue
                diff += f"\ndiff --git a/{p} b/{p}\n--- /dev/null\n+++ b/{p}\n@@ -0,0 +1,{len(lines)} @@\n"
                diff += "\n".join("+" + x for x in lines)
    findings = review(parse_diff(diff), deleted, modified)
    if not findings:
        print("review_diff: OK (no findings)")
        return 0
    for f in findings:
        loc = f"{f.path}:{f.line}" if f.line else f.path
        print(f"{f.level:<6} {loc}  {f.what}\nWHY    {f.why}\nFIX    {f.fix}\n")
    n_err = sum(1 for f in findings if f.level == "ERROR")
    print(f"review_diff: {n_err} error(s), {len(findings) - n_err} warning(s)")
    return 1 if n_err else 0


if __name__ == "__main__":
    sys.exit(main())
