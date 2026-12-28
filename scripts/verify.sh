#!/usr/bin/env bash
# Three-layer verification. See docs/Testing_Standards.md.
#
#   bash scripts/verify.sh static     L1: harness checks, backend lint/types/format, flutter analyze/format, asset drift,
#                                     admin console API types/lint/format/types
#   bash scripts/verify.sh unit       L2: backend pytest, flutter test, admin console tests + build
#   bash scripts/verify.sh check      static + unit           (clock-in / clock-out)
#   bash scripts/verify.sh smoke      L2: compose stack up + /api/v1/health/ready, admin console image
#                                     (scripts/smoke_admin.py)
#   bash scripts/verify.sh contract   course-service openapi.json export + drift check
#   bash scripts/verify.sh e2e        L3: Flutter integration_test on an emulator/device (E2E_DEVICE), local stack +
#                                     a fake Campus365
#   bash scripts/verify.sh all        everything
#   bash scripts/verify.sh sync       copy grading files + demo bundles into apps/mobile/assets
#
# App sections are SKIPPED (not failed) until the app is scaffolded (F002 / F005), and mobile sections are
# skipped on a machine without Flutter (the build VM runs them). Admin console sections (apps/admin, F081) are skipped
# on a machine without Node; CI runs them.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
PY="${PYTHON:-python}"
command -v "$PY" >/dev/null 2>&1 || PY=python3

BACKEND="apps/backend"; MOBILE="apps/mobile"; ADMIN="apps/admin"
COMPOSE="infra/docker-compose.yml"
E2E_COMPOSE="infra/docker-compose.e2e.yml"
HEALTH_URL="${HEALTH_URL:-http://localhost:8100/api/v1/health/ready}"
FAILED=(); PASSED=(); SKIPPED=()

step() {  # step "<name>" <command...>
  local name="$1"; shift
  printf '\n\033[1m── %s\033[0m\n' "$name"
  if "$@"; then PASSED+=("$name"); else FAILED+=("$name"); fi
}
skip() { SKIPPED+=("$1 ($2)"); printf '\n── %s: SKIP (%s)\n' "$1" "$2"; }
has()  { command -v "$1" >/dev/null 2>&1; }
in_dir() { local d="$1"; shift; (cd "$d" && "$@"); }

assets_in_sync() { "$PY" scripts/sync_assets.py check; }  # copies == sources, none without a source (F007)

# ----------------------------------------------------------------------------- L1 static
harness_static() {
  step "harness: feature_list invariants" "$PY" scripts/feature.py validate
  step "harness: grading golden cases"    "$PY" scripts/check_grading.py
  step "harness: question bundles"        "$PY" scripts/check_bundles.py
  step "harness: figures"                 "$PY" scripts/check_figures.py
  step "harness: l10n parity"             "$PY" scripts/check_l10n.py
  step "harness: university guide"        "$PY" scripts/check_universities.py --no-schema
  step "harness: script tests"            "$PY" -m unittest discover -s scripts/tests -q
  if [ -f "$MOBILE/pubspec.yaml" ]; then
    step "harness: mobile assets == sources" assets_in_sync
  fi
}

backend_static() {
  [ -f "$BACKEND/pyproject.toml" ] || { skip "backend static" "not scaffolded, F002"; return; }
  has uv || { FAILED+=("backend static: uv missing (https://docs.astral.sh/uv/)"); return; }
  step "backend: ruff check"    in_dir "$BACKEND" uv run ruff check .
  step "backend: ruff format"   in_dir "$BACKEND" uv run ruff format --check .
  step "backend: mypy --strict" in_dir "$BACKEND" uv run mypy --strict app
  step "content: university guide files" in_dir "$BACKEND" uv run python -m app.importer guide --check
}

mobile_static() {
  [ -f "$MOBILE/pubspec.yaml" ] || { skip "mobile static" "not scaffolded, F005"; return; }
  has flutter || { skip "mobile static" "flutter not on PATH on this machine; run on the build VM"; return; }
  step "mobile: flutter analyze" in_dir "$MOBILE" flutter analyze
  step "mobile: dart format"     in_dir "$MOBILE" dart format --output=none --set-exit-if-changed lib test
}

