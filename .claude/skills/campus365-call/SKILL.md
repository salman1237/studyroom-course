---
name: campus365-call
description: Add or change any call to the Campus365 API (betapi.campus365.app) from course-service or the Flutter app - auth, me, refresh, logout, leaderboard, and P1 integrations. Use before writing any Campus365 request.
---

# Calling Campus365

Read first: `docs/Campus365_Integration.md` and Rules §I and §B.

1. **Find the path in the snapshot.** Search `packages/campus365-openapi/openapi.beta.json` for the path and method; copy
   the request schema and the documented response. If it isn't there, it doesn't exist: stop and add a question to
   `docs/Open_Questions.md`. (`review_diff.py` fails on paths missing from the snapshot.)
2. **Phase check:** phase D allows read-only calls only (login, refresh, me, logout, study-room leaderboard, health).
   Any write or AI call is P1 (Rule I3).
3. **One place:** backend → `app/clients/campus365/` (httpx, timeout `C365_TIMEOUT_SECONDS`); mobile →
   `core/api/campus365_api.dart` (dio). Base URL from config, never hard-coded.
4. **Response typed `any`?** Parse defensively: accept known field names from `docs/Open_Questions.md` defaults, ignore
   unknown fields, raise a typed `Campus365ShapeError` (no payload in the message) when required data is missing.
5. **Errors:** 401 → refresh once → retry once → session expired. Timeout/5xx → `Campus365Unavailable`. Never retry
   login automatically.
6. **Tests:** respx (backend) / fake client (mobile) for 200, 401, timeout, 5xx and unknown shape. Fixtures in
   `content/fixtures/campus365/` must be synthetic: `test@example.com`, fake UUIDs, a fake token like `test-token`.
7. **Never** put real credentials or tokens in code, tests, fixtures, docs, shell commands or commit messages, and never log
   in to the real API from a shell (hook-enforced). A human confirms real response shapes and pastes a redacted example
   into `docs/Campus365_Integration.md` §6.
