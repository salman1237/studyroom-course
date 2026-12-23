#!/usr/bin/env python3
"""Stop hook: the agent may not end its turn with unrecorded or obviously-broken work.

Blocks (exit 2, reason on stderr → the agent keeps working) when:
  1. code/content/docs changed but PROGRESS.md was not updated (clock-out rule), or
  2. scripts/review_diff.py reports ERRORs (debug prints, PII in logs, deleted tests, secrets…), or
  3. feature_list.json invariants are broken.
Fast by design (< 2 s): it does not run test suites. Those run in `feature.py verify`.
Respects stop_hook_active to avoid infinite loops.
"""
import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
WATCHED = ("apps/", "content/", "scripts/", "docs/", "packages/", "infra/", ".claude/", ".github/", "CLAUDE.md",
           "AGENTS.md", "feature_list.json", "init.sh")


def run(*cmd: str) -> subprocess.CompletedProcess:
    return subprocess.run(list(cmd), cwd=ROOT, capture_output=True, text=True, encoding="utf-8")


def main() -> int:
    try:
        data = json.load(sys.stdin)
    except Exception:
        data = {}
    if data.get("stop_hook_active"):
        return 0
    if run("git", "rev-parse", "--is-inside-work-tree").returncode != 0:
        return 0  # no git yet: nothing to compare

    changed = []
    for line in run("git", "status", "--porcelain").stdout.splitlines():
        path = line[3:].strip().strip('"')
        if " -> " in path:
            path = path.split(" -> ", 1)[1]
        changed.append(path)
    if not changed:
        return 0

    problems = []
    touched_work = [p for p in changed if p.startswith(WATCHED) and p != "PROGRESS.md"]
    if touched_work and "PROGRESS.md" not in changed:
        problems.append(
            "ERROR  work changed but PROGRESS.md was not updated\n"
            "WHY    Every session starts with amnesia; the next session reads PROGRESS.md first.\n"
            "FIX    Update PROGRESS.md (done / doing / blocked / next steps), see the clock-out skill.")

    fl = run(sys.executable, "scripts/feature.py", "validate")
    if fl.returncode != 0:
        problems.append(fl.stdout.strip())

    rd = run(sys.executable, "scripts/review_diff.py")
    if rd.returncode != 0:
        problems.append("review_diff.py found errors:\n" + rd.stdout.strip()[-3000:])

    if problems:
        sys.stderr.write("STOP-GATE (.claude/hooks/stop_gate.py): not done yet.\n\n" + "\n\n".join(problems) + "\n")
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
