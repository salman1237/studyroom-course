# Data Model

**Read when:** changing DB tables, migrations or on-device storage. Update this file in the same change as the model.

## 1. Server (PostgreSQL 16, course-service)
Conventions: snake_case; `id` UUID primary keys unless a natural key is stated; `created_at`/`updated_at`
`timestamptz` default `now()`; money/marks as `numeric(7,2)`; JSON as `jsonb`.

| Table | Columns | Notes |
|---|---|---|
| `learner` | `uid` text PK (Campus365 uid), `username` text, `first_seen_at`, `last_seen_at` | no email/name/phone stored (Rule B2) |
| `university` | `code` text PK, `name_en`, `name_bn`, `negative_marking_default numeric(4,2)` | from catalogue `universities[]` |
| `course` | `id` text PK (`DU-A-bn`), `university_code` FK, `unit_code`, `language` (`bn`/`en`), `title_en`, `title_bn`, `is_demo` bool, `is_active` bool | one per target |
| `question_set` | `note_code` text PK, `course_id` FK, `academic_year`, `set_label` null, `twin_note_code` null, `current_release` text, `status` | one per paper |
| `question_set_release` | `id`, `note_code` FK, `release` text, `source_hash` text, `duration_min` int, `negative_marking numeric(4,2)`, `total_questions` int, `bundle` jsonb, `imported_at` | unique (`note_code`, `release`); bundles are immutable |
| `question` | `id` text, `release_id` FK, `num` int, `subject_id` text, `answer` char(1), `held` bool, `bonus` bool | PK (`release_id`, `id`); denormalised from the bundle for queries |
| `attempt` | `attempt_id` UUID PK (client-generated), `uid` FK, `note_code` FK, `release_id` FK, `mode`, `started_at`, `submitted_at`, `time_taken_seconds`, `mark numeric(7,2)`, `percent numeric(5,1)`, `scored_total`, `counts` jsonb, `by_subject` jsonb, `payload_hash` text, `client_mark` numeric null | idempotency by `attempt_id` + `payload_hash` |
| `attempt_answer` | `attempt_id` FK, `question_id`, `choice` char(1) null, `outcome` (`right`/`wrong`/`blank`/`held`/`bonus`), `flagged` bool | PK (`attempt_id`, `question_id`) |
| `import_run` | `id`, `started_at`, `finished_at`, `mode`, `sets_ok`, `sets_failed`, `report` jsonb | importer audit |

Indexes: `attempt(uid, note_code, submitted_at desc)`, `attempt_answer(question_id)`, `question(subject_id)`.

**Migrations:** Alembic, async env. Autogenerate, then read and fix the file (enums, defaults, partial indexes).
Downgrade must be real. Committed migrations are frozen (hook-enforced). Test: upgrade → downgrade → upgrade on an empty DB.

## 2. On device (drift, Flutter)
| Table | Columns | Notes |
|---|---|---|
| `bundles` | `note_code` PK, `release`, `etag`, `json` text, `downloaded_at` | public content; survives sign-out |
| `exam_sessions` | `attempt_id` PK, `note_code`, `release`, `mode`, `started_at`, `end_at`, `submitted_at` null, `status` (`running`/`submitted`/`synced`) | one running mock at a time |
| `exam_answers` | `attempt_id`, `question_id`, `choice` null, `flagged`, `updated_at` | written on every tap |
| `attempt_results` | `attempt_id` PK, `result_json`, `source` (`local`/`server`) | |
| `sync_queue` | `id`, `kind` (`attempt`), `attempt_id`, `tries`, `next_try_at`, `last_error_code` | exponential backoff; no PII in errors |
| `question_stats` | `question_id`, `note_code`, `subject_id`, `last_outcome`, `right_count`, `seen_count` | drives drills and coverage |
| `study_minutes` | `date` (local), `minutes` | counted only while an exam/practice screen is in the foreground |

Secure storage (not drift): `c365_access_token`, `c365_user_uid`. Plain preferences: language, theme, chosen target, demo flag.
Sign-out wipes secure storage and every table except `bundles` (Rule B6).
