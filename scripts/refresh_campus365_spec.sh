#!/usr/bin/env bash
# Refresh the Campus365 OpenAPI snapshot (public, no sign-in) and show what changed.
#   bash scripts/refresh_campus365_spec.sh [base_url]
# Review the diff, update docs/Campus365_Integration.md if an endpoint we use changed, then commit.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BASE="${1:-https://betapi.campus365.app}"
OUT="$ROOT/packages/campus365-openapi/openapi.beta.json"
TMP="$(mktemp)"
curl -fsS -A "studyroom-course-harness" "$BASE/openapi.json" -o "$TMP"
python - "$OUT" "$TMP" <<'EOF'
import json, sys
old = json.load(open(sys.argv[1], encoding="utf-8")) if __import__("os").path.exists(sys.argv[1]) else {"paths": {}}
new = json.load(open(sys.argv[2], encoding="utf-8"))
def ops(d): return {f"{m.upper()} {p}" for p, o in d.get("paths", {}).items() for m in o if m in ("get","post","put","patch","delete")}
a, b = ops(old), ops(new)
used = ("/auth/login", "/auth/refresh", "/auth/me", "/auth/logout", "/study-libraries/leaderboard", "/health")
for line in sorted(b - a): print("+", line)
for line in sorted(a - b): print("-", line, "  <-- WE USE THIS" if any(u in line for u in used) else "")
print(f"{len(b)} operations (was {len(a)})")
EOF
mv "$TMP" "$OUT"
echo "Updated $OUT"
