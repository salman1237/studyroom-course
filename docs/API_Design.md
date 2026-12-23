# API Design (course-service)

**Read when:** adding or changing an endpoint. Also read Rules §D. The exported contract is
`packages/api-contract/openapi.json` (regenerate with `bash scripts/verify.sh contract`).

## 1. Conventions
- Base path `/api/v1`. JSON only, UTF-8. snake_case fields. Timestamps ISO-8601 UTC (`2026-12-23T10:00:00Z`).
- **Auth:** every route except health needs `Authorization: Bearer <Campus365 access token>`
  (`docs/Campus365_Integration.md` §3). The dependency `current_learner` returns `{uid, username}`. It may commit the
  request's session (the learner upsert on a cache miss), so it must resolve before anything in the request writes; it
  refuses a session with pending changes. The contract marks bearer routes with the `HTTPBearer` security scheme.
- **Errors (one envelope):**
  ```json
  {"error": {"code": "set_not_found", "message": "No question set DU_A_1999-00.", "details": {}}}
  ```
  | HTTP | code examples |
  |---|---|
  | 400 | `bad_request` |
  | 401 | `auth_required`, `token_invalid` |
  | 404 | `course_not_found`, `set_not_found`, `attempt_not_found` |
  | 409 | `attempt_conflict` (same `attempt_id`, different payload) |
  | 422 | `validation_error` (Pydantic details in `details`) |
  | 503 | `identity_unavailable`, `db_unavailable` |
- **Pagination:** `?page=1&per_page=20` (max 100) → `{"items": [...], "page": 1, "per_page": 20, "total": 87}`.
- **Idempotency:** `POST /attempts` uses a client-generated UUID `attempt_id`. Same id + same payload → `200` with the stored
  result. Same id + different payload → `409 attempt_conflict`.
- **Caching:** bundles have `ETag: "<release>:<source_hash prefix>"` and `Cache-Control: private, max-age=0, must-revalidate`.
- **Localized labels:** `{"en": "...", "bn": "..."}`.

## 2. Catalogue
| Method | Path | Auth | Phase | Feature | Purpose |
|---|---|---|---|---|---|
| GET | `/api/v1/health` | none | D | F002 | liveness `{"status": "ok"}` |
| GET | `/api/v1/health/ready` | none | D | F003 | DB reachable → 200, else 503 |
| GET | `/api/v1/me` | bearer | D | F017 | `{uid, username}` as seen by course-service (debug/handshake); 401 `auth_required`/`token_invalid`, 503 `identity_unavailable` |
| GET | `/api/v1/courses` | bearer | D | F018 | list courses (targets) with set counts and languages |
| GET | `/api/v1/courses/{course_id}` | bearer | D | F018 | course detail + sets (code, year, set label, language, counts, duration, negative marking, release) |
| GET | `/api/v1/sets/{note_code}/bundle` | bearer | D | F018 | the full bundle (phase D includes answers + explanations); ETag/304 |
| POST | `/api/v1/attempts` | bearer | D | F019 | submit a mock/practice attempt → graded result |
| GET | `/api/v1/attempts` | bearer | D | F019 | my attempts (filter `course_id`, `note_code`) |
| GET | `/api/v1/attempts/{attempt_id}` | bearer | D | F019 | one attempt with per-question outcomes |
| GET | `/api/v1/me/progress?course_id=` | bearer | D | F021 | accuracy by subject, mocks, best/last per set, readiness inputs |
| POST | `/api/v1/reports` | bearer | P1 | — | report a question |
| DELETE | `/api/v1/me` | bearer | P1 | — | delete my course data |
| POST | `/api/v1/ranked/{note_code}/start` · `/submit` | bearer | P1 | — | ranked mock without answers in the bundle |

## 3. Key schemas

**Course id:** `<university_code>-<unit_code>-<language>`, e.g. `DU-A-bn`, `DU-A-en`, `JU-A-bn`.

`POST /api/v1/attempts` request:
```json
{
  "attempt_id": "0b9c1d1e-6a43-4c39-9a0e-3a6f2c0e9b11",
  "note_code": "DU_A_2025-26",
  "release": "v1-2026-12-14",
  "mode": "mock",
  "started_at": "2026-12-23T09:00:00Z",
  "submitted_at": "2026-12-23T09:43:00Z",
  "answers": {"dua202526_1_01": "B", "dua202526_1_02": null},
  "flags": ["dua202526_1_07"],
  "client_result": {"mark": "61.75", "percent": "68.6"}
}
```
Response `200`:
```json
{
  "attempt_id": "…", "note_code": "DU_A_2025-26", "release": "v1-2026-12-14", "mode": "mock",
  "mark": "61.75", "percent": "68.6", "scored_total": 90,
  "counts": {"right": 66, "wrong": 17, "blank": 7, "bonus": 0, "held": 0},
  "by_subject": {"physics": {"mark": "11.50", "percent": "76.7", "right": 12, "wrong": 2, "blank": 1}},
  "time_taken_seconds": 2580,
  "grade_matches_client": true
}
```
Rules: unknown question ids → 422; answers outside A–D or null → 422; `release` must exist for that set (an older
release is allowed and graded against that release).

## 4. Versioning
Breaking changes need `/api/v2`. Additive fields are allowed in v1; the app must ignore unknown fields.
