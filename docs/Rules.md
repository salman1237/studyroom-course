# Rules

**Read when:** writing any code. Rule ids are cited by hooks, `review_diff.py` and the reviewer.

## G. General
- **G1** WIP = 1. Build only the active feature. Log anything else in PROGRESS.md "Noticed".
- **G2** Never delete, skip or weaken a test to get green. Fix the code. If a test is truly wrong, explain why in
  PROGRESS.md and leave it for the human.
- **G3** Verify before claiming done: the feature's own verification command, then `verify.sh check`.
- **G4** Leave it clean: no `print`/`debugPrint`/`console.log`, no commented-out code, no stray files, no `TODO`
  in code (log it in PROGRESS.md instead).
- **G5** Errors teach the fix. Scripts and validation errors print `ERROR / WHY / FIX`.
- **G6** Ask before adding a dependency. Check its current docs for the exact version in the lock file;
  don't rely on memory (`docs/Technical_Requirements.md`).

## A. Answer keys and content
- **A1** Imported questions, options, answers and explanations are never edited by hand, in code, fixtures or
  the DB. Corrections come from the publications site and arrive via the importer (`docs/Content_Pipeline.md`).
- **A2** A question with `held: true` is shown with an "Under review" badge and **never scored**. A question with
  `bonus_reason` gives the full mark to everyone.
- **A3** Negative marking, duration and question count come from each set's bundle. Never hard-code
  0.25 or 90 minutes.
- **A4** Never call a question an "official" paper or imply that a university made, runs or approves this app.
  Use "past admission question" and show the common note (`PracticeNote`, D-095). The bundle keeps its own source line.
- **A5** Grading changes only through the `grading-rules` skill: `content/grading/rules.json` → golden cases →
  both engines.

## B. Privacy and security
- **B1** No secrets in git: `.env` stays local, `.env.example` holds names only. No real Campus365
  credentials or tokens in code, tests, fixtures, docs or commit messages.
- **B2** Logs, analytics and crash reports never contain email, name, phone, token, password or a student's
  answers. Log event names and opaque ids (`uid` hash, `attempt_id`).
- **B3** Tokens live in `flutter_secure_storage` on the phone. Never in SharedPreferences, never in logs.
- **B4** course-service trusts identity only from Campus365 `GET /auth/me`, never from a request body or header
  field other than `Authorization: Bearer`.
- **B5** All Campus365 and course-service calls use HTTPS outside local dev.
- **B6** Signing out wipes tokens and the user's private data (attempts, progress cache) from the phone. Downloaded
  public bundles may stay.

## C. Language (EN + BN)
- **C1** No user-facing string in Dart source. Every key exists in `app_en.arb` **and** `app_bn.arb`
  (`python scripts/check_l10n.py`).
- **C2** Question content is shown exactly as imported (Bangla, English or both). Don't translate it.
- **C3** Numbers, dates and timers follow the chosen app language (০-৯ digits in Bangla).
- **C4** If you draft a Bangla string, add it to PROGRESS.md "BN to review" so a human checks it.

## D. Backend (course-service)
- **D1** Layers: `api → service → repo → models`. `api/` never imports a session or model. `domain/` is pure.
- **D2** SQLAlchemy 2.0 style only (`select()`, `Mapped[]`, `mapped_column`, async session). No legacy `Query` API.
- **D3** Pydantic v2 schemas. Inputs use `ConfigDict(extra="forbid")`.
- **D4** Errors use one envelope: `{"error": {"code": "...", "message": "...", "details": {...}}}` (`docs/API_Design.md`).
- **D5** Never edit a committed Alembic migration. Fix forward with a new revision.
- **D6** Every write that can be retried is idempotent (client-generated ids: `attempt_id`).
- **D7** Only `app/clients/campus365/` calls Campus365; only `app/importer/` fetches the publications site.
- **D8** Use `structlog`, never `print`.

## E. Mobile (Flutter)
- **E1** Feature folders: `lib/features/<feature>/{data,domain,presentation}`. Pure logic in `domain/`.
- **E2** State with Riverpod; navigation with go_router. Widgets never call HTTP or drift directly.
- **E3** Exam state is saved on every answer tap (drift). A killed app resumes the exam with the same end time.
- **E4** Tap targets ≥ 48 dp. Text must fit at text scale 1.3 on a 360 dp wide screen; key screens are tested at 2.0.
- **E5** Correct/wrong is shown by **colour, icon and words**, never colour alone.
- **E6** Respect reduced motion. Animations ≤ 300 ms. No confetti except a personal best.
- **E7** Colours and text styles come from the theme tokens only.
- **E8** Maths renders through the shared `RichQuestion` widget (HTML subset + LaTeX). Never put a web view in a list.

## I. Campus365 integration
- **I1** Use only endpoints that exist in `packages/campus365-openapi/openapi.beta.json`. Cite the path in code comments
  only where it isn't obvious.
- **I2** Where the spec types a response as `any`, parse defensively (unknown fields ignored, missing fields →
  clear error) and record the observed shape in `docs/Campus365_Integration.md` §6 once a human confirms it.
- **I3** Never write to Campus365 (no XP, no study-library writes, no CampusMate calls) in phase D. Read-only:
  login, refresh, logout, me, leaderboard.
- **I4** Handle 401 by refreshing once (`POST /auth/refresh`), then signing out with a clear message.
- **I5** Campus365 being down must not break exams: the app runs from downloaded bundles and queues attempts.
