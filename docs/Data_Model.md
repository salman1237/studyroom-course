# Data Model

**Read when:** changing DB tables, migrations or on-device storage. Update this file in the same change as the model.

## 1. Server (PostgreSQL 16, course-service)
Conventions: snake_case; `id` UUID primary keys unless a natural key is stated; `created_at`/`updated_at`
`timestamptz` default `now()`; money/marks as `numeric(7,2)`; JSON as `jsonb`.
Implemented in F004 (`apps/backend/app/modules/*/models.py`, migration `0001`): every timestamp is `timestamptz`;
closed value sets are `text` + named CHECK constraints (no PG enums: adding a value is a plain new migration);
constraint names follow `NAMING_CONVENTION` in `app/core/db.py` (`ck_<table>_<name>`, `uq_<table>_<cols>`, `fk_…`).
`created_at`/`updated_at` exist on `university`, `course`, `question_set`; `attempt` has `created_at` (received);
`question_set_release.imported_at`, `learner.first_seen_at/last_seen_at` and `import_run.started_at` play that role elsewhere.

| Table | Columns | Notes |
|---|---|---|
| `learner` | `uid` text PK (Campus365 uid), `username` text null, `first_seen_at`, `last_seen_at` | no email/name/phone stored (Rule B2); `DELETE /api/v1/me` (F060) removes it with all the learner's attempts (answers and corrections by cascade); a guide admin's uid in `guide_change.by_uid` and `guide_university.edited_by` (F077) stays: it is the staff audit trail of the public guide, not a student's data (D-057) |
| `university` | `code` text PK, `name_en`, `name_bn`, `negative_marking_default numeric(4,2)` | from catalogue `universities[]` |
| `course` | `id` text PK (`DU-A-bn`), `university_code` FK, `unit_code`, `language` (`bn`/`en`, CHECK), `title_en`, `title_bn`, `is_demo` bool (false), `is_active` bool (true) | one per target |
| `question_set` | `note_code` text PK, `course_id` FK, `academic_year`, `set_label` null, `twin_note_code` null, `current_release` text null (until the first release is imported), `status` | one per paper |
| `question_set_release` | `id` UUID (`gen_random_uuid()`), `note_code` FK, `release` text, `source_hash` text, `duration_min` int (> 0), `negative_marking numeric(4,2)` (≥ 0), `total_questions` int (> 0), `bundle` jsonb, `imported_at` | unique (`note_code`, `release`); unique (`id`, `note_code`) as the target of `attempt`'s composite FK; bundles are immutable |
| `question` | `id` text, `release_id` FK (cascade), `num` int (> 0), `subject_id` text, `answer` char(1) null (A–D, CHECK; null only when `held` or `bonus`, CHECK, D-018, migration `0002`), `held` bool, `bonus` bool (the source has a `bonus_reason`) | PK (`release_id`, `id`); unique (`release_id`, `num`); denormalised from the bundle for queries |
| `attempt` | `attempt_id` UUID PK (client-generated), `uid` FK, `note_code` FK, `release_id` FK, `mode`, `started_at`, `submitted_at`, `time_taken_seconds`, `mark numeric(7,2)` null, `percent numeric(5,1)` null, `scored_total`, `counts` jsonb, `by_subject` jsonb, `payload_hash` text, `client_mark numeric(7,2)` null, `client_percent numeric(5,1)` null, `created_at` | idempotency by `attempt_id` + `payload_hash`; `mode` ∈ `mock`/`practice`/`drill` (CHECK; P1 adds `ranked_mock` by migration); `mark`/`percent` set exactly when `mode = 'mock'` (CHECK; practice/drill are accuracy only); FK (`release_id`, `note_code`) → `question_set_release(id, note_code)`, so the release belongs to the set |
| `attempt_answer` | `attempt_id` FK (cascade), `question_id`, `choice` char(1) null (A–D), `outcome` (`right`/`wrong`/`blank`/`held`/`bonus`, CHECK), `flagged` bool | PK (`attempt_id`, `question_id`) |
| `attempt_correction` | `id` UUID, `attempt_id` FK (cascade), `from_release_id` FK, `to_release_id` FK (≠ from, CHECK), `old_mark`/`new_mark numeric(7,2)` null, `old_percent`/`new_percent numeric(5,1)` null, `corrected_question_ids` jsonb, `created_at`, `seen_at` null | one per re-grade of an attempt onto a newer release (F052, D-047, migration `0004`); the attempt row holds the new result |
| `guide_university` | `id` text PK (the university's code, e.g. `DU`), `doc` jsonb (the whole guide document, app/modules/universities/document.py; CHECK `doc->>'id' = id`), `name_en`, `name_bn`, `ownership` (`public`/`private`, CHECK, indexed), `category`, `division` null, `content_hash` (sha256 of the canonical JSON), `created_at`, `updated_at`, `loaded_at` null, `edited_by` null (Campus365 uid of the last admin-panel save), `edited_at` null | the university admission guide (F074, FR-21, migration `0005`; `edited_*` F077, `0006`); loaded from `content/universities/` by `python -m app.importer guide`, which leaves a university with `edited_at` set as the admins left it unless `--replace-panel-edits` (D-057); separate from `university` (the importer's course targets) |
| `guide_change` | `id` bigint identity PK, `university_id` text (no FK: the history outlives the row), `action` (`create`/`update`, CHECK), `by_uid` (the admin's Campus365 uid), `at`, `before_hash` null (null for a create), `after_hash`, `doc` jsonb (the whole document after the save); index (`university_id`, `at`) | every save in the guide's admin panel: who, when, what (F077, Q-32, migration `0006`); never updated or deleted |
| `import_run` | `id`, `started_at`, `finished_at`, `mode`, `sets_ok`, `sets_failed`, `report` jsonb | importer audit |

Indexes: `attempt(uid, note_code, submitted_at desc)`, `attempt_answer(question_id)`, `question(subject_id)`, and one per
foreign key used in lookups: `attempt(release_id)`, `course(university_code)`, `question_set(course_id)`.

**Migrations:** Alembic, async env. Autogenerate, then read and fix the file (enums, defaults, partial indexes).
Downgrade must be real. Committed migrations are frozen (hook-enforced). Test: upgrade → downgrade → upgrade on an empty DB
(`tests/test_migrations.py`, which also asserts the models and migrations don't drift). Tests use their own databases on
the compose server, created when missing and never dropped: `course_test` (rebuilt base → head once per run; each test in a
rolled-back transaction, fixture `db_session`) and `course_test_migrations` (emptied with `downgrade base`).

## 2. On device (drift, Flutter)
| Table | Columns | Notes |
|---|---|---|
| `bundles` | `note_code` PK, `release`, `etag`, `json` text, `downloaded_at` | public content; survives sign-out; one row per set, so a new release replaces the old answer keys (F032); listed and deleted one by one on the Downloads screen (F063: labels read with `json_extract`, size = UTF-8 bytes of `json`) |
| `preferences` | `key` PK, `value` text | plain preferences (F031: `targetCourseId`); never a token, uid or answer; the target is cleared at sign-out |
| `catalog_cache` | `key` PK (`courses`, `course:<course_id>`, `guide`, `guide:etag`), `json` text, `fetched_at` | the last course list and course details from course-service, so the papers list opens offline; public content, survives sign-out (F032). `guide`: the university guide exactly as `GET /api/v1/guide` served it, `guide:etag` its `ETag` (sent back as `If-None-Match`), so the Universities tab opens offline (F076) |
| `exam_sessions` | `attempt_id` PK (UUID v4), `course_id`, `note_code`, `release`, `mode`, `demo`, `started_at`, `end_at`, `seen_ms`, `boot_count` null, `boot_ms` null, `submitted_at` null, `status` (`running`/`drilling`/`submitted`/`synced`), `bundle` text, `owner_uid` null | one running mock at a time (partial unique index `one_running_exam`); `seen_ms` = largest elapsed time read, `boot_count`/`boot_ms` = Android's boot clock read with it (D-035); `bundle` = the paper exactly as started, so a new release in `bundles` never changes a running or unsynced attempt (F037); `owner_uid` = the Campus365 uid that started it, null in the demo (F039, D-037); `mode = drill` (F041, D-039): one session per set a subject drill draws from, `status = drilling` while open (any number, never blocks a mock; `end_at = started_at`, untimed), closed together into `submitted` with each set's own time |
| `exam_answers` | `attempt_id` FK (cascade), `question_id`, `choice` null, `flagged`, `updated_at`; PK (`attempt_id`, `question_id`) | written on every tap, before the screen changes (F037) |
| `attempt_results` | `attempt_id` PK FK (cascade), `result_json`, `source` (`local`/`server`) | the phone's grading at submit (F037); no row for an exam the phone could not grade (handed in ungraded); the server's replaces it (F039) |
| `correction_notices` | `attempt_id` PK FK (cascade), `course_id`, `note_code`, `old_mark`, `new_mark` (decimal text), `created_at` | a mock re-graded after a corrected answer key whose mark changed (F052, D-047): Course home shows it until dismissed; a later correction keeps the first `old_mark`; one that brings the mark back is removed |
| `sync_queue` | `id`, `kind` (`attempt`), `attempt_id` unique FK (cascade), `payload` text, `tries`, `next_try_at`, `last_error_code` null | written in the same transaction as the hand-in; `payload` = the exact `POST /api/v1/attempts` body, sent unchanged on every try; backoff 30 s doubling, at most 6 h; `last_error_code` is a code (`unavailable`, `unauthorized`, `conflict`, `http_422`, `bad_response`), never a message, and the result screen says why it waits from it; a try planned more than 6 h ahead is due at once (clock set back); the row goes when the server's result is stored (F039, D-037) |
| (question stats) | derived, not a table (F041, D-039) | each question's last outcome (drill order) and coverage come from grading the stored answers of the session's mocks and drills with the result's engine, so they can never disagree with a result and a sign-out wipe takes them with the attempts |
| `study_minutes` | `date` (local), `minutes` | counted only while an exam/practice screen is in the foreground |

Secure storage (not drift): `c365_access_token`, `c365_user_uid` (written at sign-in and at each launch check; F039 uses it to send only the signed-in student's attempts). Plain preferences: language, theme, chosen target, demo flag. Language (`language`: `en`/`bn`) and theme (`theme`:
`light`/`dark`) are drift `preferences` rows (F044, D-042), absent = follow the phone, kept at sign-out (not private). The daily reminder's time (`reminderTime`: `HH:MM`, F059, D-052) too: absent = off, kept at sign-out (a setting of this phone; the notification names nobody).
Sign-out wipes secure storage and every table except `bundles` and `catalog_cache` (Rule B6). The drift database is
`lib/core/db/app_database.dart` (schema version 1 at F032, 2 at F031 with `preferences`, 3 at F037 with the exam tables and
`PRAGMA foreign_keys = ON`, 4 with the boot clock columns, 5 at F039 with `owner_uid` and `sync_queue`, 6 at F052 with `correction_notices`; later features add their tables with a migration step,
tested by opening a file written at the previous version).
