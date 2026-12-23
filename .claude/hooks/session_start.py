#!/usr/bin/env python3
"""SessionStart hook: 'clock in' context. Stdout is added to the agent's context.

Prints the active feature (or the next ready one) and the 'Next steps' / 'Blocked' sections
of PROGRESS.md so a fresh session is productive in minutes, not after re-reading everything.
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8")


def section(md: str, title: str) -> str:
    m = re.search(rf"^##\s+{re.escape(title)}\s*$(.*?)(?=^##\s|\Z)", md, re.M | re.S)
    return m.group(1).strip() if m else ""


def main() -> int:
    out = ["# Clock-in context (from .claude/hooks/session_start.py)"]
    try:
        doc = json.loads((ROOT / "feature_list.json").read_text(encoding="utf-8"))
        feats = doc["features"]
        idx = {f["id"]: f for f in feats}
        active = [f for f in feats if f["state"] == "active"]
        passing = sum(1 for f in feats if f["state"] == "passing")
        out.append(f"Features: {passing}/{len(feats)} passing.")
        for ph, g in (doc.get("gates") or {}).items():
            if not g.get("approved_by"):
                done = all(f["state"] == "passing" for f in feats if f["phase"] == g.get("requires_phase"))
                out.append(f"Phase {ph} is LOCKED until the client approves the demo."
                           + (" Phase D is complete: STOP and report the demo status (docs/Demo_Script.md)." if done else
                              f" Work only on phases before {ph}."))
        if active:
            f = active[0]
            out.append(f"ACTIVE (continue this, WIP=1): {f['id']}: {f['behavior']}\n  verify: {f['verification']}")
        else:
            locked = {ph for ph, g in (doc.get("gates") or {}).items() if not g.get("approved_by")}
            nxt = next((f for f in feats if f["state"] == "not_started" and f["phase"] not in locked
                        and all(idx[d]["state"] == "passing" for d in f["depends_on"])), None)
            if nxt:
                out.append(f"No active feature. Next ready: {nxt['id']}: {nxt['behavior']}  (python scripts/feature.py start {nxt['id']})")
    except Exception as e:  # never break session start
        out.append(f"(could not read feature_list.json: {e})")

    prog = ROOT / "PROGRESS.md"
    if prog.exists():
        md = prog.read_text(encoding="utf-8")
        for title in ("Next steps", "Blocked", "Known issues"):
            body = section(md, title)
            if body:
                out.append(f"## {title} (PROGRESS.md)\n{body[:1500]}")
    out.append("Before coding: read PROGRESS.md + latest DECISIONS.md, then `bash scripts/verify.sh check`.")
    print("\n\n".join(out))
    return 0


if __name__ == "__main__":
    sys.exit(main())
