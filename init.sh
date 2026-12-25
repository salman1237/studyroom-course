#!/usr/bin/env bash
# One command to a working, verified environment.
#   bash init.sh            check toolchain, install deps for scaffolded apps, start infra, run verify check
#   bash init.sh --no-infra skip docker compose
# Idempotent: safe to re-run. Apps that are not scaffolded yet are skipped. Flutter is optional on a machine that
# doesn't build the app (mobile steps are skipped); the build VM must have it.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"
NO_INFRA=0; [ "${1:-}" = "--no-infra" ] && NO_INFRA=1

ok()   { printf '  \033[32m✔\033[0m %s\n' "$1"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$1"; }
bad()  { printf '  \033[31m✘\033[0m %s\n' "$1"; MISSING=1; }
MISSING=0
need_backend=0; [ -f apps/backend/pyproject.toml ] && need_backend=1

echo "1) Toolchain"
command -v git    >/dev/null && ok "git $(git --version | awk '{print $3}')" || bad "git missing"
command -v python >/dev/null && ok "python $(python --version 2>&1 | awk '{print $2}') (harness scripts)" || bad "python missing"
if command -v uv >/dev/null; then ok "uv $(uv --version | awk '{print $2}')"
elif [ $need_backend -eq 1 ]; then bad "uv missing (https://docs.astral.sh/uv/)"; else warn "uv missing (needed from F002)"; fi
if command -v docker >/dev/null; then ok "docker $(docker --version | awk '{print $3}' | tr -d ,)"; else warn "docker missing (needed from F003)"; fi
if command -v flutter >/dev/null; then ok "flutter $(flutter --version 2>/dev/null | head -1 | awk '{print $2}')"
else warn "flutter not on PATH: mobile steps will be skipped (build them on the VM)"; fi
if command -v npm >/dev/null; then ok "node $(node --version) (admin console, F081)"
else warn "node/npm not on PATH: admin console steps will be skipped (Node 22.12+, docs/Technical_Requirements.md)"; fi
command -v make >/dev/null && ok "make" || warn "make not installed (optional; use bash scripts/verify.sh)"

echo "2) Repo"
if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then ok "git repository"; else bad "not a git repository"; fi
[ -f .env ] || { [ -f .env.example ] && cp .env.example .env && ok "created .env from .env.example (local dev values only)"; }

echo "3) Dependencies (scaffolded apps only)"
if [ $need_backend -eq 1 ] && command -v uv >/dev/null; then
  (cd apps/backend && uv sync) && ok "backend deps" || bad "backend uv sync failed"
else warn "backend not scaffolded (F002) or uv missing"; fi
if [ -f apps/admin/package.json ] && command -v npm >/dev/null; then
  (cd apps/admin && npm ci --no-audit --no-fund) && ok "admin console deps" || bad "admin npm ci failed"
fi
if [ -f apps/mobile/pubspec.yaml ] && command -v flutter >/dev/null; then
  (cd apps/mobile && flutter pub get && flutter gen-l10n) && ok "mobile deps + l10n" || bad "flutter pub get failed"
  bash scripts/verify.sh sync >/dev/null && ok "mobile assets synced (grading + demo bundles)"
else warn "mobile not scaffolded (F005) or flutter missing"; fi

echo "4) Infra"
if [ $NO_INFRA -eq 0 ] && [ -f infra/docker-compose.yml ] && command -v docker >/dev/null; then
  docker compose -f infra/docker-compose.yml up -d --wait && ok "compose stack up" || bad "compose up failed"
  if [ -f apps/backend/alembic.ini ]; then (cd apps/backend && uv run alembic upgrade head) && ok "migrations applied" || bad "alembic upgrade failed"; fi
else warn "infra skipped (no compose file yet, F003, or --no-infra)"; fi

echo "5) Verify"
bash scripts/verify.sh check
RC=$?
echo
python scripts/feature.py status
[ $MISSING -eq 0 ] && [ $RC -eq 0 ] && echo "init: READY" || { echo "init: NOT READY (see ✘ above)"; exit 1; }