# ----------------------------------------------------------------------------- L2 unit
admin_ready() {  # 0 = run the admin steps; installs node_modules when they're missing or older than the lockfile
  [ -f "$ADMIN/package.json" ] || { skip "$1" "not scaffolded, F081"; return 1; }
  has npm || { skip "$1" "node/npm not on PATH on this machine; CI runs them"; return 1; }
  if [ ! -d "$ADMIN/node_modules" ] || [ "$ADMIN/package-lock.json" -nt "$ADMIN/node_modules" ]; then
    step "admin: npm ci" in_dir "$ADMIN" npm ci --no-audit --no-fund --loglevel=error
  fi
  return 0
}
admin_static() {
  admin_ready "admin static" || return 0
  step "admin: API types == contract" in_dir "$ADMIN" npm run --silent api:check
  step "admin: eslint"                in_dir "$ADMIN" npm run --silent lint
  step "admin: prettier"              in_dir "$ADMIN" npm run --silent format:check
  step "admin: tsc"                   in_dir "$ADMIN" npm run --silent typecheck
}
admin_unit() {
  admin_ready "admin tests" || return 0
  step "admin: vitest" in_dir "$ADMIN" npm run --silent test
  step "admin: build"  in_dir "$ADMIN" npm run --silent build
}

backend_unit() {
  [ -f "$BACKEND/pyproject.toml" ] || { skip "backend tests" "not scaffolded, F002"; return; }
  has uv || { FAILED+=("backend tests: uv missing"); return; }
  step "backend: pytest" in_dir "$BACKEND" uv run pytest -q
}
mobile_unit() {
  [ -f "$MOBILE/pubspec.yaml" ] || { skip "mobile tests" "not scaffolded, F005"; return; }
  has flutter || { skip "mobile tests" "flutter not on PATH on this machine; run on the build VM"; return; }
  step "mobile: flutter test" in_dir "$MOBILE" flutter test
}

# ----------------------------------------------------------------------------- smoke / contract / e2e
smoke() {
  [ -f "$COMPOSE" ] || { skip "smoke" "infra/docker-compose.yml not created, F003"; return; }
  has docker || { FAILED+=("smoke: docker missing"); return; }
  step "smoke: compose up --wait" docker compose -f "$COMPOSE" up -d --build --wait
  step "smoke: /api/v1/health/ready" "$PY" -c "import urllib.request,sys; r=urllib.request.urlopen('$HEALTH_URL',timeout=10); sys.exit(0 if r.status==200 else 1)"
  if [ -f "$ADMIN/package.json" ]; then
    step "smoke: admin console image (nginx)" "$PY" scripts/smoke_admin.py
  fi
}

contract() {
  [ -f "$BACKEND/pyproject.toml" ] || { skip "contract" "backend not scaffolded"; return; }
  mkdir -p packages/api-contract
  local tmp; tmp="$(mktemp)"
  if in_dir "$BACKEND" uv run python -m app.export_openapi > "$tmp"; then
    if [ -f packages/api-contract/openapi.json ] && cmp -s "$tmp" packages/api-contract/openapi.json; then
      PASSED+=("contract: openapi.json up to date")
    else
      cp "$tmp" packages/api-contract/openapi.json
      FAILED+=("contract: openapi.json changed. Regenerated it; commit it and update the app's course-service client")
    fi
  else
    FAILED+=("contract: export failed (apps/backend/app/export_openapi.py)")
  fi
  rm -f "$tmp"
  # The admin console's types are generated from the contract (F081): regenerate them with it.
  if [ -f "$ADMIN/package.json" ] && has npm && [ -d "$ADMIN/node_modules" ]; then
    if in_dir "$ADMIN" npm run --silent api:check >/dev/null 2>&1; then
      PASSED+=("contract: admin console API types up to date")
    elif in_dir "$ADMIN" npm run --silent api:types >/dev/null 2>&1; then
      FAILED+=("contract: admin console API types changed. Regenerated apps/admin/src/api/schema.ts; commit it")
    else
      FAILED+=("contract: admin console API types failed to generate (cd apps/admin && npm run api:types)")
    fi
  fi
}

