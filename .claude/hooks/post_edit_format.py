#!/usr/bin/env python3
"""PostToolUse(Edit|Write|MultiEdit) hook: auto-format the edited file with the stack's formatter.

Never blocks (always exit 0). Missing tools are ignored, so it is safe before scaffolding.
"""
import json
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def run(cmd: list[str], cwd: Path) -> None:
    try:
        subprocess.run(cmd, cwd=cwd, capture_output=True, timeout=25)
    except Exception:
        pass


def main() -> int:
    try:
        data = json.load(sys.stdin)
    except Exception:
        return 0
    fp = (data.get("tool_input") or {}).get("file_path") or ""
    if not fp:
        return 0
    p = Path(fp).resolve()
    try:
        r = p.relative_to(ROOT).as_posix()
    except ValueError:
        return 0
    if r.startswith("apps/backend/") and p.suffix == ".py" and shutil.which("uv"):
        run(["uv", "run", "ruff", "format", str(p)], ROOT / "apps/backend")
        run(["uv", "run", "ruff", "check", "--fix", "--select", "I", str(p)], ROOT / "apps/backend")  # import order
    elif r.startswith("apps/mobile/") and p.suffix == ".dart" and shutil.which("dart"):
        run(["dart", "format", str(p)], ROOT / "apps/mobile")
    return 0


if __name__ == "__main__":
    sys.exit(main())
