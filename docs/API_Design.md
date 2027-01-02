# API Design (course-service)

**Read when:** adding or changing an endpoint. Also read Rules §D. The exported contract is
`packages/api-contract/openapi.json` (regenerate with `bash scripts/verify.sh contract`).

## 1. Conventions
- Base path `/api/v1`. JSON only, UTF-8. snake_case fields. Timestamps ISO-8601 UTC (`2026-12-23T10:00:00Z`).
- **Auth:** every route except health and the university guide (`/guide`, `/universities`: public facts, no student
  data, readable in the demo and before sign-in; F074) needs `Authorization: Bearer <Campus365 access token>`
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
  | 404 | `course_not_found`, `set_not_found`, `release_not_found`, `attempt_not_found`, `university_not_found`, `question_not_found`, `report_not_found`, `bank_university_not_found` |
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
| GET | `/api/v1/courses/{course_id}` | bearer | D | F018 | course detail + sets (code, year, set label, language, counts, duration, negative marking, release, `ranked`: a ranked-only paper, F050) |
| GET | `/api/v1/sets/{note_code}/bundle` | bearer | D | F018 | the full bundle (phase D includes answers + explanations); ETag/304; `?release=` a stored release (F052), served even after the question bank withdrew the set to a learner with an attempt on it (F079). A ranked-only set (F050), or its language twin, comes with every `answer`, `explanation` and `bonus_reason` null and `answers_withheld: true` until I have handed in its ranked mock (in either language); its ETag then starts `"W-`, so it never revalidates the full one |
| POST | `/api/v1/attempts` | bearer | D | F020 | submit a mock/practice attempt → graded result; 409 `ranked_only` for a ranked-only set (F050), 422 for `mode: ranked` |
| GET | `/api/v1/attempts` | bearer | D | F020 | my attempts (filter `course_id`, `note_code`); each item names its `course_id` (F132) |
| GET | `/api/v1/attempts/{attempt_id}` | bearer | D | F020 | one attempt with per-question outcomes |
| GET | `/api/v1/me/progress?course_id=` | bearer | D | F021 | accuracy by subject, mocks, best/last per set, readiness inputs |
| GET | `/api/v1/me/corrections?course_id=` | bearer | P1 | F052 | my re-graded attempts the app has not stored yet |
| POST | `/api/v1/me/corrections/{correction_id}/seen` | bearer | P1 | F052 | the app stored the re-graded result (204) |
| POST | `/api/v1/reports` | bearer | P1 | F061 | report a question of the release I saw `{note_code, release, question_id, reason, note?}`; `reason` one of `wrong_answer`, `wrong_question`, `typo`, `image`, `other`; `note` ≤ 500 code points (as Postgres `char_length` counts; the app limits the same unit), blank = none → `{report_id, status, created_at}`: 201 new, 200 when it replaced my open report on that question (one open report per learner and question); 404 `question_not_found`; 422 |
| DELETE | `/api/v1/me` | bearer | P1 | F060 | delete my course data: attempts (with answers and corrections) and my learner row; 204, also when there was nothing; 401, 503 |
| POST | `/api/v1/me/account-deletion` | bearer (checked now) | P1 | F118 | ask for my Campus365 account to be deleted: my course data goes now, staff get the request; 202 `{requested_at}`; again → the first request stays; 401, 503 |
| POST | `/api/v1/account-deletion` | none: `{email, password}` of Campus365 | P1 | F118 | the same from the public page `/delete-account`; 202; 401 `credentials_invalid`, 429 `too_many_tries` (ten refused sign-ins in a minute, per process), 503 |
| POST | `/api/v1/ranked/{note_code}/start` | bearer | P1 | F050 | start my one ranked mock of a ranked-only paper → `{attempt_id, note_code, release, started_at, ends_at, upload_by, server_time, bundle}` (the bundle without answers; times on the server's clock: `ends_at` = start + duration, `upload_by` = `ends_at` + the grace window, 24 h); 201 new, 200 the same attempt and times when started before and not handed in; 409 `ranked_already_taken` (`details.attempt_id`, `details.note_code`) once handed in, or when started in the other language (a paper and its twin are one ranked mock); 404 `ranked_set_not_found` |
| POST | `/api/v1/ranked/{note_code}/submit` | bearer | P1 | F050 | hand it in `{attempt_id, release, submitted_at, answers, flags}` (`submitted_at` on the server's clock; kept between the start and the earliest of its receipt and `upload_by`; a retry keeps the first one) → the graded `AttemptResult` (`mode: ranked`) + `on_time` (handed in by `ends_at` + 1 min and received by `upload_by`: it counts as ranked) + `bundle` (the paper with its answers, of the release it was graded on: a correction imported meanwhile moves it, F052; released even if the set was hidden since). The same body again: the stored result; a different one: 409 `attempt_conflict`; 404 `ranked_attempt_not_found` (not my ranked attempt of that paper); 422 another release |
| GET | `/api/v1/bank/universities` | bearer | P1 | F111 | universities and admission tests with ready questions in the question bank: `{items: [{code, name, questions, verified}], questions}`, most first |
| GET | `/api/v1/bank/subjects?university=` | bearer | P1 | F111 | subjects and their chapters with ready questions, of one university or all; 404 `bank_university_not_found`; `asked=repeated\|once` (F120) |
| GET | `/api/v1/bank/questions?seed=` | bearer | P1 | F111 | practice questions with answers, shuffled by `seed` (pages of one seed never repeat); filters `university`, `subject`, `chapter`, `language`, `verified_only`; `per_page` ≤ 50. `verified: false` must be shown as "answer not verified yet". Never a mark; nothing is stored; `raw` is never served; with a ranked-only paper listed (F050) every question asked at its university and session, or with the stem of one of its questions, stays out; `asked=repeated\|once`, and each question's different tests in `asked` with `times_asked` (F120) |
| POST | `/api/v1/bank/practices` | bearer | P1 | F129 | hand in a practice from the question bank: `{practice_id, course_id?, seconds, answers: {id: letter or null}}` (1-50); course-service grades it with the bank's keys. Answers `{right, wrong, skipped, xp}`. Idempotent by `practice_id`; another student's id is 409 `practice_conflict`. A question no longer shown is left out |
| GET | `/api/v1/leaderboard?timeframe=weekly\|monthly\|all` | bearer | P1 | F129 | students by XP, usernames only: `{entries[], current_user_entry, total_participants, points_to_next, visible}`; `course_id` narrows it to XP earned for that course's unit; weeks start on Sunday, Bangladesh time; everyone who signed in is listed, with 0 XP too, except on a unit's board (F134) |
| GET | `/api/v1/me/xp` | bearer | P1 | F129 | my XP (total, this week, today), whether I am on the boards, and what earns how much |
| GET | `/api/v1/me/performance` | bearer | P1 | F133 | everything stored of me in every course, mocks, drills and question-bank practice: `{answered, right, accuracy, unverified, minutes, mocks{count, average, best}, drills, bank_practices, active_days, days[], by_subject[], xp}`; also in the console's student detail as `performance` |
| GET | `/api/v1/admin/insights/questions?source=&order=&subject=&university=&at_least=&page=&per_page=` | admin | P1 | F135 | the questions of the papers (`source=papers`) or the question bank, hardest or easiest first, with how many students answered, the share right and the wrong option chosen most; no student is named (D-106) |
| GET | `/api/v1/admin/insights/students/{uid}/questions?source=&page=&per_page=` | admin | P1 | F135 | the questions one student got wrong, those still wrong first |
| GET | `/api/v1/me/preferences` | bearer | P1 | F134 | my choices in the app: `{saved, choices: {name: text}}`; `saved` false: I never saved any |
| PATCH | `/api/v1/me/preferences` | bearer | P1 | F134 | keep these changes (204), the others stay; `null`: back to the default; a name that isn't one of the seven is 422 |
| POST | `/api/v1/me/leaderboard` | bearer | P1 | F129 | `{visible}`: be on the boards or not (204) |
| GET | `/api/v1/guide` | none | P1 | F074 | the whole university admission guide `{universities: [document…], updated_at}` for the app's offline copy; `ETag` (sha256 over ids and content hashes), `If-None-Match` → 304; `Cache-Control: public, max-age=0, must-revalidate` |
| GET | `/api/v1/universities` | none | P1 | F074 | a page of university summaries sorted by English name; filters `ownership`, `category`, `division`, `q` (name, short name or code, EN or BN); 422 for an unknown value |
| GET | `/api/v1/universities/{university_id}` | none | P1 | F074 | one university's guide document; 404 `university_not_found` |
| POST | `/api/v1/admin/session` | none (body: Campus365 email and password) | P1 | F081 | admin console sign-in: Campus365 login, then `me`; the uid must be in `ADMIN_UIDS` (D-068; `GUIDE_ADMIN_UIDS` alone isn't enough) → `{token, uid, username}`; 401 `credentials_invalid`; 403 `not_admin` with `details.uid` (the account is signed out again, so the person can hand their uid to an admin); 503 `identity_unavailable` |
| GET | `/api/v1/admin/me` | console admin | P1 | F081 | the signed-in admin `{uid, username}`, checked with Campus365 now; 401; 403 `not_admin`; 503 `identity_unavailable` |
| DELETE | `/api/v1/admin/session` | bearer | P1 | F081 | Campus365 logout for the console's token; 204 |
| GET | `/api/v1/admin/overview` | console admin | P1 | F082 | counted from stored rows: `courses.live` (with a visible paper, D-024), `papers.live` / `papers.hidden` (withdrawn), `students.total` / `students.active_7d` (learners by `last_seen_at`), `reports.open`, `attempts.days` (14 Asia/Dhaka days, oldest first, counts per mode by `submitted_at`, the phone's hand-in time: an attempt synced later counts on that day), `imports.last_run` / `imports.last_full_run` (the newest finished `all` run: `sets_ok`; `sets_failed` = not imported, split into `sets_refused` (the checks) and `sets_errored` (fetch, storage, bundle file or a bug) from `report.sets[].error_kind`, both null when the run didn't record reasons; `aborted` (later sets not tried); `withdrawal_refused`), `imports.next_sync_at` (`CATALOG_SYNC_AT`) and `imports.sync_overdue` (no `all` run finished since the last sync time, 3 h grace, and none started since is still going, unless it has been going 6 h); students exclude console admins and guide editors; 401; 403 `not_admin`; 503 |
| GET | `/api/v1/admin/courses` | console admin | P1 | F083 | every stored course by id `{items: [{id, title{en,bn}, university_code, unit_code, language, is_demo, is_active, papers_live, papers_hidden, held_questions}]}`: `papers_live` as students see them (D-024), `papers_hidden` withdrawn by the question bank, `held_questions` in the current releases; read-only; 401; 403 `not_admin`; 503 |
| GET | `/api/v1/admin/courses/{course_id}` | console admin | P1 | F083 | `{course, papers: [{note_code, academic_year, set_label, twin_note_code, status, visible, ranked, releases: [{release, current, imported_at, total_questions, duration_min, negative_marking, held, bonus, held_nums}]}]}`, papers newest year first, releases newest first; never a question, option, answer or explanation (the bundle isn't read); 404 `course_not_found` |
| GET | `/api/v1/admin/import-runs` | console admin | P1 | F083, F088 | importer runs newest first, paginated (`page`, `per_page` 1-100, 20): each as `imports.last_run` in the overview plus `id`, `withdrawn` (how many sets it hid), `planned` (sets the run will import, null until it has read the catalogue), `started_by_username` and `started_from_console` (true for Import now); the page's `import_running` says whether an import holds the import lock now (an unfinished run whose process died doesn't count) |
| POST | `/api/v1/admin/import-runs` | console admin | P1 | F088 | Import now: starts `import --all` (every PUBLISHED set, the same as the daily sync) in course-service's background and answers 201 with the new run (as in the list) once it is stored; the run then updates as each set finishes. One import at a time across course-service and the daily sync (a PostgreSQL advisory lock): 409 `import_running` while one runs; 503 `db_unavailable` when the database doesn't answer (nothing started) |
| GET | `/api/v1/admin/import-runs/{run_id}` | console admin | P1 | F083, F089 | `{run, sets: [{note_code, outcome, release, questions, held, bonus, course_id, error, error_kind, twin_note_code, latex_fallbacks, html_removed, regraded, regrade_not_comparable, regrade_failed, regrade_reasons}], withdrawn: [{note_code, status}], withdrawal_error}` from `import_run.report`, read defensively (entries without a note code are left out, non-numbers count as 0; `outcome` `unknown` when none was stored), `error` (why a run stopped before its first set, e.g. no PUBLISHED set, or null) and `import_running` (as in the list); 404 `import_run_not_found`; 422 for an id that isn't a UUID |
| GET | `/api/v1/admin/papers/{note_code}/imports` | console admin | P1 | F089 | one paper's import history: every run whose report tried it or hid it as withdrawn, newest first, paginated (`page`, `per_page` 1-100, 20): `{note_code, items: [{run, set, withdrawn}], page, per_page, total}` (`set` as in a run's `sets`, null when the run only withdrew it); a note code no run named is an empty history, not 404; 422 for a code outside `[A-Za-z0-9_.-]{1,64}` |
| GET | `/api/v1/admin/ranked` | console admin | P1 | F083 | the ranked-only list as loaded at start-up `{source, grace_hours, items: [{note_code, stored, course_id, status, twin_note_code, twin_stored, twin_status}]}` (the twin found from either side's link, so a listed paper imported only in its other language shows as taken through its twin); it changes only in git (D-060), so there is no write route |
| POST | `/api/v1/admin/guide/session` | none (body: Campus365 email and password) | P1 | F077 | guide admin sign-in: Campus365 login, then `me`; the uid must be in `GUIDE_ADMIN_UIDS` → `{token, uid, username}` (the Campus365 token); 401 `credentials_invalid`; 403 `not_guide_admin` (signed out again); 503 `identity_unavailable`. Nothing stored |
| DELETE | `/api/v1/admin/guide/session` | bearer | P1 | F077 | Campus365 logout for the panel's token; 204 |
| GET | `/api/v1/admin/guide/universities` | guide admin | P1 | F077, F086 | every university `{id, name, ownership, category, division, unit_count, oldest_check, version, updated_at, edited_by, edited_at}`; 403 `not_guide_admin` |
| GET | `/api/v1/admin/guide/universities/{university_id}` | guide admin | P1 | F077 | `{doc, version, edited_by, edited_at}`; `version` = the content hash; 404 |
| PUT | `/api/v1/admin/guide/universities/{university_id}` | guide admin | P1 | F077 | add (`version` null) or edit with the whole document `{doc, version}`, validated like a content file; recorded in `guide_change`; 422 `document_invalid` (`details.problems`), 409 `edit_conflict` (`details.version`: the current one) → `{version, changed}` |
| GET | `/api/v1/admin/reports` | guide admin (Q-39) | P1 | F061 | question reports, the last made or replaced first `{items: [{report_id, note_code, release, question_id, num, subject_id, reason, note, status, created_at, updated_at, reporters, done_by_username, done_at}]}`; never who reported; `status` `open` (default), `done` or `all`; `limit` 1-500 (200); `Cache-Control: no-store` |
| GET | `/api/v1/admin/reports/{report_id}` | guide admin (Q-39) | P1 | F084 | one report `{report, current_release, question: {id, num, subject, stem, svg, options: [{letter, field}], answer, explanation, held, bonus, bonus_reason}, answers: {attempts, picked{A..D}, blank, right, wrong}}`: the question exactly as imported in the release the student saw (fields `{html, latex_ok}` from the bundle, key included), `current_release` the set's live one (differs after a correction), `answers` over every attempt of that release; never who reported; 404 `report_not_found`; `Cache-Control: no-store` |
| POST | `/api/v1/admin/reports/{report_id}/done` | guide admin (Q-39) | P1 | F061 | mark a report done (who and when kept; again changes nothing); 204; 404 `report_not_found` |
| GET | `/api/v1/admin/students?q=&page=&per_page=` | console admin | P1 | F085 | students, most recently seen first `{items: [{uid, username, first_seen_at, last_seen_at, attempts: {mock, practice, drill, ranked}, courses: [{id, title{en,bn}\|null}]}], page, per_page, total}`; `q` (at most 100) matches part of a username (any case; `%`, `_` literal) or a whole uid; console admins and guide editors left out (as in the overview's count); never email, name or phone |
| GET | `/api/v1/admin/students/{uid}` | console admin | P1 | F085 | one student `{uid, username, first/last_seen_at, staff, attempts{by mode}, courses: [{course, progress}], recent_attempts (latest 20: mode, release, mark, percent, counts, corrected), reports{open,total}, ranked}`; `progress` is exactly GET /api/v1/me/progress for that course (null for a course no longer offered); 404 `student_not_found` |
| POST | `/api/v1/admin/students/{uid}/deletion` | console admin | P1 | F085 | body `{confirm}` = the username as stored (the uid if none); deletes what DELETE /api/v1/me deletes (attempts with answers and corrections, reports, ranked mocks, the learner row) in one transaction under the learner row's lock; 201 `{id, uid_hash, by_uid, by_username, at, attempts, reports, ranked}` recorded in `learner_deletion`; 404 `student_not_found`, 422 `confirmation_mismatch` (nothing deleted); 503 `db_unavailable` (rolled back) |
| GET | `/api/v1/admin/deletions?page=&per_page=` | console admin | P1 | F085 | the deletion records, newest first `{items, page, per_page, total}` |
| GET | `/api/v1/admin/account-deletions?status=open\|closed&page=&per_page=` | console admin | P1 | F118 | requests to delete an account: open (oldest first, with uid and username) or closed (latest first, without) |
| POST | `/api/v1/admin/account-deletions/{request_id}/close` | console admin | P1 | F118 | `{outcome: deleted\|withdrawn, confirm}`; `confirm` = the username (the uid if none); `deleted` also deletes course data made since; empties uid and username; 404, 409 `account_deletion_closed`, 422 `confirmation_mismatch` |
| GET | `/api/v1/admin/guide/changes` | guide admin | P1 | F077 | panel saves, newest first `{id, university_id, action, by_uid, by_username, at, before_hash, after_hash}`; `university_id`, `limit` (1-200, 50) |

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
           "held_count": 2, "bonus_count": 0, "bonus_only_count": 0, "duration_min": 45, "negative_marking": "0.25",
           "twin_note_code": null}]}
```
`academic_year` is a sort key; show `year_label` (from the release's bundle). Counts come from the stored question rows
of the current release. `held_count` questions are shown but never scored. A question can be both held and bonus and
then counts in both: held wins (never scored), so never add `bonus_count` to the maximum mark on its own.
`bonus_only_count` (F078, Q-14): the bonus questions without an answer key (not held), included in `bonus_count`;
they are never answered right, so the phone leaves them out of coverage. The grading
rules decide (`content/grading/rules.json`). `negative_marking` is a decimal string with the column's two places
(`"0.25"`, `"0.20"`, `"0.00"`): parse it as a decimal, never compare it as text. `twin_note_code` is `null` unless
the twin is itself served, so it can drive a "switch language" action directly; the bundle's own `twin_note_code` is the
source's value and may name a set that is not served.
`mark_per_correct` is the paper's own mark per right answer (F115: RU `"1.25"`), null where it is 1; the bundle carries it as a
number, with `rules_source` `{en, bn}` when the paper doesn't print its time and marking. An attempt's result then has
`full_marks` (`"93.75"`), what its scored questions are worth together; null means 1 each, so `scored_total`.

`GET /api/v1/sets/{note_code}/bundle` → the current release's bundle exactly as stored (`content/catalog/bundle.schema.json`;
phase D includes answers and explanations, Q-06). `ETag` is `"<release>:<first 16 hex of the sha256>"`. `If-None-Match`
uses weak comparison (`W/` ignored, a list, or `*`): a match → `304` with no body and the same `ETag`/`Cache-Control`.
A new release changes the tag, so an old copy gets the new bundle.
`?release=<release>` (F052) serves that stored release of a visible set instead of the current one, with its own tag:
the app takes a re-graded attempt's own paper with it (a later release that corrected nothing leaves the attempt where
it is). An unknown release → `404 set_not_found`; a value that is not a release name (`[A-Za-z0-9._-]`, ≤ 64) → `422`.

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

**F020 details (D-026):**
- Unknown fields are refused (422). Times must carry a timezone, lie in 2020-2100, with `started_at ≤ submitted_at ≤
  started_at + 7 days`. At most 500 answers and 500 flags; a flag must name a question of the paper (practice/drill:
  one of the answered questions). **The app must never send `submitted_at` before `started_at`** (a clock moved
  backward): derive it from monotonic elapsed time (Exam_Engine_Spec §3), or the attempt is refused for good.
- `client_result.mark`/`percent` are decimal strings (`"61.75"`, `"68.6"`), never JSON numbers. `grade_matches_client`
  is `true` when the mark (and the percent, if sent) equal the server's; `null` without a `client_result` and for
  practice/drill. A mismatch logs
  `grade_mismatch` (attempt id, set, release only) and the server's result stands.
- **mock:** graded over the whole paper; a question missing from `answers` is blank. `time_taken_seconds` =
  `min(submitted_at, started_at + duration_min) − started_at` (a late upload is not time taken).
- **practice / drill:** graded over the questions in `answers` only (the ones shown; `null` = skipped). `mark`,
  `percent` and the per-subject marks are `null` (accuracy only, Exam_Engine_Spec §1); `time_taken_seconds` is not
  capped. A drill that drew questions from several sets is sent as **one attempt per set** (each with its own
  `attempt_id`), since an attempt names one release.
- Idempotency: the payload is hashed canonically (times in UTC, answers by id, flags sorted, a mock's `null` answers
  dropped since missing = blank, client decimals at fixed places: `"61.7"` = `"61.70"`), so the same attempt sent
  again with another offset, key order or spelling is the same. **The app resends the queued payload unchanged**; on
  `409` it reads `GET /attempts/{attempt_id}` (its own stored attempt) instead of dropping the result. Same id + same hash → `200` with the stored result
  (not re-graded). Same id + different payload, **or another learner's id**, → `409 attempt_conflict` (no details).
- `404 set_not_found` (no such set) / `release_not_found` (the set exists, the release does not). `500 internal_error`
  when the stored paper or the rules cannot grade valid input (logged as `grading_failed`; nothing stored): the app
  keeps the attempt queued. `503 db_unavailable` on every attempts route when the database is down.
- `by_subject` lists subjects in paper order (first question of each subject), in every response.
- `GET /api/v1/attempts?course_id=&note_code=&page=&per_page=` → `{"items": [<result>], "page", "per_page",
  "total"}`, my attempts only, newest `submitted_at` first. `GET /api/v1/attempts/{attempt_id}` → the result plus
  `answers: [{question_id, num, choice, outcome, flagged}]` in paper order; someone else's id → `404
  attempt_not_found`. Stored outcomes are `right`/`wrong`/`blank`/`held` by the student's choice (`bonus` is not used
  yet; Q-14).

`GET /api/v1/me/progress?course_id=DU-B-bn` (F021, D-027) → my progress in one course, from stored attempts only:
```json
{"course_id": "DU-B-bn", "mock_count": 2, "readiness": 70,
 "readiness_inputs": {"accuracy": "63.2", "coverage": "100.0", "minutes_last_7_days": 70},
 "by_subject": [{"subject": "bangla", "right": 30, "wrong": 6, "answered": 36, "accuracy": "83.3"}],
 "sets": [{"note_code": "DU_B_2025-26", "mock_count": 2,
           "best": {"attempt_id": "…", "release": "v1-2026-12-14", "mark": "58.00", "percent": "100.0",
                    "submitted_at": "2026-12-23T10:30:00Z"},
           "last": {"…": "…"}}]}
```
- `readiness` is `null` until the first mock (shown as "—"); `readiness_inputs.accuracy` (A) is `null` then too.
- A = mean percent of the last 3 mocks; C = % of the course's scorable (not held) questions in its current releases
  answered right at least once, in any mode and any release of that set; minutes = time taken in attempts submitted in
  the last 7 days and not after the server's now (a mock's is capped at its duration; a practice/drill counts at most
  180 minutes, Q-15). `readiness` is computed from A exact and C as returned (1 decimal), per Exam_Engine_Spec §6.
- `by_subject`: right/wrong over every answer in every mode (blank and held are not answers), sorted by subject id;
  `accuracy` is `null` before an answer. FR-7.3's "≥ 10 answers" uses `answered`.
- `sets`: sets with a mock, latest mock first; `best` = highest mark (latest on a tie), any release.
- 404 `course_not_found` (unknown or inactive course); 422 without `course_id`; 503 `db_unavailable`.

`GET /api/v1/me/corrections?course_id=` (F052, D-047) → my attempts re-graded after a corrected release whose
correction my app has not marked seen, newest first, at most 100:
```json
{"items": [{"correction_id": "…", "attempt_id": "…", "note_code": "DU_B_2025-26", "course_id": "DU-B-bn",
            "mode": "mock", "from_release": "v1-2026-12-14", "to_release": "v2-2026-12-20",
            "old_mark": "40.25", "new_mark": "41.50", "old_percent": "69.4", "new_percent": "71.6",
            "corrected_question_ids": ["dub202526_1_01"], "created_at": "2026-12-24T21:00:05Z"}]}
```
- Marks and percents are `null` for practice/drill. The attempt itself (`GET /attempts/{id}`, the list) now reads on
  `to_release` with the re-graded result; its `grade_matches_client` is `null` (the app's mark was for the old key).
- `POST /api/v1/me/corrections/{correction_id}/seen` → 204 once the app has stored the new result; repeating it is
  fine; someone else's or an unknown id → `404 correction_not_found`. `503 db_unavailable` on both routes.
- An attempt submitted on an older release after a correction is re-graded at submit: the POST answers with the
  re-graded result on the current release, and a correction is listed for it (the phone showed the old key's mark).

`DELETE /api/v1/me` (F060, D-050) → 204 with no body. Deletes, in one transaction, every attempt of the signed-in
learner (their answers and corrections go by `ON DELETE CASCADE`) and their `learner` row. Campus365 keeps the account;
course-service never stores more. Repeating it is 204. A later request starts over (the learner row comes back with
the next sign-in check or attempt). 401 `auth_required` / `token_invalid`, 503 `identity_unavailable` /
`db_unavailable` (nothing deleted; also when a request racing the delete wrote a row: trying again finishes it).
The learner row is locked first (`SELECT … FOR UPDATE`), so an attempt stored at the same moment waits and then
starts over. Logged as `course_data_deleted` with the number of attempts only, or `course_data_delete_failed` with
the error type only.

`POST /api/v1/me/account-deletion` (F118, D-090) → 202 `{requested_at}`. Campus365 has no endpoint that deletes an account,
so course-service deletes the course data (as `DELETE /me`) and stores a request for staff, both in one transaction: a 503
means neither happened. `POST /api/v1/account-deletion` is the same without the app (Google Play asks for such a page): the
body's Campus365 sign-in proves whose account it is, is passed on once, signed out again at once, and never stored or
logged. One open request per student (a partial unique index). Logged as `account_deletion_requested` and
`account_deletion_closed` with the uid's hash only. `GET /admin/overview` gives `account_deletions {open, oldest_at}`.

`GET /auth/google/callback` (F064, D-091; not in the contract): the page Google sends the browser to. The same static page
whatever the address holds; its script passes `code`, `state` and `error` on to the app.

**University guide (F074, FR-21).** A university's document is `apps/backend/app/modules/universities/document.py`: `id`
(its code, `DU`; private universities `P-NSU`), `name` `{en, bn}`, `short_name` `{en, bn}` (absent when no source gives
one; null in the list), `profile` (ownership, category, admission test (absent/null when unsourced), established,
website, Wikipedia, helplines), `location` (division, district, address, lat/lng), `campus` (intro, facilities, directions: F126), `units` (session, seats, fee,
application window, exam date, circular), `halls`, `departments`, `rankings`, `transport` (mode, origin, description,
cost range in taka), `living` (monthly cost range), and `sources` (title, URL, date checked). Every section names its
sources; absent facts are absent keys, never nulls. Loaded from `content/universities/` (`python -m app.importer guide`).
The admin console's University guide section (F086) edits the guide with the `admin/guide` routes. The F077 page at
`/admin/guide` (outside `/api/v1` and the contract: three static files under a strict Content-Security-Policy) still
calls the same routes and is kept until the human decides to remove it (D-069, Q-43). Every admin answer is
`Cache-Control: no-store`. `GET /api/v1/admin/guide/universities` rows also carry `category`, `division`, `unit_count`
and `oldest_check` (the earliest source `checked` date) for the console's filters.
The admin console (F081-F087, D-068) is a separate static app (`apps/admin`) at https://admissionaid.salmandev.io;
its nginx forwards `/api/` to course-service, so it calls the routes above from its own origin (no CORS, no
cookies). Console admins are `ADMIN_UIDS` only; they may also use the guide routes, but a guide editor
(`GUIDE_ADMIN_UIDS`) doesn't get the console; it edits the guide on the `/admin/guide` page. The token is kept in the tab's sessionStorage only.
The API docs (F087) are the console's `/docs` page, public (no sign-in), built from the committed
`packages/api-contract/openapi.json` at build time: every operation grouped by tag with its auth, parameters, body
fields and status codes, a curl line for `https://api-studyroom.salmandev.io`, and the file to download. Its try-it
sends reads (GET) only: public ones without a token, admin and staff ones with the signed-in admin's session; never a
write, and never a student route with the admin's token (D-070, Q-44). A test fails if an operation of the contract
is missing from the page, so a new route is documented by `verify.sh contract` alone.

## 4. Versioning
Breaking changes need `/api/v2`. Additive fields are allowed in v1; the app must ignore unknown fields.
