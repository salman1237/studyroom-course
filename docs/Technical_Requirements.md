# Technical Requirements

**Read when:** adding a dependency, tool, environment variable, port or service.
Ask the human before adding anything not listed here (Rule G6). Check each package's current docs for the
version in the lock file before using an API.

## 1. Runtimes and tools
| Tool | Version | Notes |
|---|---|---|
| Python | 3.12 | backend, pinned in `apps/backend/.python-version` |
| uv | latest | dependency manager; `uv.lock` is committed |
| PostgreSQL | 16 | via `infra/docker-compose.yml` |
| Docker + Compose | v2 | local infra and smoke tests |
| Node.js | 22.12+ (CI and the image: 24) | the admin console `apps/admin` (F081, D-068: React, Vite, TypeScript, Vitest; versions pinned exactly in `package.json`, `package-lock.json` committed), and `tests/modules/universities/test_admin.py`, which runs the guide admin page's form in node (F077). Without npm on PATH `verify.sh` skips the console steps; CI installs Node with `actions/setup-node` |
| Flutter | **pin at F005** | Run `flutter --version` on the build VM, record the exact version in DECISIONS.md and `apps/mobile/README.md`, and set `environment: flutter:` in `pubspec.yaml` (CI reads it). Check whether that version imports Material from `package:flutter/material.dart` or a separate package before writing widgets. |
| Git Bash | any | Windows: scripts are bash; `feature.py` finds Git Bash automatically |
| Python (harness) | 3.10+ | `scripts/*.py` are stdlib only |

**Flutter is optional on a machine that doesn't build the app.** `init.sh` and `verify.sh` skip the mobile steps with
a SKIP line when `flutter` isn't on PATH. The build VM must have Flutter, the Android SDK and an emulator or device.

## 2. Backend packages (course-service)
| Need | Package |
|---|---|
| Web framework | `fastapi`, `uvicorn[standard]` |
| Settings | `pydantic-settings` |
| DB | `sqlalchemy[asyncio]` 2.x, `asyncpg`, `alembic` |
| HTTP client (Campus365, importer) | `httpx` |
| HTML cleaning (importer) | stdlib `html.parser` + our allow-list re-serializer, `app/importer/html_clean.py` (no dependency, D-020) |
| MathML → LaTeX | `app/importer/mathml.py`, our own strict converter (no dependency); output limited to commands `flutter_math_fork` renders (D-019) |
| Logging | `structlog` |
| Tests | `pytest`, `pytest-asyncio`, `respx` (mock Campus365), `httpx` test client, `jsonschema` (+ `types-jsonschema`: bundles vs `bundle.schema.json`) |
| Quality | `ruff`, `mypy` (strict) |

## 3. Mobile packages
| Need | Package |
|---|---|
| State | `flutter_riverpod` (v3: `Notifier`/`AsyncNotifier`, not `StateNotifier`) |
| Navigation | `go_router` |
| HTTP | `dio` |
| Local DB (exam state, attempts queue, bundles) | `drift` (+ `drift_dev`, `build_runner`) |
| Secure token storage | `flutter_secure_storage` |
| Maths | `flutter_math_fork` |
| HTML subset (bold, sub/sup, line breaks, tables) | our own renderer `core/widgets/rich_question.dart` on `html` (dart-lang's HTML5 parser) (D-032) |
| SVG diagrams | `flutter_svg` |
| Icons (F109, D-086) | `lucide_icons_flutter` 4.0.5 (ISC; kept with the human's yes, 2027-01-01), only through `AppIcons`; Flutter keeps just the icons used |
| Fonts (F109, D-086) | Baloo Da 2 and Hind Siliguri, files in `apps/mobile/assets/fonts/` with their OFL licences, no package |
| Daily study reminder (local notification, F059) | `flutter_local_notifications` 23.2.0, `timezone` 0.11.2, `flutter_timezone` 5.1.1 (approved by the human 2026-12-25, Q-30). Android: compileSdk 37, library desugaring (`desugar_jdk_libs` 2.1.4), `RECEIVE_BOOT_COMPLETED` and the plugin's two receivers; no exact-alarm permission |
| Crash reports (F062, Q-31) | `sentry_flutter` 10.10.0: crash reports only, off until the student says yes, every report rebuilt by `lib/core/analytics/crash_scrub.dart`; the native Android SDK only forwards them (its own collectors off in options and AndroidManifest.xml) (D-061) |
| l10n | `flutter_localizations`, `intl`, ARB files with `flutter gen-l10n` |
| Tests | `flutter_test`, `integration_test`, `mocktail` |

## 4. Environment variables (course-service)
Names only; values live in `.env` (not committed). Defaults in `.env.example` are for local dev.
| Name | Example | Meaning |
|---|---|---|
| `APP_ENV` | `local` | local / ci / staging / production |
| `DATABASE_URL` | `postgresql+asyncpg://course:course@localhost:5433/course` | async DSN |
| `C365_API_BASE` | `https://api.campus365.app` | Campus365 API base URL (the main server, F128) |
| `C365_ROOM_ID` | empty | App build only: the Admission Aid StudyRoom's id on Campus365, the code of its invite link, or both with a comma, tried in that order (F128, F131, F136) |
| `C365_ME_CACHE_SECONDS` | `60` | TTL for token validation cache (per worker process; the admin panel never uses it, D-065) |
| `WEB_CONCURRENCY` | `4` (Dockerfile) | uvicorn worker processes; one misses NFR-P1 at 50 concurrent users (F065, D-065) |
| `C365_TIMEOUT_SECONDS` | `10` | outbound HTTP timeout |
| `PUBLICATIONS_BASE` | `https://publications.campus365.pro` | question bank base URL (importer only) |
| `CATALOG_SYNC_AT` | `21:00` | UTC time of day (HH:MM) of the importer's daily `sync` (`import --all`); 21:00 UTC = 03:00 in Dhaka. course-service reads it too, to show the next sync in the console (F082): set it the same for both |
| `CORS_ORIGINS` | `` | empty for mobile-only |
| `LOG_LEVEL` | `INFO` | |
| `GUIDE_ADMIN_UIDS` | `` | Campus365 user ids allowed to edit the university guide in `/admin/guide` (F077, Q-32), comma-separated; empty: nobody. They don't get the admin console (D-068) |
| `ADMIN_UIDS` | `` | Campus365 user ids allowed into the admin console (F081, D-068), comma-separated; empty: nobody. They may also edit the guide and read question reports |

Mobile build-time config uses `--dart-define`: `COURSE_API_BASE`, `C365_API_BASE`, `DEMO_MODE` (true/false),
`SENTRY_DSN` (F062: the Sentry project's DSN; empty, the default: no crash reports and the student is never asked;
the release workflow reads it from the repository secret `SENTRY_DSN`).
Never commit a `.env` or a `--dart-define` file with real values.

## 5. Checks
| App | Static | Unit |
|---|---|---|
| backend | `ruff check`, `ruff format --check`, `mypy --strict app` | `pytest -q` |
| mobile | `flutter analyze`, `dart format --set-exit-if-changed lib test` | `flutter test` |
| harness | `feature.py validate`, `check_l10n.py`, `check_bundles.py`, `check_grading.py` | n/a |
