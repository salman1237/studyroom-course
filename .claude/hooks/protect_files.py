#!/usr/bin/env python3
"""PreToolUse(Edit|Write|MultiEdit) hook: protect files the agent must not change directly.

- secrets / signing material
- feature states: an edit may not introduce "passing" (only scripts/feature.py verify can)
- committed Alembic migrations (Rule D5)
- imported question bundles (Rule A1) and generated copies in apps/mobile/assets
- the Campus365 spec snapshot (refresh only with scripts/refresh_campus365_spec.sh)

Exit 2 = block; stderr goes back to the agent.
"""
import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def block(path: str, why: str, fix: str) -> int:
    sys.stderr.write(f"BLOCKED by .claude/hooks/protect_files.py\nERROR  edit to {path}\nWHY    {why}\nFIX    {fix}\n")
    return 2


def rel(p: str) -> str:
    try:
        return Path(p).resolve().relative_to(ROOT).as_posix()
    except ValueError:
        return Path(p).as_posix()


def is_tracked(p: str) -> bool:
    r = subprocess.run(["git", "ls-files", "--error-unmatch", p], cwd=ROOT, capture_output=True)
    return r.returncode == 0


def main() -> int:
    try:
        data = json.load(sys.stdin)
    except Exception:
        return 0
    ti = data.get("tool_input") or {}
    fp = ti.get("file_path") or ""
    if not fp:
        return 0
    p = rel(fp)
    name = Path(p).name

    if re.fullmatch(r"\.env(\..+)?", name) and name != ".env.example":
        return block(p, "Secrets files are never edited by the agent.", "Edit .env.example (names only) and tell the human.")
    if re.search(r"\.(jks|keystore|p12|pem|key)$", name) or name in ("key.properties", "google-services.json", "GoogleService-Info.plist"):
        return block(p, "Signing keys / platform credentials.", "Ask the human.")
    if re.match(r"content/bundles/.+\.json$", p) and (ROOT / p).exists():
        return block(p, "Rule A1: imported answer keys and questions are never hand-edited; bundles are immutable per release.",
                     "Re-run the importer: cd apps/backend && uv run python -m app.importer import --demo --write-bundles")
    if re.match(r"content/fixtures/(publications|mathml)/", p) and (ROOT / p).exists():
        return block(p, "Recorded inputs from the question bank; tests must match reality.",
                     "Add a new fixture file instead of changing a recorded one.")
    if p.startswith("apps/mobile/assets/grading/") or p.startswith("apps/mobile/assets/demo/"):
        return block(p, "Generated copy of content/grading or content/bundles.",
                     "Edit the source under content/, then: bash scripts/verify.sh sync")
    if p.startswith("packages/campus365-openapi/"):
        return block(p, "Snapshot of the Campus365 API spec.", "Refresh it with: bash scripts/refresh_campus365_spec.sh")

    if p == "feature_list.json":
        new_text = ti.get("content") or "".join(e.get("new_string", "") for e in (ti.get("edits") or [ti]))
        if '"approved_by"' in new_text and '"approved_by": null' not in new_text:
            return block(p, "Gate and manual approvals are human-only.", "Ask the human to run feature.py gate/approve.")
        cur = (ROOT / p).read_text(encoding="utf-8") if (ROOT / p).exists() else ""
        if "content" in ti:  # Write
            before, after = cur.count('"passing"'), ti["content"].count('"passing"')
            ev_before, ev_after = cur.count('"verified_at"'), ti["content"].count('"verified_at"')
        else:  # Edit / MultiEdit
            edits = ti.get("edits") or [{"old_string": ti.get("old_string", ""), "new_string": ti.get("new_string", "")}]
            before = sum(e.get("old_string", "").count('"passing"') for e in edits)
            after = sum(e.get("new_string", "").count('"passing"') for e in edits)
            ev_before = sum(e.get("old_string", "").count('"verified_at"') for e in edits)
            ev_after = sum(e.get("new_string", "").count('"verified_at"') for e in edits)
        if after > before or ev_after != ev_before:
            return block(p, "Only a passing verification command moves a feature to passing; the agent can't flip it.",
                         "Run: python scripts/feature.py verify <ID>")

    if re.match(r"apps/backend/alembic/versions/.+\.py$", p) and (ROOT / p).exists() and is_tracked(p):
        return block(p, "Rule D5: never edit a committed migration.",
                     "Create a new revision: cd apps/backend && uv run alembic revision --autogenerate -m '<change>'")
    return 0


if __name__ == "__main__":
    sys.exit(main())