# L3 (F045, D-044). The device: E2E_DEVICE, else the first emulator adb lists. A physical phone must be named:
# `flutter test` uninstalls the app (and its data) after the run. The local stack runs with a fake Campus365
# (infra/docker-compose.e2e.yml) for the signed-in flow; it needs the migrated and imported dev database (checked
# below). Afterwards the normal stack is put back and the synthetic e2e student's attempts are deleted, even on
# Ctrl-C. An emulator reaches the stack at 10.0.2.2, another device through `adb reverse` (E2E_COURSE_API_BASE
# overrides both).
E2E_UID="00000000-0000-4000-8000-0000000000e2"
e2e_restore() {
  docker compose -f "$COMPOSE" exec -T postgres psql -q -U "${POSTGRES_USER:-course}" -d "${POSTGRES_DB:-course}" \
    -c "DELETE FROM attempt WHERE uid = '$E2E_UID'; DELETE FROM learner WHERE uid = '$E2E_UID';" >/dev/null \
    || FAILED+=("e2e: the synthetic e2e student's attempts could not be deleted")
  docker compose -f "$COMPOSE" up -d --wait --remove-orphans
}
e2e_stack_ready() {  # the course the signed-in flow takes, served to the synthetic token
  "$PY" -c "import json, sys, urllib.request
r = urllib.request.Request('http://localhost:8100/api/v1/courses', headers={'Authorization': 'Bearer e2e-token'})
ids = [c['id'] for c in json.load(urllib.request.urlopen(r, timeout=10))['items']]
sys.exit(0 if 'DU-A-en' in ids else print('DU-A-en not served: migrate and import the demo sets (docs/Content_Pipeline.md)') or 1)"
}
e2e() {
  if ! { [ -d "$MOBILE/integration_test" ] && has flutter && has adb; }; then
    FAILED+=("e2e: needs apps/mobile/integration_test, flutter and adb with a running emulator/device")
    return
  fi
  { [ -f "$COMPOSE" ] && has docker; } || { FAILED+=("e2e: docker missing (the signed-in flow needs the local stack)"); return; }
  local device="${E2E_DEVICE:-$(adb devices | awk 'NR > 1 && $2 == "device" && $1 ~ /^emulator-/ { print $1; exit }')}"
  [ -n "$device" ] || { FAILED+=("e2e: no emulator (start one, or name a device with E2E_DEVICE: docs/Testing_Standards.md §4)"); return; }
  local base="${E2E_COURSE_API_BASE:-}" reversed=false
  if [ -z "$base" ]; then
    case "$device" in
      emulator-*) base="http://10.0.2.2:8100" ;;
      *) base="http://localhost:8100"; adb -s "$device" reverse tcp:8100 tcp:8100 >/dev/null && reversed=true ;;
    esac
  fi
  # shellcheck disable=SC2064  # device and reversed are fixed by now
  trap "e2e_restore; [ $reversed = true ] && adb -s '$device' reverse --remove tcp:8100; trap - INT TERM; exit 130" INT TERM
  step "e2e: local stack with a fake Campus365" docker compose -f "$COMPOSE" -f "$E2E_COMPOSE" up -d --build --wait
  step "e2e: the stack serves the demo course" e2e_stack_ready
  step "mobile: integration_test on $device" in_dir "$MOBILE" flutter test integration_test -d "$device" \
    --dart-define=DEMO_MODE=true --dart-define=E2E_STACK=true --dart-define=COURSE_API_BASE="$base"
  step "e2e: normal local stack back" e2e_restore
  trap - INT TERM
  [ "$reversed" = true ] && adb -s "$device" reverse --remove tcp:8100 >/dev/null
  return 0
}

sync_assets() {
  [ -d "$MOBILE" ] || { echo "ERROR  apps/mobile not scaffolded (F005)"; return 1; }
  "$PY" scripts/sync_assets.py sync
}

summary() {
  printf '\n════════ verify summary ════════\n'
  for s in "${PASSED[@]+"${PASSED[@]}"}";   do printf '  PASS  %s\n' "$s"; done
  for s in "${SKIPPED[@]+"${SKIPPED[@]}"}"; do printf '  SKIP  %s\n' "$s"; done
  for s in "${FAILED[@]+"${FAILED[@]}"}";   do printf '  FAIL  %s\n' "$s"; done
  if [ "${#FAILED[@]}" -gt 0 ]; then
    printf '\nRESULT: FAILED (%d)\nFIX: read the first failing step above; fix code, not tests (Rule G2).\n' "${#FAILED[@]}"
    exit 1
  fi
  printf '\nRESULT: OK\n'
}

MODE="${1:-check}"
case "$MODE" in
  static)   harness_static; backend_static; mobile_static; admin_static ;;
  unit)     backend_unit; mobile_unit; admin_unit ;;
  check)    harness_static; backend_static; mobile_static; admin_static; backend_unit; mobile_unit; admin_unit ;;
  smoke)    smoke ;;
  contract) contract ;;
  e2e)      e2e ;;
  all)      harness_static; backend_static; mobile_static; admin_static; contract; backend_unit; mobile_unit; admin_unit
            smoke; e2e ;;
  sync)     sync_assets; exit $? ;;
  *) echo "usage: verify.sh [static|unit|check|smoke|contract|e2e|all|sync]"; exit 2 ;;
esac
summary
