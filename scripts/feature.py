#!/usr/bin/env python3
"""Feature list state machine: the only sanctioned way to change feature states.

  not_started -> active -> passing
                      +-> blocked -> active

Usage
  python scripts/feature.py status                 summary + active feature
  python scripts/feature.py list [--phase P1] [--state not_started] [--app mobile]
  python scripts/feature.py show F030
  python scripts/feature.py next                   first not_started feature whose deps are all passing
  python scripts/feature.py start F030             WIP=1: refuses if another feature is active
  python scripts/feature.py verify F030            runs its verification + `verify.sh check`; on success -> passing
  python scripts/feature.py block F043 "Q-04 leaderboard shape not confirmed"
  python scripts/feature.py unblock F043
  python scripts/feature.py approve F046 --by "Name"   HUMAN ONLY: manual verifications (denied to agents)
  python scripts/feature.py gate P1 --by "Client"      HUMAN ONLY: open a locked phase after the demo is approved
  python scripts/feature.py validate               schema / invariants check (used by verify.sh)

Phases: P0 (setup) -> D (demo) -> [gate] -> P1 (full app). `start` refuses features of a gated phase
until a human approves the gate.

Stdlib only.
"""
from __future__ import annotations

import argparse
import datetime as dt
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any

ROOT = Path(__file__).resolve().parent.parent
FILE = ROOT / "feature_list.json"
STATES = ("not_started", "active", "passing", "blocked")
PHASES = ("P0", "D", "P1")

if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8")


def fail(what: str, why: str, fix: str) -> int:
    print(f"ERROR  {what}\nWHY    {why}\nFIX    {fix}")
    return 1


def load() -> dict[str, Any]:
    return json.loads(FILE.read_text(encoding="utf-8"))


def save(doc: dict[str, Any]) -> None:
    doc["updated"] = dt.date.today().isoformat()
    data = json.dumps(doc, indent=2, ensure_ascii=False) + "\n"
    fd, tmp = tempfile.mkstemp(dir=ROOT, prefix=".feature_list.", suffix=".tmp")
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write(data)
    os.replace(tmp, FILE)


def index(doc: dict[str, Any]) -> dict[str, dict[str, Any]]:
    return {f["id"]: f for f in doc["features"]}


def find(doc: dict[str, Any], fid: str) -> dict[str, Any] | None:
    return index(doc).get(fid.upper())


def git(*args: str) -> str | None:
    try:
        out = subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True, check=True)
        return out.stdout.strip()
    except (subprocess.CalledProcessError, FileNotFoundError):
        return None


def find_bash() -> str:
    """Return a usable bash. On Windows, prefer Git Bash: `bash` on PATH may be the WSL stub
    in System32, which fails when no Linux distro is installed."""
    if os.name != "nt":
        return shutil.which("bash") or "bash"
    candidates = []
    git_exe = shutil.which("git")
    if git_exe:  # ...\Git\cmd\git.exe  or  ...\Git\mingw64\bin\git.exe
        git_root = Path(git_exe).resolve().parent.parent
        candidates += [git_root / "bin" / "bash.exe", git_root.parent / "bin" / "bash.exe"]
    for env in ("ProgramFiles", "ProgramW6432", "LOCALAPPDATA"):
        base = os.environ.get(env)
        if base:
            candidates += [Path(base) / "Git" / "bin" / "bash.exe", Path(base) / "Programs" / "Git" / "bin" / "bash.exe"]
    for c in candidates:
        if c.is_file():
            return str(c)
    found = shutil.which("bash")
    if found and "system32" not in found.lower():
        return found
    raise SystemExit("ERROR  Git Bash not found\nWHY    verification commands are bash scripts\n"
                     "FIX    Install Git for Windows (https://git-scm.com) or set PATH to its bin/ folder")


def run_bash(cmd: str) -> int:
    print(f"$ {cmd}", flush=True)
    return subprocess.run([find_bash(), "-c", cmd], cwd=ROOT).returncode


