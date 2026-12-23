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
| POST | `/api/v1/attempts` | bearer | D | F020 | submit a mock/practice attempt → graded result |
| GET | `/api/v1/attempts` | bearer | D | F020 | my attempts (filter `course_id`, `note_code`) |
| GET | `/api/v1/attempts/{attempt_id}` | bearer | D | F020 | one attempt with per-question outcomes |
| GET | `/api/v1/me/progress?course_id=` | bearer | D | F021 | accuracy by subject, mocks, best/last per set, readiness inputs |
| POST | `/api/v1/reports` | bearer | P1 | — | report a question |
| DELETE | `/api/v1/me` | bearer | P1 | — | delete my course data |
| POST | `/api/v1/ranked/{note_code}/start` · `/submit` | bearer | P1 | — | ranked mock without answers in the bundle |

## 3. Key schemas

**Course id:** `<university_code>-<unit_code>-<language>`, e.g. `DU-A-bn`, `DU-A-en`, `JU-A-bn`.

**Visible content (F018, D-024):** active courses, and their `PUBLISHED` sets whose current release is stored. One rule
for every route, so `set_count`, `sets` and the bundle route agree. A hidden course or set is `404` on every route,
the same as an unknown one (`If-None-Match: *` included).

`GET /api/v1/courses` → a page of courses, sorted by university, unit, language:
```json
{"items": [{"id": "DU-B-bn", "university_code": "DU", "unit_code": "B", "language": "bn",
            "title": {"en": "DU Unit-B", "bn": "…"}, "set_count": 1}],
 "page": 1, "per_page": 20, "total": 2}
```
`GET /api/v1/courses/{course_id}` → the same fields plus `sets`, newest `academic_year` first:
```json
{"id": "DU-B-bn", "…": "…", "set_count": 1,
 "sets": [{"note_code": "DU_B_2025-26", "academic_year": "2025-26", "year_label": {"en": "2025–26", "bn": "…"},
           "set_label": null, "language": "bn", "release": "v1-2026-12-14", "question_count": 60,
           "held_count": 2, "bonus_count": 0, "duration_min": 45, "negative_marking": "0.25",
           "twin_note_code": null}]}
```
`academic_year` is a sort key; show `year_label` (from the release's bundle). Counts come from the stored question rows
of the current release. `held_count` questions are shown but never scored. A question can be both held and bonus and
then counts in both: held wins (never scored), so never add `bonus_count` to the maximum mark on its own; the grading
rules decide (`content/grading/rules.json`). `negative_marking` is a decimal string with the column's two places
(`"0.25"`, `"0.20"`, `"0.00"`): parse it as a decimal, never compare it as text. `twin_note_code` is `null` unless
the twin is itself served, so it can drive a "switch language" action directly; the bundle's own `twin_note_code` is the
source's value and may name a set that is not served.

`GET /api/v1/sets/{note_code}/bundle` → the current release's bundle exactly as stored (`content/catalog/bundle.schema.json`;
phase D includes answers and explanations, Q-06). `ETag` is `"<release>:<first 16 hex of the sha256>"`. `If-None-Match`
uses weak comparison (`W/` ignored, a list, or `*`): a match → `304` with no body and the same `ETag`/`Cache-Control`.
A new release changes the tag, so an old copy gets the new bundle.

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
