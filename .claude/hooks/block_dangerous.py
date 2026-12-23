#!/usr/bin/env python3
"""PreToolUse(Bash) hook: block destructive or secret-leaking shell commands.

Claude Code passes the tool call as JSON on stdin. Exit 2 = block (stderr is shown to the agent).
CLAUDE.md asks nicely; this hook enforces it every time.
"""
import json
import re
import sys

RULES = [
    (r"\brm\s+(-[a-zA-Z]*r[a-zA-Z]*f|-[a-zA-Z]*f[a-zA-Z]*r)\b\s+(/|~|\*|\.|\.\.|\$HOME|[A-Za-z]:[\\/]?)(\s|$)",
     "recursive force delete of a root/home/cwd path", "Delete specific files by path instead."),
    (r"\bgit\s+push\b.*(--force\b|-f\b|--force-with-lease)",
     "force push rewrites shared history", "Ask the human; never force-push from an agent session."),
    (r"\bgit\s+reset\s+--hard\b|\bgit\s+clean\s+-[a-zA-Z]*f|\bgit\s+checkout\s+--\s+\.|\bgit\s+restore\s+\.",
     "discards uncommitted work irreversibly", "Use git stash, or revert specific files after confirming with the human."),
    (r"--no-verify\b", "skips hooks/checks", "Fix the failing check instead."),
    (r"\b(DROP\s+(DATABASE|SCHEMA|TABLE)|TRUNCATE\s+TABLE)\b",
     "destructive SQL", "Write a migration, or ask the human for a local reset (docker compose down -v)."),
    (r"\balembic\s+downgrade\s+base\b", "drops the whole schema", "Downgrade one revision at a time, local DB only."),
    (r"\bdocker\s+(system|volume)\s+prune\b", "deletes data volumes for every project on this machine",
     "Use docker compose -f infra/docker-compose.yml down -v for this project only, after asking."),
    (r"(curl|wget)[^|]*\|\s*(ba|z)?sh\b", "pipes remote code into a shell", "Download, read, then run."),
    (r"\b(cat|type|more|less|head|tail|bat|Get-Content)\b[^|;&]*(^|[\s/\\])\.env(\.local|\.production|\.staging)?(\s|$)",
     "reads a secrets file into the transcript", "Use .env.example for variable names; never print secrets."),
    (r"\b(cat|type|head|tail)\b[^|;&]*(\.jks|\.keystore|key\.properties|google-services\.json|GoogleService-Info\.plist)\b",
     "reads signing keys/credentials", "These are never needed for coding tasks."),
    (r"\bfeature\.py\s+(approve|gate)\b", "manual approvals and phase gates are for humans only",
     "Stop and ask the human (docs/Demo_Script.md). The full app (P1) starts only after the client approves the demo."),
    (r"\bcurl\b[^|;&]*(auth/login|password)", "sends credentials from the shell; they end up in the transcript and shell history",
     "Never log in to Campus365 from the shell. Tests mock Campus365; humans confirm real responses (Campus365_Integration §6)."),
    (r"(sed|perl|awk)\b[^|;&]*-i[^|;&]*feature_list\.json|>\s*feature_list\.json",
     "edits feature states outside scripts/feature.py", "Use python scripts/feature.py start|verify|block."),
    (r"\bflutter\s+(pub\s+)?publish\b|\bnpm\s+publish\b|\bpnpm\s+publish\b|\bgh\s+repo\s+(edit|create)\b.*--(public|visibility\s+public)",
     "publishes externally or makes the repo public (the question bank is the client's private content)", "Ask the human."),
]


def main() -> int:
    try:
        data = json.load(sys.stdin)
    except Exception:
        return 0  # never break the session on malformed input
    cmd = (data.get("tool_input") or {}).get("command", "")
    if not cmd:
        return 0
    for pattern, why, fix in RULES:
        if re.search(pattern, cmd, re.IGNORECASE):
            sys.stderr.write(f"BLOCKED by .claude/hooks/block_dangerous.py\nERROR  {cmd[:200]}\nWHY    {why}\nFIX    {fix}\n")
            return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
