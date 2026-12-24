# Testing Standards

**Read when:** writing tests or choosing a feature's verification command.

## 1. Three layers (don't let the agent grade itself)
| Layer | What | Command | When |
|---|---|---|---|
| L1 static | lint, types, format, l10n parity, bundle schema, grading golden parity, feature list invariants | `bash scripts/verify.sh static` | every edit loop |
| L2 runtime | backend pytest (with a real Postgres from compose), flutter test, smoke: compose up + `/health/ready` | `bash scripts/verify.sh unit`, `smoke` | every feature |
| L3 end-to-end | `integration_test` on an emulator/device: demo exam flow; backend + app against local stack | `bash scripts/verify.sh e2e` | before the demo gate and every P1 milestone |
| Device | install the debug APK on the connected **physical phone**, run `integration_test` there, check the feature by hand in EN + BN (§9) | `adb` + `flutter test integration_test -d <id>` | every feature that changes `apps/mobile`, before `feature.py verify` |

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
- `integration_test/exam_flow_test.dart` for the L3 gate (F045, D-044): the demo flow through the real app (start,
  answer, close and reopen over the same database file, submit, result counted from the bundle's own answer key,
  review), and the signed-in flow against the local stack (`--dart-define=E2E_STACK=true`).
- `bash scripts/verify.sh e2e` runs every file in `integration_test/` on `E2E_DEVICE`, else the first **emulator**
  adb lists (a physical phone must be named: `flutter test` uninstalls the app and its data after the run). It needs
  docker (no docker is a failure, never a skip) and the migrated, imported dev database; it starts the local stack
  with a fake Campus365 (`infra/docker-compose.e2e.yml`, `apps/backend/tests/e2e/fake_campus365.py`: synthetic token
  `e2e-token` only), checks the stack serves `DU-A-en`, and afterwards (also on Ctrl-C) deletes the synthetic
  student's attempts and puts the normal stack back. A local
  emulator works: `$ANDROID_HOME/emulator/emulator -avd <avd> -no-window -no-audio` with ANDROID_ADB_SERVER_PORT
  unset; it reaches the stack at `10.0.2.2:8100`. Plain HTTP to the stack is allowed in debug builds only
  (`android/app/src/debug/res/xml/network_security_config.xml`: 10.0.2.2, localhost, 127.0.0.1).
- `integration_test/exam_kill_test.dart` (F037) needs the app killed between launches: it runs only when built with
  `--dart-define=F037_KILL_CHECK=true` and is skipped otherwise.

## 5. Shared golden cases
- `content/grading/golden_cases.json` is the single source. `scripts/check_grading.py` validates its schema and that
  each case's expected output is consistent (counts sum, percent formula).
- `verify.sh sync` (`scripts/sync_assets.py sync`) copies `content/grading/*.json` and the demo sets' bundles into
  `apps/mobile/assets/` and removes any copy without a source (a stale release must never ship old answer keys).
  `verify.sh static` (`sync_assets.py check`) fails if a copy is missing, differs, or has no source. Both fail closed: a
  missing or malformed `demo_sets.json` is an error, never "no demo sets" (`scripts/tests/test_sync_assets.py`). The copies are committed (the app builds from them); never edit them. `test/assets_test.dart` checks
  from the app side that the bundled files equal their sources.

## 6. Test data rules
- No real student data, no real Campus365 credentials or tokens. Synthetic names (`Test Learner`) and fake UUIDs.
- Question content in fixtures comes from the imported bundles; don't invent questions to look real.

## 7. Errors that teach
Scripts print `ERROR / WHY / FIX`. When the reviewer repeats the same comment twice, promote it into
`scripts/review_diff.py` or a test, and note it in DECISIONS.md.

## 8. The clean-exit checklist (every feature)
- Build passes; all tests pass, including the old ones.
- Mobile features: installed and checked on the connected physical phone, evidence line in PROGRESS.md (§9).
- PROGRESS.md and the feature list are updated (through `feature.py`).
- No debug code, stray files or skipped tests.
- The standard startup path (`bash init.sh`, `verify.sh check`) still works.

## 9. Physical device check (every mobile feature)
Unit and widget tests use fakes and a test surface, and an emulator is not a phone. From F005 on, **every feature that
changes `apps/mobile`** is installed and checked on the physical Android phone connected to the build machine **before**
`python scripts/feature.py verify <ID>`. Backend-only features skip this section.

