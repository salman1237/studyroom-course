# Testing Standards

**Read when:** writing tests or choosing a feature's verification command.

## 1. Three layers (don't let the agent grade itself)
| Layer | What | Command | When |
|---|---|---|---|
| L1 static | lint, types, format, l10n parity, bundle schema, grading golden parity, feature list invariants | `bash scripts/verify.sh static` | every edit loop |
| L2 runtime | backend pytest (with a real Postgres from compose), flutter test, smoke: compose up + `/health/ready` | `bash scripts/verify.sh unit`, `smoke` | every feature |
| L3 end-to-end | `integration_test` on an emulator/device: demo exam flow; backend + app against local stack | `bash scripts/verify.sh e2e` | before the demo gate and every P1 milestone |

`bash scripts/verify.sh check` = L1 + L2 unit (clock-in/clock-out). `bash scripts/verify.sh all` = everything.
Unit tests mock the boundaries, so interface, state and environment bugs only show up in L3. Don't skip L3 at the gate.

## 2. A feature's verification command
- Each feature in `feature_list.json` has a `verification` command that **fails without the feature** and passes with it.
  Prefer one targeted test file or folder: `cd apps/backend && uv run pytest tests/modules/attempts -q`.
- `feature.py verify <ID>` runs that command, then `verify.sh check`. Only then does the feature become `passing`.
- `manual: ...` verifications need a human (`feature.py approve`); agents are blocked from approving.

## 3. Backend
- `pytest` + `pytest-asyncio`; a real Postgres (compose, port 5433). Each test runs in a transaction that is rolled back.
- Campus365 is always mocked with `respx`: success, 401, timeout, 5xx, unexpected shape.
- Every endpoint test covers: happy path, 401 (no token / invalid token), 404, 422, and 409 where stateful.
- Importer tests run on `content/fixtures/publications/` (a saved catalogue excerpt and 1–2 exam pages). No network.
- Log tests (`caplog`/structlog capture): no token, email or answers in any log line.

## 4. Mobile
- Widget tests in EN and BN; text scale 2.0 for key screens (Mobile_Guidelines §7).
- Grading/timer/readiness: pure Dart unit tests with a fake clock; golden cases from `assets/grading/`.
- drift: in-memory database in tests.
- `integration_test/exam_flow_test.dart` for the L3 gate.

## 5. Shared golden cases
- `content/grading/golden_cases.json` is the single source. `scripts/check_grading.py` validates its schema and that
  each case's expected output is consistent (counts sum, percent formula).
- `verify.sh sync` copies it (and demo bundles) into `apps/mobile/assets/`. `verify.sh static` fails if the copies drift.

## 6. Test data rules
- No real student data, no real Campus365 credentials or tokens. Synthetic names (`Test Learner`) and fake UUIDs.
- Question content in fixtures comes from the imported bundles; don't invent questions to look real.

## 7. Errors that teach
Scripts print `ERROR / WHY / FIX`. When the reviewer repeats the same comment twice, promote it into
`scripts/review_diff.py` or a test, and note it in DECISIONS.md.

## 8. The clean-exit checklist (every feature)
- Build passes; all tests pass, including the old ones.
- PROGRESS.md and the feature list are updated (through `feature.py`).
- No debug code, stray files or skipped tests.
- The standard startup path (`bash init.sh`, `verify.sh check`) still works.