# ----------------------------------------------------------------------------- commands
def cmd_validate(doc: dict[str, Any], quiet: bool = False) -> int:
    problems: list[str] = []
    ids: set[str] = set()
    active = []
    for f in doc.get("features", []):
        fid = f.get("id")
        if fid in ids:
            problems.append(f"duplicate id {fid}")
        ids.add(fid)
        for key in ("phase", "module", "app", "behavior", "verification", "depends_on", "state"):
            if key not in f:
                problems.append(f"{fid}: missing '{key}'")
        if f.get("state") not in STATES:
            problems.append(f"{fid}: invalid state {f.get('state')!r}")
        if f.get("phase") not in PHASES:
            problems.append(f"{fid}: invalid phase {f.get('phase')!r}")
        if not str(f.get("verification", "")).strip():
            problems.append(f"{fid}: empty verification command")
        if f.get("state") == "passing" and not f.get("evidence"):
            problems.append(f"{fid}: passing without evidence (state was edited by hand?)")
        if f.get("state") == "active":
            active.append(fid)
    for f in doc.get("features", []):
        for d in f.get("depends_on", []):
            if d not in ids:
                problems.append(f"{f['id']}: depends on unknown {d}")
    idx = index(doc)
    for f in doc.get("features", []):
        if f.get("state") == "passing":
            for d in f.get("depends_on", []):
                if d in idx and idx[d]["state"] != "passing":
                    problems.append(f"{f['id']} is passing but dependency {d} is {idx[d]['state']}")
    for ph, g in (doc.get("gates") or {}).items():
        if not g.get("approved_by"):
            bad = [f["id"] for f in doc.get("features", []) if f.get("phase") == ph and f.get("state") in ("active", "passing")]
            if bad:
                problems.append(f"phase {ph} is locked but {bad} are active/passing")
    if len(active) > 1:
        problems.append(f"WIP=1 violated: active = {active}")
    if problems:
        print("\n".join(f"ERROR  {p}" for p in problems))
        print("WHY    feature_list.json invariants (see docs/Testing_Standards.md, CLAUDE.md).")
        print("FIX    Restore the file from git and change states only with scripts/feature.py.")
        return 1
    if not quiet:
        print(f"feature_list: OK  ({len(ids)} features, active={active[0] if active else 'none'})")
    return 0


def cmd_status(doc: dict[str, Any]) -> int:
    feats = doc["features"]
    print(f"{doc.get('project', '')}: {len(feats)} features (updated {doc.get('updated')})")
    for ph in PHASES:
        sub = [f for f in feats if f["phase"] == ph]
        if not sub:
            continue
        counts = {s: sum(1 for f in sub if f["state"] == s) for s in STATES}
        print(f"  {ph}: {counts['passing']:>3}/{len(sub):<3} passing   active={counts['active']}  blocked={counts['blocked']}")
    for ph, g in (doc.get("gates") or {}).items():
        state = f"approved by {g['approved_by']}" if g.get("approved_by") else "LOCKED (human approves after the demo)"
        print(f"  gate {ph}: {state}")
    act = [f for f in feats if f["state"] == "active"]
    blk = [f for f in feats if f["state"] == "blocked"]
    print("\nActive:", f"{act[0]['id']}: {act[0]['behavior']}" if act else "none")
    for b in blk:
        print(f"Blocked: {b['id']}: {b.get('blocked_reason', '')}")
    if not act:
        nxt = _next(doc)
        print("Next:  ", f"{nxt['id']}: {nxt['behavior']}" if nxt else "nothing ready")
    return 0


def _next(doc: dict[str, Any]) -> dict[str, Any] | None:
    idx = index(doc)
    for f in doc["features"]:
        gate = (doc.get("gates") or {}).get(f["phase"])
        if gate and not gate.get("approved_by"):
            continue
        if f["state"] == "not_started" and all(idx[d]["state"] == "passing" for d in f["depends_on"]):
            return f
    return None


def cmd_list(doc: dict[str, Any], phase: str | None, state: str | None, app: str | None) -> int:
    for f in doc["features"]:
        if phase and f["phase"] != phase:
            continue
        if state and f["state"] != state:
            continue
        if app and app not in f["app"]:
            continue
        print(f"{f['id']}  {f['phase']}  {f['state']:<11}  {f['app']:<15} {f['behavior'][:90]}")
    return 0


def cmd_show(doc: dict[str, Any], fid: str) -> int:
    f = find(doc, fid)
    if not f:
        return fail(f"unknown feature {fid}", "ids are listed in feature_list.json", "python scripts/feature.py list")
    print(json.dumps(f, indent=2, ensure_ascii=False))
    return 0


