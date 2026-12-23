#!/usr/bin/env bash
# Three-layer verification. See docs/Testing_Standards.md.
#
#   bash scripts/verify.sh static     L1: harness checks, backend lint/types/format, flutter analyze/format, asset drift
#   bash scripts/verify.sh unit       L2: backend pytest, flutter test
#   bash scripts/verify.sh check      static + unit           (clock-in / clock-out)
#   bash scripts/verify.sh smoke      L2: compose stack up + /api/v1/health/ready
#   bash scripts/verify.sh contract   course-service openapi.json export + drift check
#   bash scripts/verify.sh e2e        L3: Flutter integration_test (needs an emulator/device) against the local stack
#   bash scripts/verify.sh all        everything
#   bash scripts/verify.sh sync       copy grading files + demo bundles into apps/mobile/assets
#
# App sections are SKIPPED (not failed) until the app is scaffolded (F002 / F005), and mobile sections are
# skipped on a machine without Flutter (the build VM runs them).
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
PY="${PYTHON:-python}"
command -v "$PY" >/dev/null 2>&1 || PY=python3

BACKEND="apps/backend"; MOBILE="apps/mobile"
COMPOSE="infra/docker-compose.yml"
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

demo_codes() { "$PY" -c "import json;print(' '.join(s['note_code'] for s in json.load(open('content/catalog/demo_sets.json',encoding='utf-8'))['sets']))"; }

assets_in_sync() {  # every synced copy equals its source
  local ok=0
  for f in rules.json golden_cases.json; do
    if ! cmp -s "content/grading/$f" "$MOBILE/assets/grading/$f"; then
      echo "ERROR  $MOBILE/assets/grading/$f differs from content/grading/$f"; ok=1
    fi
  done
  for code in $(demo_codes); do
    for src in content/bundles/"$code"@*.json; do
      [ -e "$src" ] || continue
      if ! cmp -s "$src" "$MOBILE/assets/demo/$(basename "$src")"; then
        echo "ERROR  demo bundle $(basename "$src") missing or different in $MOBILE/assets/demo/"; ok=1
      fi
    done
  done
  [ $ok -eq 0 ] || echo "WHY    The app must grade and render exactly what the backend does.
FIX    bash scripts/verify.sh sync   (never edit the copies)"
  return $ok
}

# ----------------------------------------------------------------------------- L1 static
harness_static() {
  step "harness: feature_list invariants" "$PY" scripts/feature.py validate
  step "harness: grading golden cases"    "$PY" scripts/check_grading.py
  step "harness: question bundles"        "$PY" scripts/check_bundles.py
  step "harness: l10n parity"             "$PY" scripts/check_l10n.py
  if [ -d "$MOBILE/assets/grading" ]; then
    step "harness: mobile assets == sources" assets_in_sync
  fi
}

backend_static() {
  [ -f "$BACKEND/pyproject.toml" ] || { skip "backend static" "not scaffolded, F002"; return; }
  has uv || { FAILED+=("backend static: uv missing (https://docs.astral.sh/uv/)"); return; }
  step "backend: ruff check"    in_dir "$BACKEND" uv run ruff check .
  step "backend: ruff format"   in_dir "$BACKEND" uv run ruff format --check .
  step "backend: mypy --strict" in_dir "$BACKEND" uv run mypy --strict app
}

mobile_static() {
  [ -f "$MOBILE/pubspec.yaml" ] || { skip "mobile static" "not scaffolded, F005"; return; }
  has flutter || { skip "mobile static" "flutter not on PATH on this machine; run on the build VM"; return; }
  step "mobile: flutter analyze" in_dir "$MOBILE" flutter analyze
  step "mobile: dart format"     in_dir "$MOBILE" dart format --output=none --set-exit-if-changed lib test
}

# ----------------------------------------------------------------------------- L2 unit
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
}

e2e() {
  if [ -d "$MOBILE/integration_test" ] && has flutter; then
    step "mobile: integration_test" in_dir "$MOBILE" flutter test integration_test --dart-define=DEMO_MODE=true
  else
    FAILED+=("e2e: needs apps/mobile/integration_test and flutter with a running emulator/device (build VM)")
  fi
}

sync_assets() {
  [ -d "$MOBILE" ] || { echo "ERROR  apps/mobile not scaffolded (F005)"; return 1; }
  mkdir -p "$MOBILE/assets/grading" "$MOBILE/assets/demo"
  cp content/grading/rules.json content/grading/golden_cases.json "$MOBILE/assets/grading/"
  local n=0
  for code in $(demo_codes); do
    for src in content/bundles/"$code"@*.json; do
      [ -e "$src" ] || continue
      cp "$src" "$MOBILE/assets/demo/"; n=$((n+1))
    done
  done
  echo "synced grading files and $n demo bundle(s) into $MOBILE/assets/"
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
  static)   harness_static; backend_static; mobile_static ;;
  unit)     backend_unit; mobile_unit ;;
  check)    harness_static; backend_static; mobile_static; backend_unit; mobile_unit ;;
  smoke)    smoke ;;
  contract) contract ;;
  e2e)      e2e ;;
  all)      harness_static; backend_static; mobile_static; contract; backend_unit; mobile_unit; smoke; e2e ;;
  sync)     sync_assets; exit $? ;;
  *) echo "usage: verify.sh [static|unit|check|smoke|contract|e2e|all|sync]"; exit 2 ;;
esac
summary
