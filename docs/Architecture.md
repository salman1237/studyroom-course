# Architecture

**Read when:** changing structure, adding a module, or crossing a service boundary.

## 1. System context

```
            ┌────────────────────────────┐
            │  Flutter app (apps/mobile) │
            └──────┬──────────────┬──────┘
   Campus365 token │              │ Campus365 token (Bearer)
   login / me /    │              ▼
   leaderboard     │     ┌──────────────────────────┐        ┌──────────────────────────────┐
                   │     │ course-service           │ import │ Question bank                │
                   │     │ (apps/backend, FastAPI)  │◄───────│ publications.campus365.pro   │
                   │     │ PostgreSQL 16            │ (CLI)  │ dashboard_data.json + exams  │
                   │     └──────────┬───────────────┘        └──────────────────────────────┘
                   ▼                │ GET /auth/me (validate token, cached)
            ┌────────────────────────────────────────┐
            │ Campus365 API  betapi.campus365.app    │   identity, leaderboards, (later) XP sync
            └────────────────────────────────────────┘
```

- **The Flutter app signs in against Campus365 directly** (`POST /api/v1/auth/login`) and stores the access
  token in secure storage. It calls Campus365 for the user profile and leaderboards, and calls course-service
  for everything course-related, sending the **same** Campus365 bearer token.
- **course-service validates every request** by calling Campus365 `GET /api/v1/auth/me` with that token. It
  caches the result by a hash of the token for `C365_ME_CACHE_SECONDS` (default 60). The Campus365 `uid` is the
  user key in our database. No passwords, no user table of our own beyond `learner(uid, username)`.
- **Guest demo mode** (phase D only): the app can run without an account using the bundled demo sets. Nothing is
  synced, and the UI says it's a demo. See `docs/Campus365_Integration.md` §4.
- **The question bank is imported, not proxied.** An importer CLI pulls sets from the publications site,
  converts them to our bundle format and stores them. The app downloads bundles from course-service, so it works
  offline after the first download.

## 2. Monorepo layout

```
apps/backend/
  app/
    main.py              FastAPI app factory, router registration, error handlers
    core/                config (pydantic-settings), db (engine, session, Base), model_types, logging (structlog),
                         errors, security deps
    db_models.py         imports every ORM model (Alembic autogenerate, migration tests)
    clients/campus365/   httpx client for the Campus365 API (only place that talks to it)
    domain/              pure logic, no FastAPI/SQLAlchemy imports: grading.py, readiness.py
    importer/            CLI + parsers: catalog.py, exam_html.py, mathml.py, subjects.py, bundle.py; models.py (import_run)
    modules/
      courses/           api.py · service.py · repo.py · models.py · schemas.py
      content/           question sets and bundles
      attempts/          submit + grade + history
      progress/          per-subject accuracy, readiness
      learners/          the `learner` table (Campus365 uid, username); filled by the auth dependency
      health/
    export_openapi.py    prints openapi.json (used by verify.sh contract)
  alembic/               migrations (frozen once committed)
  tests/                 mirrors app/ ; tests/fixtures links to content/fixtures
apps/mobile/
  lib/
    main.dart, app/      bootstrap, router (go_router), theme
    core/                api clients (course-service, Campus365), storage, errors, l10n helpers
    domain/              grading.dart, timer.dart (pure Dart, no Flutter imports)
    features/<feature>/{data,domain,presentation}/
    l10n/                app_en.arb, app_bn.arb
  test/                  mirrors lib/ ; golden grading cases read from assets/grading/
  integration_test/      on-device flows (phase D: exam happy path)
```

## 3. Layers and boundaries
- **Backend:** `api` (routers, request/response schemas) → `service` (business rules, transactions) → `repo`
  (SQLAlchemy 2.0 queries) → `models`. `api/` never imports models or sessions. `domain/` imports nothing from
  FastAPI or SQLAlchemy.
- **Only `app/clients/campus365/` may call Campus365.** Everything else goes through its typed methods, so
  tests can mock one place (`respx`).
- **Only `app/importer/` may fetch the publications site.** It runs as a CLI (`import`, the daily `sync`), or as the
  console's Import now (F088, D-071): started by a request but run on a thread of its own after the request has
  answered, never inside one. That thread shares the worker's CPU with its requests for the whole run.
- **Mobile:** `presentation` (widgets) → `state` (Riverpod providers) → `data` (repositories, API clients, drift)
  and `domain` (pure logic). Widgets never call HTTP or storage directly.

## 4. Data flow: taking a mock (phase D)
1. The app fetches `GET /api/v1/courses/{course_id}` and the list of sets, then downloads
   `GET /api/v1/sets/{note_code}/bundle` (ETag) into drift.
2. The exam runs fully offline: the end time is saved, answers are saved on every tap.
3. On submit, the app grades locally (Dart grading) to show the result at once, and queues
   `POST /api/v1/attempts` with a client-generated `attempt_id`.
4. course-service grades again (Python grading, the source of truth), stores the attempt and returns the result.
   If server and client marks differ, the server wins and the app logs a non-PII `grade_mismatch` event.
5. Progress (`GET /api/v1/me/progress`) is computed from stored attempts.

**Phase P1 change:** ranked mocks withhold answers until submit (server-only grading). See `docs/Roadmap.md`.

## 5. Caching and performance
- Bundle download: ETag + `If-None-Match`; bundles are immutable per `release` (a corrected set gets a new release).
- `auth/me` validation cached in-process (TTL 60 s, max 10k entries). No Redis in phase D (see DECISIONS D-006).

## 6. Ports (local)
| Service | Port |
|---|---|
| course-service | 8100 |
| PostgreSQL | 5433 (host) → 5432 (container) |