1. **Find the phone.** `adb devices -l` must list it in state `device` (not `unauthorized` or `offline`); `flutter devices`
   shows the same id. Use that id as `<id>` below; never let Flutter pick a device (the desktop and Chrome targets are
   listed too).
   - Not listed over USB: unlock the phone, accept the "Allow USB debugging" prompt, try another cable/port.
   - The build machine is remote (no USB): on the phone, Developer options → Wireless debugging →
     "Pair device with pairing code", then `adb pair <ip>:<pair-port>` and `adb connect <ip>:<port>`. Phone and machine
     must reach each other on the network.
   - The phone is plugged into the human's own computer and its adb server is tunnelled to the build machine (SSH
     reverse tunnel, e.g. `ssh -R 5038:localhost:5037 <build machine>`): set `export ANDROID_ADB_SERVER_PORT=5038`
     in every shell that runs `adb` or `flutter`, then check `adb devices -l`. Don't start or kill the build machine's
     own adb server on 5037 to "fix" it. If 5038 doesn't answer, the tunnel is down: ask the human to reopen it.
   - Still no phone: **don't claim a device check.** Run `python scripts/feature.py block <ID> "no physical device connected"`,
     add it to PROGRESS.md "Blocked", ask the human to connect the phone, and take the next ready feature. Unblock once
     the phone is back.
2. **Point the app at the backend** (only if the feature calls course-service): start the local stack
   (`docker compose -f infra/docker-compose.yml up -d --wait`), run `adb -s <id> reverse tcp:8100 tcp:8100`, and build with
   `--dart-define=COURSE_API_BASE=http://localhost:8100`. `10.0.2.2` works only on the emulator.
   Through a tunnelled adb server, `adb reverse` lands on the **human's computer**, not the build machine, so the tunnel
   must also carry port 8100 back to the build machine (`ssh -R 5038:localhost:5037 -L 8100:localhost:8100 ...`).
   Check it from the phone before blaming the app: `adb -s <id> shell curl -sS http://localhost:8100/api/v1/health`
   (if the phone has no `curl`, open that URL in the phone's browser). Campus365 calls use the
   beta API (`--dart-define=C365_API_BASE=https://betapi.campus365.app`) with a **test** account, never a personal one.
3. **Build and install** the debug APK:
   ```bash
   cd apps/mobile
   flutter build apk --debug --dart-define=DEMO_MODE=true   # + the defines from step 2
   adb -s <id> install -r build/app/outputs/flutter-apk/app-debug.apk
   ```
   An install failure (signature clash, `INSTALL_FAILED_*`) is a failed check: fix it (`adb -s <id> uninstall <app id>`
   for a stale debug build), don't skip it.
4. **Run the on-device tests.** When `apps/mobile/integration_test/` exists, this must pass on the phone:
   `flutter test integration_test -d <id> --dart-define=DEMO_MODE=true` (+ the defines from step 2).
   `flutter test` uninstalls the app after the run, so the phone's app data is lost: say so to the human first.
   Through a tunnelled adb server this fails with `Connection refused` on 127.0.0.1 (the VM service port is forwarded
   to the human's computer, not the build machine). Then run each file as the app instead and read its result from
   the phone's log: `flutter build apk --debug -t integration_test/<file>.dart` (+ defines), install, launch,
   `adb -s <id> logcat -d -s flutter` must end with `All tests passed!`. Reinstall the normal build afterwards.
5. **Check the feature by hand on the phone.**
   - `adb -s <id> logcat -c`, then open the app: `adb -s <id> shell monkey -p <app id> -c android.intent.category.LAUNCHER 1`.
   - Walk through the feature's behaviour from `feature_list.json` in **EN and BN**, including its error/empty/offline
     state where the feature has one (airplane mode for offline). Look at screenshots
     (`adb -s <id> exec-out screencap -p > <scratch dir>/<ID>-<step>.png`): the behaviour is visible, no overflow
     stripes, Bangla glyphs and digits render, tap targets are usable.
   - Crash check: `adb -s <id> logcat -d -b crash` shows nothing for the app, and `adb -s <id> logcat -d` shows no
     `FlutterError` / uncaught exception from it.
6. **Record the evidence** in the feature's PROGRESS.md log entry, one line:
   `device check: <model> / Android <version> (<id>): installed, integration_test <n> passed, EN+BN checked, no crash`.
   Model and version: `adb -s <id> shell getprop ro.product.model` and `getprop ro.build.version.release`.

Screenshots and logcat dumps stay in a scratch directory outside the repo and are never committed: they can show
account data. If the human must look at something only they can judge (feel, Bangla wording), say so in PROGRESS.md
"BN to review" or ask them; the feature can still be verified once the steps above pass.