def cmd_start(doc: dict[str, Any], fid: str) -> int:
    f = find(doc, fid)
    if not f:
        return fail(f"unknown feature {fid}", "ids are listed in feature_list.json", "python scripts/feature.py list")
    active = [x for x in doc["features"] if x["state"] == "active" and x["id"] != f["id"]]
    if active:
        return fail(f"{active[0]['id']} is already active",
                    "WIP = 1: finish one thing before the next.",
                    f"Verify {active[0]['id']} (feature.py verify) or block it (feature.py block {active[0]['id']} \"reason\").")
    if f["state"] == "passing":
        return fail(f"{f['id']} is already passing", "Re-opening a passing feature hides regressions.",
                    "Create a new bugfix feature instead, or ask the human.")
    gate = (doc.get("gates") or {}).get(f["phase"])
    if gate and not gate.get("approved_by"):
        return fail(f"phase {f['phase']} is locked ({gate.get('description', 'gate not approved')})",
                    "Demo first: the full app starts only after the client approves the demo.",
                    "Stop here. Report the demo status to the human (docs/Demo_Script.md). "
                    f"Only a human runs: python scripts/feature.py gate {f['phase']} --by \"<name>\"")
    idx = index(doc)
    missing = [d for d in f["depends_on"] if idx[d]["state"] != "passing"]
    if missing:
        return fail(f"{f['id']} depends on {missing} which are not passing",
                    "Building on unverified foundations multiplies rework.",
                    f"Finish {missing[0]} first (python scripts/feature.py next).")
    f["state"] = "active"
    f["started_at"] = dt.datetime.now().isoformat(timespec="seconds")
    save(doc)
    print(f"{f['id']} -> active\nBehavior:     {f['behavior']}\nVerification: {f['verification']}")
    return 0


def cmd_verify(doc: dict[str, Any], fid: str, skip_check: bool) -> int:
    f = find(doc, fid)
    if not f:
        return fail(f"unknown feature {fid}", "ids are listed in feature_list.json", "python scripts/feature.py list")
    if f["state"] != "active":
        return fail(f"{f['id']} is {f['state']}, not active", "Only the active feature can be verified.",
                    f"python scripts/feature.py start {f['id']}")
    ver = f["verification"].strip()
    if ver.startswith("manual:"):
        return fail(f"{f['id']} has a manual verification", "A human must check it; agents cannot self-approve.",
                    "Ask the human to run: python scripts/feature.py approve " + f["id"] + " --by \"<name>\"")
    rc = run_bash(ver)
    if rc != 0:
        return fail(f"verification for {f['id']} failed (exit {rc})", "The feature's own test must pass.",
                    "Fix the code (not the test) and re-run.")
    if not skip_check:
        rc = run_bash("bash scripts/verify.sh check")
        if rc != 0:
            return fail("verify.sh check failed", "A feature cannot pass while the repo is red (old tests count too).",
                        "Fix the regression, then re-run feature.py verify.")
    f["state"] = "passing"
    f["evidence"] = {
        "verified_at": dt.datetime.now().isoformat(timespec="seconds"),
        "command": ver,
        "commit": git("rev-parse", "--short", "HEAD"),
        "dirty": bool(git("status", "--porcelain")),
        "full_check": not skip_check,
    }
    save(doc)
    print(f"{f['id']} -> passing. Now update PROGRESS.md and commit.")
    return 0


def cmd_block(doc: dict[str, Any], fid: str, reason: str) -> int:
    f = find(doc, fid)
    if not f:
        return fail(f"unknown feature {fid}", "", "python scripts/feature.py list")
    if f["state"] == "passing":
        return fail(f"{f['id']} is passing", "Passing features cannot be blocked.", "Add a new feature for the issue.")
    f["state"] = "blocked"
    f["blocked_reason"] = reason
    save(doc)
    print(f"{f['id']} -> blocked ({reason}). Record it in PROGRESS.md 'Blocked'.")
    return 0


def cmd_unblock(doc: dict[str, Any], fid: str) -> int:
    f = find(doc, fid)
    if not f or f["state"] != "blocked":
        return fail(f"{fid} is not blocked", "", "python scripts/feature.py status")
    f["state"] = "not_started"
    f.pop("blocked_reason", None)
    save(doc)
    print(f"{f['id']} -> not_started. Use `start` to make it active.")
    return 0


