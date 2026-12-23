# CLAUDE.md

## Goal
Reliable, verified work over speed. Students use this app to prepare for university admission
tests. A wrong answer key, a wrong mark or a lost attempt costs a real student real marks.

## Project Overview
**StudyRoom Admission Course** (working name): an admission-test course inside **Campus365 StudyRoom**
for students in Bangladesh, in Bangla and English. It is a **microservice** plus a mobile app:
- `apps/backend`: **course-service**, built with **FastAPI** (Python 3.12) and PostgreSQL 16. It owns course content
  (imported from the Campus365 question bank), attempts, grading and course progress. It does **not**
  own users: identity comes from the Campus365 API.
- `apps/mobile`: the **Flutter** app (Android first, then iOS). Students sign in with their Campus365 account, choose a target
  (e.g. DU Unit-A), take real past papers as timed mocks, review answers, drill subjects and track progress.
- **Campus365 API** (external, not in this repo): `https://betapi.campus365.app` (beta). Snapshot of its
  OpenAPI: `packages/campus365-openapi/openapi.beta.json`. See `docs/Campus365_Integration.md`.
- **Question bank** (external): `https://publications.campus365.pro`, imported by `apps/backend/app/importer`.
  See `docs/Content_Pipeline.md`.

**Build order: DEMO first.** Phase `D` builds a working demo for the client. Phase `P1` (the full app)
is **locked** until a human approves the demo gate (`python scripts/feature.py gate`). See `docs/Roadmap.md`.

## Quick Start
- One-time setup: `bash init.sh` (Flutter is optional on a machine without it; mobile checks are skipped)
- Fast check (static + unit): `bash scripts/verify.sh check`
- Full verification (3 layers): `bash scripts/verify.sh all`
- Feature state: `python scripts/feature.py status` / `next` / `start F0xx` / `verify F0xx`
- Review your diff: `python scripts/review_diff.py`
- `make` targets wrap the same scripts (make is optional on Windows).

## Start (clock in)
1. Read `PROGRESS.md`, then the latest entries of `DECISIONS.md`.
2. `python scripts/feature.py status`. Continue the **active** feature, or `next`, then `start <ID>`.
3. Run `bash scripts/verify.sh check` before touching code. If it is red, fix that first.

## End (clock out)
1. `bash scripts/verify.sh check` must be green.
   A feature that changes `apps/mobile` is also installed and checked on the connected **physical phone**
   (`docs/Testing_Standards.md` §9). No phone → block the feature, don't skip the check.
2. `python scripts/feature.py verify <ID>`. Only this command moves a feature to `passing`.
3. Update `PROGRESS.md` (done / doing / blocked / next steps) and `DECISIONS.md` if you decided anything.
4. Commit only verified work (`F0xx: <behavior>`), then `git push`. Never force-push or rewrite history.

## Working mode: autonomous inside the current phase
When the human says **"continue"**, run the `clock-in` skill and keep going feature after feature until
every feature in the open phase is `passing` or `blocked`. Don't stop to ask for routine approval.
Ask the human only for what you truly cannot do: credentials, hardware/devices, an OPEN question in
`docs/Open_Questions.md` that blocks every remaining feature, or a `manual:` verification.
**At the end of phase D, stop.** Report the demo status and follow `docs/Demo_Script.md`. Never start a P1
feature yourself; `feature.py start` refuses until the human approves the gate.

## Hard Constraints
- **WIP = 1.** One `active` feature. Do not "also fix" nearby things; log them in PROGRESS.md "Noticed".
- **Never edit `feature_list.json` state by hand.** Use `scripts/feature.py`. Never run `feature.py approve` or `feature.py gate`.
- **Answer keys are sacred.** Never change an imported question, option, answer or explanation by hand.
  Content changes come only from the importer (`docs/Content_Pipeline.md`). Questions with `held: true`
  are **never scored**.
- **Grading rules live in one place**: `content/grading/rules.json` + `content/grading/golden_cases.json`,
  implemented twice (Python `app/domain/grading.py`, Dart `lib/domain/grading.dart`), both tested against
  the same golden cases. Use the `grading-rules` skill.
- **Campus365 owns identity.** course-service never stores passwords and never issues its own user
  accounts. It validates the Campus365 bearer token (`docs/Campus365_Integration.md`).
- **Never invent Campus365 endpoints or response fields.** Use only paths in
  `packages/campus365-openapi/openapi.beta.json`. Many responses are typed `any`: treat their shape as
  unknown, write it down in `docs/Open_Questions.md`, and parse defensively.
- **No secrets in git, in logs or in the transcript.** No real Campus365 passwords or tokens in code,
  tests, fixtures or docs. Tests use mocked Campus365 responses (`respx`).
- **No personal data in logs, analytics or crash reports** (email, name, phone, token, answers).
- **EN and BN together.** No user-facing string is hardcoded in Dart; every key exists in both ARB files.
- Backend: SQLAlchemy 2.0 syntax, layers api → service → repo; `api/` never touches the DB.
- Never edit a committed Alembic migration. Create a new one.
- Backend passes `ruff check`, `ruff format --check`, `mypy --strict`, `pytest`.
  Mobile passes `flutter analyze`, `dart format`, `flutter test`.

## Topic Docs (open only what the task needs)
| File | Read when |
|---|---|
| `docs/Architecture.md` | changing structure, adding a module, crossing service boundaries |
| `docs/Rules.md` | writing **any** code |
| `docs/Technical_Requirements.md` | adding a dependency, tool, env var, port or service |
| `docs/Functional_Requirements.md` | building a feature (FR ids map to `feature_list.json`) |
| `docs/Non_Functional_Requirements.md` | performance, security, offline, accessibility, scale |
| `docs/Campus365_Integration.md` | anything that calls the Campus365 API (auth, leaderboard, sync) |
| `docs/Content_Pipeline.md` | the importer, question bundles, MathML, subjects, corrections |
| `docs/Exam_Engine_Spec.md` | timer, OMR, grading, held/bonus questions, results |
| `docs/API_Design.md` | adding or changing a course-service endpoint |
| `docs/Data_Model.md` | DB tables, migrations, on-device storage |
| `docs/Mobile_Guidelines.md` | any Flutter code |
| `docs/Testing_Standards.md` | writing tests, choosing a verification command |
| `docs/Roadmap.md` | phase scope: what is in the demo, what waits for client approval |
| `docs/Demo_Script.md` | preparing or checking the client demo |
| `docs/Open_Questions.md` | something is ambiguous. Check here before guessing |
| `docs/reference/course-app-outline.md` | background: the product outline this harness was built from |

## Tools in this repo
- Skills (`.claude/skills/`): `clock-in`, `clock-out`, `new-endpoint`, `new-migration`,
  `new-flutter-screen`, `import-question-set`, `grading-rules`, `campus365-call`.
- Sub-agents (`.claude/agents/`): `reviewer` (skeptical evaluator; run before `feature.py verify`),
  `exam-content-reviewer` (any change to importer output, grading, or exam/result screens).
- Hooks enforce: dangerous-command block, protected files, feature-state guard, stop-gate.

## When you are stuck
Ambiguous requirement → `docs/Open_Questions.md`. ASSUMED → build the default. OPEN or missing → add it
there, `python scripts/feature.py block <ID> "Q-nn"`, note it in PROGRESS.md "Blocked", and move to the next
ready feature. Never guess a Campus365 response shape or an answer key.