def cmd_approve(doc: dict[str, Any], fid: str, by: str) -> int:
    f = find(doc, fid)
    if not f:
        return fail(f"unknown feature {fid}", "", "python scripts/feature.py list")
    if not f["verification"].startswith("manual:"):
        return fail(f"{f['id']} is not manual", "Automated features pass only via `verify`.", f"feature.py verify {f['id']}")
    f["state"] = "passing"
    f["evidence"] = {"verified_at": dt.datetime.now().isoformat(timespec="seconds"),
                     "approved_by": by, "commit": git("rev-parse", "--short", "HEAD")}
    save(doc)
    print(f"{f['id']} -> passing (approved by {by}).")
    return 0


def cmd_gate(doc: dict[str, Any], phase: str, by: str, allow_incomplete: bool) -> int:
    gates = doc.get("gates") or {}
    g = gates.get(phase)
    if not g:
        return fail(f"no gate for phase {phase}", "Gates are listed under 'gates' in feature_list.json.",
                    "python scripts/feature.py status")
    if g.get("approved_by"):
        print(f"gate {phase} already approved by {g['approved_by']} at {g.get('approved_at')}")
        return 0
    req = g.get("requires_phase")
    open_items = [f["id"] for f in doc["features"] if f["phase"] == req and f["state"] != "passing"]
    if open_items and not allow_incomplete:
        return fail(f"phase {req} is not complete: {open_items}",
                    "The gate opens after the demo phase is done and the client approved it.",
                    "Finish or block those features, or (human decision) re-run with --allow-incomplete.")
    g["approved_by"] = by
    g["approved_at"] = dt.datetime.now().isoformat(timespec="seconds")
    if open_items:
        g["approved_with_open"] = open_items
    save(doc)
    print(f"gate {phase} approved by {by}. Record the client's feedback in DECISIONS.md, then say 'continue'.")
    return 0


def main() -> int:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="cmd", required=True)
    sub.add_parser("status")
    sub.add_parser("next")
    sub.add_parser("validate")
    lp = sub.add_parser("list")
    lp.add_argument("--phase", choices=PHASES)
    lp.add_argument("--state", choices=STATES)
    lp.add_argument("--app")
    for name in ("show", "start", "unblock"):
        sub.add_parser(name).add_argument("id")
    vp = sub.add_parser("verify")
    vp.add_argument("id")
    vp.add_argument("--skip-check", action="store_true", help="only for P0 bootstrap before verify.sh exists")
    bp = sub.add_parser("block")
    bp.add_argument("id")
    bp.add_argument("reason")
    gp = sub.add_parser("gate")
    gp.add_argument("phase", choices=PHASES)
    gp.add_argument("--by", required=True)
    gp.add_argument("--allow-incomplete", action="store_true")
    ap = sub.add_parser("approve")
    ap.add_argument("id")
    ap.add_argument("--by", required=True)
    a = p.parse_args()

    doc = load()
    if a.cmd != "validate" and cmd_validate(doc, quiet=True) != 0:
        return 1
    if a.cmd == "validate":
        return cmd_validate(doc)
    if a.cmd == "status":
        return cmd_status(doc)
    if a.cmd == "next":
        n = _next(doc)
        print(f"{n['id']}: {n['behavior']}\nverification: {n['verification']}" if n else "nothing ready")
        return 0
    if a.cmd == "list":
        return cmd_list(doc, a.phase, a.state, a.app)
    if a.cmd == "show":
        return cmd_show(doc, a.id)
    if a.cmd == "start":
        return cmd_start(doc, a.id)
    if a.cmd == "verify":
        return cmd_verify(doc, a.id, a.skip_check)
    if a.cmd == "block":
        return cmd_block(doc, a.id, a.reason)
    if a.cmd == "unblock":
        return cmd_unblock(doc, a.id)
    if a.cmd == "approve":
        return cmd_approve(doc, a.id, a.by)
    if a.cmd == "gate":
        return cmd_gate(doc, a.phase, a.by, a.allow_incomplete)
    return 1


if __name__ == "__main__":
    sys.exit(main())
