# DECISIONS

Append-only. One entry per decision a future session must not re-litigate. Newest at the bottom.
Format: **D-nnn (date) Title**: decision. *Why:* … *Revisit if:* …

**D-001 (2026-12-23) Demo first, gated full app.** Phase D builds a working demo; P1 is locked in `feature_list.json`
(`gates.P1`) until a human runs `feature.py gate P1 --by <name>` after the client approves. Agents can't open it
(permission deny + hook). *Why:* the client decides on the full app after seeing the demo. *Revisit if:* the client
asks for a different milestone.

**D-002 (2026-12-23) Microservice: course-service + Flutter app; Campus365 owns identity.** course-service (FastAPI,
PostgreSQL) owns course content, attempts, grading and progress. Users are Campus365 users: the app signs in against
Campus365 and course-service validates the same bearer token via `GET /api/v1/auth/me` (cached 60 s). No passwords and
no user accounts in course-service. *Why:* one account for students; no duplicate identity system. *Revisit if:* the
Campus365 team offers service-to-service auth or token introspection.

**D-003 (2026-12-23) Read-only Campus365 integration in phase D.** Only login, refresh, me, logout, study-room
leaderboard and health. No XP sync, study-library writes or CampusMate until P1 (Q-02, Q-08, Q-09). *Why:* there is no
documented way for an external service to award XP, and writes to a real platform need agreement.

**D-004 (2026-12-23) Import, don't proxy, the question bank.** An importer CLI pulls sets from
publications.campus365.pro (catalogue JSON + the `EXAM` object in each offline exam page) into versioned, immutable
bundles. *Why:* offline use, stable releases for grading history, no runtime dependency on the publications site.

**D-005 (2026-12-23) One grading source, two engines.** `content/grading/rules.json` + `golden_cases.json` drive Python
(server, source of truth) and Dart (instant offline result). Decimal strings, half-up rounding, held before bonus.
*Why:* students see a mark immediately offline, and the server mark must agree.

**D-006 (2026-12-23) No Redis or queue in phase D.** Token validation uses an in-process TTL cache. *Revisit if:*
course-service runs more than one instance (P1).

**D-007 (2026-12-23) Demo bundles include answers.** Phase D bundles ship answers and explanations so the demo works
offline (Q-06). P1 adds ranked mocks with server-only answers.

**D-008 (2026-12-23) Ports.** course-service 8100, Postgres host port 5433, so it can run next to other local projects.

**D-009 (2026-12-23) Subject lookups are NFC-normalised.** The same Bangla word arrives in different Unicode forms
(`য়` U+09DF vs `য` + `়`). Lookup keys are normalised; question content is stored exactly as received.

**D-010 (2026-12-23) Flutter version pinned on the build VM.** This harness was written on a machine without Flutter.
F005 records the exact `flutter --version` and pins it in `pubspec.yaml` (`environment.flutter`), which CI reads. Agents
must check the installed SDK's docs instead of assuming APIs (e.g. where Material is imported from).

**D-011 (2026-12-23) Private repository.** The question bank is the client's content and demo bundles are committed, so
the repo stays private. Making it public needs the client's written OK.

**D-012 (2026-12-23) CI action versions are looked up, not remembered.** The first CI run failed because
`astral-sh/setup-uv@v8` doesn't exist. Pinned to tags confirmed with `gh api`: `actions/checkout@v7`,
`actions/setup-python@v7`, `astral-sh/setup-uv@v10.4.2` (no floating major tag), `subosito/flutter-action@v2`.
GitHub resolves every `uses:` at job start, even for steps skipped by `if:`. Check tags with
`gh api repos/<owner>/<action>/git/ref/tags/<tag>` before changing them.

**D-013 (2026-12-23) Every mobile feature is checked on the physical phone.** At the human's request, a feature that
changes `apps/mobile` is installed (debug APK) on the physical Android phone connected to the build machine, its
`integration_test` runs there, and the feature is checked by hand in EN + BN before `feature.py verify`
(`docs/Testing_Standards.md` §9). No phone → the feature is blocked, never verified without the check. *Why:* fakes and
emulators miss real-device bugs, and students use real phones. *Revisit if:* the human drops the requirement or a device
farm replaces it.

**D-014 (2026-12-23) Logs: one redacting chain, no exception messages.** course-service routes structlog and stdlib
logging (root, uvicorn, libraries) through the same processors: credential/PII keys redacted, e-mails and bearer tokens
masked in every string, exceptions rendered as type names + frames only (never `str(exc)` or locals; pydantic errors
as `loc`/`type`, input-derived keys masked). uvicorn's access log is disabled; the app logs `http_request` with the route
template. Run with `uvicorn --factory app.main:create_app`; startup re-applies logging so uvicorn's `dictConfig` can't
undo it. *Why:* the reviewer reproduced leaks of input values through exception text and uvicorn's plain traceback.
*Revisit if:* a log shipper with its own scrubbing is adopted (keep this anyway).

**D-015 (2026-12-23) DB session plumbing lives in `app/core/db.py` since F003.** `/health/ready` needed a session to
keep api → service → repo, so `create_engine`, `create_sessionmaker`, `get_session` and `SessionDep` exist already.
F004 builds on them (models, Alembic, test fixtures) and must not add a second session factory. Image tags are pinned to
exact versions (`postgres:16.16`, `python:3.12.16-slim`, `uv:0.14.0`) and the image syncs with `uv sync --locked`.

**D-016 (2026-12-23) Schema details settled in F004 (migration 0001).** Closed value sets (`course.language`,
`attempt.mode`, `attempt_answer.outcome`, answer letters) are `text` + named CHECK constraints, not PG enums: adding a
value is one plain migration, and `tests/test_migrations.py` compares CHECK names and values with the models because
Alembic's autogenerate ignores them. `attempt.mark`/`percent` are set exactly for `mock` (practice/drill are accuracy
only, Exam_Engine_Spec §1); P1's `ranked_mock` must revisit that CHECK. An attempt's (`release_id`, `note_code`) is a
composite FK so a release can't be graded against the wrong set. Test databases (`course_test`,
`course_test_migrations`) are created when missing and rebuilt/emptied with Alembic; the repo hook forbids destructive
SQL from the shell, so local resets are `docker compose -f infra/docker-compose.yml down -v` by a human.

**D-017 (2026-12-23) Flutter 3.50.3 pinned; Material comes from `package:material_ui`.** Pinned SDK: Flutter 3.50.3
(stable, framework 493b58a7f9, Dart 3.14.3), in `apps/mobile/pubspec.yaml` `environment.flutter` (CI reads it).
In this version `package:flutter/material.dart` and `cupertino.dart` are deprecated (since 3.47) in favour of the pub
packages `material_ui` / `cupertino_ui`; `flutter create` already depends on `material_ui`. All app code imports
`package:material_ui/material_ui.dart`; gen-l10n output already uses `material_ui`'s `GlobalMaterialLocalizations`, so
the app uses `AppLocalizations.localizationsDelegates` and does not depend on `flutter_localizations` (which would
bring the legacy Material delegates). Check third-party widget packages for `flutter/material.dart` use; the
`material_ui` migration bridge exists if one needs it. App id `app.campus365.studyroom.course` (Q-10: confirm before the
first store upload). Formatter width 120 (same as the backend); gen-l10n runs with `format: true`.

**D-018 (2026-12-23) Held and bonus questions may have no answer key; the exam parser checks strictly (F012).**
On the live site every held question has `answer: null` (DU_A_2025-26: 6, DU_B_2025-26: 2, DU_A_2025-26_EN: 4,
DU_A_2024-25_EN: 5) and a bonus question with no correct option also has `answer: null` (DU_A_2024-25_EN Q31). The
*mark* of a held or bonus question never depends on the answer (Exam_Engine_Spec §2), so the parser accepts null **only**
for a held or bonus question and rejects it anywhere else; the importer never invents an answer. How a null-answer bonus
is *counted* (right/wrong/blank) and whether it enters practice pools and coverage is undecided: **Q-14 (OPEN)**. No demo
set has such a question. The source page calls a non-held question bonus when its answer is null; our spec uses
`bonus_reason`. So the parser also rejects a `bonus_reason` on a non-held question that has an answer, and question-level
keys it doesn't know (a new field could change marking). A non-held question with `answer: null` and no `bonus_reason`
is bonus on the source page but rejected here, on purpose (fails closed; don't "fix" it in F014). The bonus count compared
with the catalogue leaves out held questions (held wins over bonus). Follow-ups (each in its own
feature): F014 lets `answer` be null in `bundle.schema.json` for held/bonus questions; F015 adds migration 0002 making
`question.answer` nullable with a CHECK (`answer IN (A-D) OR held OR bonus`); F019/F034 add a golden case with a null
answer on a held question; the null-answer bonus case waits for Q-14 (grading-rules skill). Other strict checks, all fatal for the set and reported
together: `len(questions) == total_questions` (verified equal on 4 live sets, held and bonus included), bonus count ==
catalogue `bonus_questions`, `num` = 1..n in order, unique ids, option keys exactly A, B, C, D in that order. The EXAM
object is read with `json.JSONDecoder.raw_decode`, so F012 needs no HTML parser; that library choice moves to F014,
which cleans the HTML.

**D-019 (2026-12-23) MathML → LaTeX: our own small, strict converter (`app/importer/mathml.py`), no new dependency.**
Spike (F013): the two listed options didn't fit. mmltex (Yaroshevich's XSLT 1.0 MathML Library) dates from 2001-03, its
author no longer supports it, it targets MathML 2.0, and its MIT-style licence adds a renaming clause. `mml2tex` on PyPI
wraps the transpect XSLT 2.0 stylesheets (lxml runs only XSLT 1.0, so it needs Saxon/Java), has one release (0.1.0) and
no licence on PyPI. Neither keeps its output inside what the app's renderer (`flutter_math_fork`) supports. The question
bank uses ~23 presentation-MathML elements, so the converter covers exactly those and emits only allow-listed commands;
an unknown element, attribute (per-element allow-list), mathvariant or symbol, a token element with child elements, text
the renderer can't draw faithfully, or output failing the sanity check (`latex_problems`: balance, allow-list, a lone
trailing `\`, double super/subscripts) keeps the original as `<mathml>…</mathml>` with `latex_ok: false` (never a
guess); so does any MathML that isn't a complete `<math>…</math>` (unclosed, prefixed). **Bangla words inside a formula
fail** (a single Bangla letter such as `ও` is fine): flutter_math_fork lays out text one code point at a time, so vowel
signs, nukta and conjuncts can't be shaped (F013 content review, widget test). In the demo set DU_A_2025-26 this hits
two explanations (611208, 611222), which show the app's fallback. Evidence: 804 of 806 formulas in three Unit-A sets
(fixture DU_A_2025-26_EN: 295/295; live DU_A_2025-26 and DU_A_2024-25_EN) convert, the 2 others being those Bangla
words; all 804, the golden `.tex` and a probe per allow-listed command parse and render with flutter_math_fork 0.7.4 on
Flutter 3.50.3, and what `latex_problems` rejects the renderer rejects too. That check ran in a **scratch** Flutter
project (not committed: the app gets flutter_math_fork in F033, which must add a Dart test rendering
`content/fixtures/mathml/*.tex`). Source quirks kept as published (Rule A1): `sin` typed as three italic letters,
`<mrow/>` bases, "KCIO". Judgement calls: a bare `<` in `<mo>` (invalid XML in the source) is escaped before parsing;
ε/φ map to `\varepsilon`/`\varphi` (the published glyphs). Licence: our code; no third-party code vendored.

**D-020 (2026-12-23) Bundle builder: HTML cleaned by our own allow-list re-serializer on the stdlib `html.parser`;
bundles carry inline SVG, null answers and null explanations.** (F014)
- *Cleaner* (`app/importer/html_clean.py`): the output is rebuilt from an allow-list (tags, per-tag attributes, checked
  values) with all text and attribute values re-escaped, so whatever the source sends, only listed markup reaches the
  app. **Fail-safe like the maths converter:** every removal is recorded, and a *lossy* one (text dropped or made
  invisible, formatting such as `<u>`/colour/`style` lost, an unknown element, an unclosed or mis-nested formatting
  tag, CDATA) **refuses the whole set** with ERROR/WHY/FIX. Harmless removals are only reported (BundleReport
  .html_removed): layout-only `style` (margin/padding/display/vertical-align) on wrappers, `class`/`id`/`lang`/`title`,
  event handlers, `div`/`figure` becoming `<p>`, comments, `script`/`style`/`template`. A `<` that starts no
  well-formed tag (`0<x<1`) is the source's less-than sign and is kept as text (html.parser would swallow the rest of
  the field). `<u>` is in the subset ("underlined word" questions). Raw `<tex>`/`<mathml>` in a source field refuses
  the set (only the converter writes them). The F014 code review's first round found the original cleaner dropping
  text after a stray `<` or `<embed>`, unseen by a test oracle built on the same parser; fidelity is now tested with
  an independent oracle (regex tag strip). The second round found malformed or prefixed tags (`<o:p>`,
  `<img …"alt=…>`, `<m:math>`, `<br / >`) passing as harmless: they would show as literal markup. Now a `<` with a
  `>` after it that is no well-formed tag, and any unfinished `<!`/`<?` (a browser hides text up to the next `>`), is
  lossy; implied ends of `li`/`td`/`th`/`tr`/`p` close as HTML does; `<input value>` is lossy. **Backstop:** the
  builder compares each field's visible text before and after (that independent regex oracle, maths elements set
  aside) and refuses the set on any difference, so a cleaner bug can't silently change what a student reads.
  The oracle strips only what HTML reads as a tag (`<` + ASCII letter, `/`, `!`, `?`; quoted values may hold `<`/`>`),
  so a correct `a < b and c > d`, `alt="a<b"` or a Bangla inequality builds (round-3 review, PASS). The `svg` field
  gets the same forged-markup check and backstop.
  Chosen over the two options in
  Technical_Requirements: BeautifulSoup+lxml would add two dependencies and lxml's HTML parser mishandles inline SVG;
  selectolax would add one and still needs the same allow-list walk. We need custom vocabularies (`<tex>`, `<mathml>`
  with presentation MathML inside, inline SVG with case-sensitive attribute names restored: `viewBox`, `refX`, …), so
  the walk is ours either way. On all 1961 fields of four real sets: text identical before/after (independent oracle),
  output idempotent, no lossy removal. Edge behaviour of html.parser has changed in CPython security releases; the
  lossy rule makes any such difference fail an import rather than change content, and the edge cases are tested.
- *Inline SVG stays* (14 diagrams in the Unit-A sets: circuit questions, graph options; the source's `svg` field is
  always empty): shapes, text and local `marker` links only; no scripts, links, `style`, `foreignObject` or external
  `url()`. The app must render `<svg>` inside rich HTML (F033).
- *Schema* (`studyroom.bundle/1`, no bundle published yet): `answer` may be null, but only on a held or bonus question
  (D-018; schema `if/then`, the model and `scripts/check_bundles.py` all enforce it); `explanation` may be null (the
  source has none) rather than an empty rich object; `latex_ok` is required on every rich field; `bonus_reason` is
  plain text, never HTML; codes and releases use ASCII digits only; label objects allow no extra keys.
- *Identity*: `release` = slug of `release_version` ("v2 (13 Dec 2026)" → `v2-2026-12-13`; any other form or an
  impossible date fails); `source_hash` = sha256 of the EXAM object as canonical JSON (sorted keys, no spaces), so a
  page re-formatted without a content change re-imports as a no-op; the builder re-parses the raw JSON and refuses it
  unless it equals the checked set (a stale raw would give a stale hash); `unit.code` = the catalogue's `Unit_A` without the prefix, and it must equal
  the unit part of the note code (else the build fails). The twin is passed in by the caller, which reads
  `content/catalog/demo_sets.json` (F015).
- *Validation*: a Pydantic `Bundle` mirrors the schema; tests validate every built bundle against
  `content/catalog/bundle.schema.json` with `jsonschema` (new **dev** dependency, + `types-jsonschema`) and against
  `scripts/check_bundles.py`. The live demo set DU_A_2025-26 builds and validates (89 questions, 6 held with null
  answers, 2 maths fallbacks).

**D-021 (2026-12-23) Import CLI: per-set transactions, immutable releases, bundles written after the DB (F015).**
- *One transaction per set*, under a per-set advisory lock. A failing set (fetch, page checks, bundle, any DB error)
  is rolled back and reported with its own ERROR/WHY/FIX; the other sets still import (exit code 1). "Cannot reach the
  database" (exit 2) is decided by one probe before the run, never guessed from a later error. An unexpected error (a
  bug) stops the run with a traceback, and the `import_run` row is still completed (`report.aborted` = the error
  type). Every real run writes that row (created at the start, completed at the end) whose `report` holds each set's
  outcome, maths fallbacks and HTML removals. A dry run touches neither the DB nor any file.
- *A release is immutable*: the same release with the same `source_hash` is a no-op (rows are compared before they
  are written, text in NFC because sets spell the same Bangla university name with different code points, so nothing
  is rewritten: the test counts written rows); a new release adds a row and becomes current, earlier releases stay for
  attempt history; the same release with a different hash is **refused** (the source changed questions or answers
  without a new `release_version`), and so is an *importer* change that would build a stored release differently
  (the app's file must equal the server's copy; rolling such a change out needs its own decision). Chosen over
  overwriting, which would silently change what stored attempts were marked against.
- *Null answers in the DB*: migration `0002` makes `question.answer` nullable with two CHECKs (A–D or null; null only
  when held or bonus), the DB-side copy of D-018. Its downgrade refuses (ERROR/WHY/FIX) while any question has no
  answer: imported content is never deleted or given an invented answer. `question.bonus` stores "the source has a `bonus_reason`" as given;
  held-wins-over-bonus stays a grading rule (Exam_Engine_Spec), not an import-time rewrite.
- *Phase D imports demo sets only*: a set's course and twin come from `demo_sets.json`, checked against the set
  (university, unit, language; the twin must be a published catalogue set, not necessarily a demo set: the app
  handles a twin it doesn't have, F033). `import CODE` accepts only demo sets. University and course rows are
  insert-or-ignore, then compared, so two importers can't collide on a new row.
- *Bundle files* are written after the set's transaction commits, atomically (temp file + rename); a file that
  can't be written fails the set (DB kept, re-run is idempotent). That set's older release file is removed, so
  `content/bundles/` (and the app's copy, `verify.sh sync`) holds exactly the current release of each demo set.
- First real run (2026-12-23): 4 of 4 demo sets, 329 questions, 12 held (all with null answers), 0 bonus; a second
  run reported every set `unchanged` and wrote byte-identical bundles. DU_A_2024-25 has 5 formulas in
  `<math class="wrs_chemistry">` (the formula editor's chemistry marker) that fall back only because the converter
  allows no `class` on `<math>`; the content review found every single-letter symbol in them already marked
  `mathvariant="normal"`, so converting them with the class ignored would not change how they look (F013 follow-up in
  PROGRESS). Plus 3 Bangla-word fallbacks. Content review PASSED all 329 questions against the sources and the DB.

**D-022 (2026-12-23) Campus365 backend client: async httpx, typed errors, no server-side refresh (F016).**
- `app/clients/campus365/` is the only place course-service calls Campus365 (Rule I1). Every path it uses is checked
  against the spec snapshot by a test. Phase D calls are read-only (login, refresh, me, logout, study-room leaderboard,
  health; Rule I3).
- *No refresh in course-service.* The skill's "401 → refresh once → retry once" is the app's flow (it owns the
  session). course-service only receives a token per request; a server-side refresh would mint a token the app never
  gets, and with a "sliding session" might end the app's own. So the backend maps 401/403 to `Campus365Unauthorized`
  and never retries; `refresh()` exists for the app-side flow's contract and tests.
- *Defensive parsing* of the `any` responses: the Q-01a token lookup (its documented default), and for the
  leaderboard only the names of the documented global `LeaderboardResponse`/`LeaderboardEntry` (`entries`, `rank`,
  `display_name`/`username`, `total_points`). The first draft also accepted `xp`/`points` and list/`data` layouts and
  edited Q-04 to match; the review rejected that as inventing fields (a lifetime `xp` would show as a weekly score),
  so they were removed and asked as a question in Q-04. Anything else raises `Campus365ShapeError` without the
  payload. Fixtures marked `*.assumed.json` are not confirmed shapes.
- Login input outside `UserLoginModel`'s limits is refused before sending; only 400/401/403/422 mean
  `Campus365InvalidCredentials` (never retried); 408/429/5xx are unavailable and other 4xx are request errors, so an
  outage or a wrong base URL never says "wrong password". Errors are raised outside `except` blocks, so none chains to
  the httpx error that holds the bearer header; a non-ASCII token is refused as unauthorized before sending. Redirects are not followed, so the
  bearer token never goes to another host. Exception names follow the skill (`Campus365Unavailable`, …), with a
  ruff N818 exception.

**D-023 (2026-12-23) `current_learner`: Campus365 `/auth/me` behind an in-process cache; fail closed (F017).**
- Anything that keeps Campus365 from confirming a token (timeout, network, 408/429/5xx, any other status, an unknown
  `/auth/me` shape) is 503 `identity_unavailable` with `Retry-After`. Only 401/403 mean `token_invalid`. A shape
  error is not treated as a bad token: it is our parser or their change, and telling the student to sign in again
  would not help.
- The learner row is upserted on each cache miss (at most once per token per TTL), before the identity is cached,
  so a failed upsert (503 `db_unavailable`, including asyncpg's bare `OSError`s for a refused connection or DNS) is
  retried on the next request. The upsert commits the request session, so `current_learner` refuses a session with
  pending changes (it must resolve before any write). `AppError` gained read-only class-level `headers` for
  `WWW-Authenticate` and `Retry-After`; `DatabaseUnavailableError` moved to `core/errors.py` (health and auth use it).
- The cache is per process (one uvicorn worker in phase D); a shared cache is not needed until course-service scales
  out (P1).
- Test settings point Campus365 at `https://c365.invalid`, so a test that forgets to mock it fails instead of calling
  the real API.

**D-024 (2026-12-23) Catalogue reads: what is visible, the year label, and the bundle ETag (F018).**
- Visible: active courses and their `PUBLISHED` sets with a current release. The importer only imports `PUBLISHED`
  notes, so the status filter changes nothing today; it keeps a set hidden if a stored status ever changes. A hidden
  course or set answers 404 like an unknown one (no "exists but hidden" leak).
- A set summary carries `academic_year` (the DB sort key, `2025-26`) and `year_label` (`{en, bn}` from the release's
  bundle, e.g. Bangla digits), because the past-papers list (F036) shows the year before any download. Only that key
  of the JSONB bundle is selected, not the whole bundle.
- The bundle is served as stored (JSONB). Its key order is Postgres's, not the file's; the content is equal to the
  committed bundle file (tested). Releases are immutable (D-021), so `release` + source-hash prefix name the content
  and a strong ETag is safe; `If-None-Match` uses weak comparison as RFC 9110 requires for that header.
- Counts (`question_count`, `held_count`, `bonus_count`) come from the release's stored question rows, scoped to the
  course's current releases (not the whole table).
- One visibility query serves all three routes: a `current_release` with no stored release row (there is no FK)
  hides the set everywhere instead of being counted in the list and missing from the detail (review).
- The course detail's `twin_note_code` is `null` unless the twin is served: DU_A_2024-25 names DU_A_2024-25_EN, which
  is not imported, and a "switch language" button must not lead to a 404 (content review). The bundle keeps the
  source's value unchanged.
- **The ETag depends on D-021.** It names the release and the *source* hash, not the stored bytes. Any future way to
  change a stored bundle (D-021 says such a rollout needs its own decision) must give it a new release name or change
  the ETag, or a phone holding the old tag gets 304 and keeps the old answer key.

**D-025 (2026-12-23) Python grading engine: exact arithmetic, strict rules, per-question outcomes (F019).**
- `app/domain/grading.py` and `app/domain/readiness.py` are pure. They take parsed rules (`GradingRules`,
  `ReadinessRules`), never a path, except `load_rules(path)`.
- Marks are `Decimal` sums. Percent and readiness are `Fraction`s rounded half-up with exact integer arithmetic. The
  golden cases pass under float-free Decimal too, but a long division could in principle shift a half; exact fractions
  cannot. Dart (F034) must do the same (e.g. integer/rational arithmetic), not `double`.
- The rules parser refuses anything it does not implement: unknown keys (at the top level and in `readiness`; `$note` is
  allowed), other precedence, rounding or schema, float values, rule marks with more places than `mark_decimals`,
  readiness weights that do not sum to 1. So editing `rules.json` alone can never silently change marks (Rule A5).
  Tests build rules with every value changed, so a hard-coded constant fails (code review: 10 such mutations had
  survived the golden cases alone).
- `negative_marking` must be a `Decimal` with at most `mark_decimals` (2) places, the DB column's precision. Bundles
  store it as a JSON float, and `Decimal(0.2)` is `0.2000000000000000111…`: it turned the G10 percent 12.3 into 12.2
  without an error (content review). The engine refuses it; F020 must read the release's `numeric(4,2)` column (or
  `Decimal(str(x))`). With every input at 2 places, a mark is exact and never rounded; only the percent is.
- The result keeps the exact mark next to the reported string, and a per-question outcome (`held`/`right`/`wrong`/
  `blank`, by the student's choice, also for a bonus question) for F020's stored attempt and the review screen.
  `attempt_answer.outcome` also allows `bonus`: F020 decides whether to store a bonus question as `bonus` (the choice
  is stored too, so nothing is lost) and how §6 coverage treats it; until Q-14 is answered no demo set has one.
- `load_rules(path)` is the one file read in `domain/` (a convenience for tests and start-up); the engines themselves
  take parsed rules.
- Bonus questions with no answer key (Q-14, OPEN) get the bonus mark; their right/wrong count follows §2 as written
  (a picked option is "wrong", since nothing equals a null key) until Q-14 is answered. No demo set has one.
- **For F020:** the course-service image ships only `app/` (Dockerfile), so `content/grading/rules.json` is not in it.
  F020 must get the rules into the image (e.g. a synced, checked copy, or a repo-root build context) and fail at
  start-up if they are missing or refused.

**D-026 (2026-12-23) Attempts: server grading, idempotency and what is stored (F020).**
- Grading reads the release's stored `question` rows and its `numeric(4,2)` negative marking, never the bundle's JSON
  float (D-025). A test on a 0.2 paper fails if the float is used.
- **Rules in the image:** `scripts/sync_assets.py` also copies `content/grading/rules.json` to
  `apps/backend/app/domain/rules.json` (`verify.sh check` fails if they differ), and `create_app` loads it: missing
  or refused rules stop start-up instead of grading with wrong numbers. Chosen over a repo-root Docker build context,
  which would send the whole repo to every build; the mobile assets already work this way (F007).
- Idempotency (Rule D6): insert-or-ignore on `attempt_id`. A lost race is answered as a replay of the stored row, so
  two identical concurrent submits give one attempt. Another learner's `attempt_id` is a plain 409 (no hint that it
  exists); someone else's attempt reads as 404.
- Practice/drill are graded over the questions shown and store no mark (the DB CHECK allows a mark only for mocks).
  A multi-set drill is one attempt per set.
- Every graded question gets an `attempt_answer` row (mock: all of the paper, blanks too), with the choice as sent,
  so review, coverage and a future re-grade (P1 corrections) need nothing else. Outcomes are by choice (D-025).
- The submit upserts the learner row (insert-or-ignore): a cached identity whose row is gone must not turn a submit
  into a 500. Only connection-level DB errors are 503 (retry); constraint errors stay 500 so a bug is not retried
  forever.
- An attempt on a set that is hidden from the catalogue (inactive course, not published) is still accepted while its
  release exists: the student took it offline, and a lost attempt costs real marks.
- Reviews (code + content, both PASS) led to: `by_subject` returned in paper order (JSONB reorders keys);
  `client_percent` stored (migration 0003) so a percent-only app bug is a mismatch; the hash ignores a mock's null
  answers and decimal spelling; absolute time bounds (2020-2100, ≤ 7 days) so huge dates are 422, not an overflow
  500 (not "now"-relative: a phone with a wrong clock must not lose an attempt); a grading failure on valid input is
  500 (server data or rules; the app keeps it queued), never 422; 503 on the read routes; the POST response is built
  from what was committed (no read-back that could fail after the commit); start-up refuses rules whose decimal places
  differ from the `attempt` columns.

**D-027 (2026-12-23) Progress: what each number counts (F021).**
- Everything comes from this learner's stored attempts in the course's sets (hidden sets too: an attempt taken
  offline counts, D-026). Readiness uses the shared engine and rules.json; the server returns A, C and minutes so the
  app shows the same inputs it would compute.
- Coverage (C) is over the course's *current* releases' scorable questions and counts a question answered right in
  any mode on any release of that set (source question ids stay the same across releases). P1 corrections may need to
  revisit an answer that was right under an old key.
- Accuracy by subject counts right/wrong in every mode; blank and held are not answers. Subjects are sorted by id; the
  app orders and names them from the bundle.
- Minutes studied: Q-15 ASSUMED, at most 180 minutes per practice/drill attempt, per course, last 7 days. A mock's time
  is already capped at its duration (D-026).
- Best mark per set = highest mark (latest on a tie) across releases; percents are exact fractions rounded half-up to
  1 decimal, like the grading engine.
- Readiness takes C as shown (half-up to 1 decimal) and A exact (Exam_Engine_Spec §6), so the app computes the same
  number from the same inputs. A readiness golden case with a non-whole C (e.g. 100·k/173) is due with the Dart engine.
- Coverage counts each (set, question) once. Bonus questions without a key (Q-14) are in the denominator for now.
- Minutes count attempts submitted in [now − 7 days, now]: a phone clock set ahead adds nothing. "Last" mock still
  follows the stored `submitted_at`.

**D-028 (2026-12-23) App session: sign-in, launch check, demo and sign out (F030).**
- One `SessionController` (`lib/core/auth/session.dart`) holds the session: signed out (optionally "expired"), demo
  guest, or signed in. go_router redirects on it: a launch screen while the stored token is checked, `/signin` when
  signed out, Course home otherwise. The state is never an error.
- The app's Campus365 client (`lib/core/api/campus365_api.dart`, dio) mirrors the backend client (§2a): the same
  typed errors and limits, token from `access_token` → `token` → `data.access_token` (Q-01a), `uid` must be a UUID
  (lower-cased) and `username` non-empty, no redirects, 15 s timeouts, errors carry endpoint + status only.
- Launch (FR-1.3): `/auth/me` → signed in. 401/403 → one `/auth/refresh` → `/auth/me` with the new token; any refusal
  → back to sign-in with "Please sign in again." Campus365 unreachable (or an unknown `/auth/me` shape) → stay signed
  in offline with the stored token (Rule I5); course-service checks the token on every call anyway.
- An expired token clears **only the token**: the student's unsent attempts stay for when they sign in again (a lost
  attempt costs real marks). Only an explicit sign out wipes private data (Rule B6, `PrivateData.wipe()`, which later
  features extend). Sign out asks first, calls `/auth/logout` best effort (5 s), then wipes.
- Demo (FR-1.2): only with `DEMO_MODE`; not remembered across restarts; the Demo badge sits in `AppTopBar`, the app
  bar every signed-in/demo screen uses. Sign out lives on Course home until Settings (F044).
- Android: `allowBackup="false"` (the token and private attempts never go to a cloud backup; a restored key can't be
  unwrapped) and the INTERNET permission in the main manifest (release builds).
- Autofill: the sign-in form commits the autofill context only after a successful sign-in (found on the phone:
  leaving the form for the demo offered to save a refused password to the password manager).
- After review: every launch check, sign-in and sign-out takes a generation; a stale one writes, clears and sets
  nothing (a slow launch check can't undo a sign-in; a sign-in in flight can't undo a sign-out). Storage failures
  map to a session (clear/write failing → signed out "expired"), and the provider never retries (a retry would
  refresh again). A 2xx `/auth/me` with an unknown body keeps the student signed in on both the first check and
  after the refresh (the token was accepted; course-service checks it anyway); `user` may then be null for the
  whole run, so nothing may key on `user.uid` without handling null. The `c365_shape_error` event waits for the
  analytics feature.
- Private data kept after an expiry must belong to the student who signs in next: the attempts queue (F032/F037)
  stores the `/auth/me` uid with each attempt, and a sign-in as another uid wipes the previous student's private
  data first. To be built with the queue.
- 408/429/5xx at sign-in say "Campus365 isn't responding right now" (not the no-internet message). Sign out is disabled
  while it runs; a failing wipe still ends the session and says so. Android 12+: `dataExtractionRules` exclude
  everything from cloud backup and device-to-device transfer.

**D-029 (2026-12-23) Dart grading and readiness engines (F034).**
- `lib/domain/grading.dart` and `readiness.dart` mirror `app/domain/grading.py` and `readiness.py` line for line: the
  same precedence, counts, refusals (unknown rule keys, schema, precedence, rounding, non-string decimals, places
  0–6, values more precise than `mark_decimals`, negative marking < 0 or too precise, duplicate ids, missing keys on a
  scorable question, unknown answers, choices outside A–D) and outputs (`toJson()` = the golden `expected` shape).
- Exact arithmetic with our own `Exact` (BigInt fraction, `lib/domain/exact.dart`), no dependency and no double: a
  value comes only from a plain decimal **string** (`Exact.tryParse`); a JSON number from a bundle is passed as its
  text (`'${bundle['negative_marking']}'`), never its binary value. Half-up is floor(x·10^p + ½), as in Python.
- Evidence beyond the 12 + 4 golden cases: a one-off cross-check of 5,000 random papers and 5,000 random readiness
  inputs, Python vs Dart, gave 0 differences (marks, percents, counts, subjects, outcomes, readiness).
- The engines are pure Dart (no Flutter import) and take their rules from the synced `assets/grading/rules.json`;
  today only the tests read that file, and the app's loader comes with the first feature that grades (F037).
- Accepted decimal strings are not quite the same set: Dart accepts only plain ASCII decimals (`-?\d+(\.\d+)?`, a
  leading `+` allowed). Strings only Python's `Decimal` accepts (`.5`, `5.`, `1E-1`, `1_0`, ` 1`, Bangla digits) are
  refused in Dart, never mis-read. rules.json and the bundles hold plain decimals only. Code review added a
  32,000-case parity run with random rule values: 0 differences outside that class.
- Carry-over to the feature that first grades a bundle on the phone (F037): `bonus = bonus_reason != null` and the
  negative marking from the JSON value's text, as in the test; answers from JSON must reach `grade` as `String?` with
  a `GradingError` (not a `TypeError`) for anything else.

**D-030 (2026-12-23) Course-service client and on-device store (F032).**
- `lib/core/api/course_api.dart` calls only the three F018 routes (courses, course detail, set bundle) with the stored
  Campus365 token; the same error mapping as the Campus365 client: 401 → `CourseApiUnauthorized`, 404 → `NotFound`,
  408/429/5xx/timeout/offline → `Unavailable`, anything else (or a 2xx without the needed fields) → `RequestError`.
  Errors carry the endpoint and status only; no redirects, no logging interceptor. Ids that aren't plain codes are
  never put in a path. The course list follows pages of 100 to `total` and refuses (never truncates) past 20 pages.
- Bundles are fetched as text and stored exactly as served, after checking `schema`, `note_code`, `release` and a
  `questions` list (the question model is F033's). One row per set in drift `bundles`: a new release replaces the old
  one, so old answer keys are never kept on the phone. A stored copy is revalidated with `If-None-Match`; 304 serves it.
  A damaged stored copy is never served and never sent as a tag.
- Offline fallback on `Unavailable` and on `RequestError` (something else answered for course-service: a captive
  portal's redirect or HTML page): the stored bundle, or the last course list/detail from `catalog_cache` (marked
  `offline`, with `fetched_at`). 401 and 404 never fall back; a 404 course is also dropped from the cache.
- Demo session → `DemoPapersRepository`: the shipped `assets/catalog/demo_sets.json` (newly synced from
  `content/catalog/` by `scripts/sync_assets.py`) and `assets/demo/` bundles, built the way course-service builds its
  answers (D-024): counts from the bundle's questions (bonus = `bonus_reason != null`), twin only when shipped, negative
  marking as a two-place decimal string read from the JSON number's text. The demo has no catalogue year: sets sort by
  the printed English year label, newest first. A set shipped twice, or a file name that isn't its release, fails
  closed.
- `catalog_cache` is a new drift table (Data_Model §2): public content, kept at sign-out like `bundles`.
- On the phone through the tunnel, `flutter test integration_test -d` can't reach the VM service; the integration test
  runs as the app entry point and reports to logcat instead (Testing_Standards §9 step 4).
- Carry-overs (code review): **F037** — one row per set means a new release can replace the bundle an unsynced or
  running attempt was taken on, and course-service serves only the current release. The exam must keep the questions
  of its own release (copy the attempt's bundle with the session, or keep the pinned release until the attempt is
  synced) and check `bundle.release == session.release` on resume, grading (F039) and review (F040). **F036** —
  `papersRepositoryProvider` is the remote one while the session loads: screens `watch` it. The demo's
  `academicYear` is the printed label (`2025–26`); never show or match on it.

**D-031 (2026-12-23) Choosing a target (F031).**
- The target is a course id (`DU-A-bn`) in a drift `preferences` table (schema v2; v1 databases are migrated in place,
  tested). No new package: Data_Model's "plain preferences" are drift rows. It is cleared at sign-out with the other
  private data (Rule B6); leaving the demo clears it too. A sign-in from the form also forgets it first
  (`PrivateData.forgetTarget`, best effort): a demo choice survives killing the app, and a token refused at launch keeps
  the target (D-028), so either could otherwise carry into the next sign-in. The cost: a student whose token expired
  chooses again. Relaunching keeps the target.
- `TargetController` re-reads the store whenever the session changes and is null while signed out (it never reads
  then). An unreadable store reads as "not chosen". `choose` saves first and shows the choice only after the save.
- Redirect order: session first (launch check → sign-in), then the target: still reading → wait; none → `/target`;
  chosen → sign-in/launch go home and `/target` stays open (changing it from Settings, F044).
- The picker groups `courses()` (course-service, its stored copy offline, or the demo assets) by university and unit,
  drops courses without sets, puts Bangla before English, and shows the version step only when both exist. Labels:
  the university code (as the catalogue has no university name; Q-16), "Unit {code}", the version, then the course
  title and paper count (`targetChoiceSubtitle`, so word order is in the ARB). Bangla digits come from the plural's
  `decimalPattern` format. From step 2 the app bar's back steps up a step (as system back does), so there is one back
  button; a change returns to the page the picker was opened from (Settings, F044), else Course home.
- `PrivateData.wipe` clears every part even if one fails, then throws the first failure (the sign-out message D-028).


**D-032 (2026-12-23) Question content renderer (F033).**
- Our own small renderer (`core/widgets/rich_question.dart`) on dart-lang's `html` parser, not
  `flutter_widget_from_html_core`: the subset is ours (`<tex>`, `<mathml>`, inline `<svg>`), every element needs our own
  handling anyway, and the parser keeps SVG's case-sensitive attribute names (`viewBox`, `refX`). New packages:
  `flutter_math_fork` 0.7.4, `flutter_svg` 2.6.0, `html` 0.15.8 (all listed in Technical_Requirements §3).
- Inline maths: `Math.texBreak` parts as baseline-aligned WidgetSpans. A part wider than the line (64 parts of the demo
  sets at Bangla 2.0 on a 360 dp phone, 3 at English 1.0; code review) is shrunk to fit, but never below its size at
  text scale 1.0, then scrolls sideways with the hidden side faded under a chevron (`RenderFitOrScroll`: keeps the
  baseline, which SingleChildScrollView doesn't report). In 534432 the options differ only at the end of the root, so
  a scroll nobody can see would not do. Tables use fixed column widths
  (≥ 120 dp, shared across the line, scrolling when wider): intrinsic widths would measure inline formulas, which
  flutter_math_fork can't do ahead of layout (RenderLine has no dry baseline). A table with spans goes row by row.
- `<mathml>` (latex_ok false) is linearised to readable text, never removed (the F015 content review: 534404's stem *is*
  the formula). Every MathML token of the 6 demo fields is checked on screen.
- **Markers**: the phone check showed Q534399 (pendulum acceleration) with its arrowheads missing, which is the answer.
  flutter_svg ignores `<marker>`, so `expandSvgMarkers` places each one following SVG 1.1 §11.6 for what the demo needs
  and a little more: orient auto/auto-start-reverse/angle, refX/refY, markerUnits with the line's inherited
  stroke-width, a marker viewBox; line, polyline, polygon, path without arcs. A head takes its paint from the marker
  and its ancestors (written on the group), not from around the shape. Not done: clipping to the marker viewport (no
  demo marker reaches past it). What it can't place is said under the diagram. All 20 marker references in the demo
  sets are placed; the content review matched them to a browser's pixels.
- Text scale: Flutter scales a WidgetSpan's child by the text scale itself; maths and sub/superscripts inside text are
  drawn at scale 1 (the phone check at 2.0 showed them 4× too big; a test now measures the on-screen ratio).
- The question model (answer, held, bonus) is not F033's: F037 reads it with the grading mapping (D-029). F033 adds only
  `RichField` (html + latex_ok).

**D-033 (2026-12-23) Course home (F035).**
- Course home reads the chosen course from the papers repository (stored copy offline, demo assets in demo mode) and
  what the student has done from a `CourseActivitySource`. Nothing can be started or submitted yet, so the source is
  `NothingStoredYet` (every student is new, which is exactly what the phone holds); F037 (exam controller) and F039
  (results) replace it with drift's `exam_sessions`/`attempt_results`. Readiness is computed on the phone with the
  Dart engine (D-029) and the shipped `assets/grading/rules.json`: no server call, so it also works offline and in
  demo mode. Signed-in mocks from other phones are not merged (P1 sync).
- "Continue" (Open_Questions Q-17, ASSUMED): the running exam first, even from another course (a target changed
  mid-exam; never lose an exam from view); else the newest paper with no mock; else the paper whose latest mock is
  the oldest. A new student sees the first step "Take your first mock" (FR-7.4) on the same card.
- Until F038 adds the start sheet, the paper card's button opens Past papers; a running exam opens `/exam/:attemptId`,
  which F038 registers (no running exam can exist before F037).
- A course that is no longer served (`CourseApiNotFound`) asks the student to choose another target and opens the
  picker (the stale-target note from F031).
- The rules asset is read with `cache: false`: `rootBundle`'s cache kept a future from an earlier widget test and hung
  the next one; it is read once per launch anyway.

**D-034 (2026-12-23) Past papers list (F036).**
- Rows come from the papers repository's course (newest first, as course-service lists them), its `downloaded()`
  releases and the same `CourseActivitySource` as Course home (best percent per paper from the stored mocks).
- **Updated** (FR-3.1): the release saved on this phone is not the one listed. A newer version downloads when the
  paper is opened (F032); the badge is said in words under the facts too. A set never downloaded has no badge (the
  student has nothing older to compare with).
- **Source line** (FR-3.4, Rule A4; Open_Questions Q-18, ASSUMED): "Past admission test, {course title}, {year}" from
  the listing, so every row has one, downloaded or not; never "official". The bundle's fuller `source` line is the
  exam and review screens'.
- No Updated badge on a stored list shown offline (code review): that list may be older than a paper downloaded
  since, and would claim a newer version the phone already has.
- Negative marking is read exactly from its decimal text and shown as short as it is exact (0.20 → "0.2"); numbers
  already as decimal text (percent, negative mark) get Bangla digits through `core/l10n/digits.dart`, never a double.
- `SetSummary` refuses a negative mark that is not a decimal ≥ 0 with at most 2 places (as the demo repository and
  `numeric(4,2)` already do), so no screen shows a raw or rounded mark (content review).
- On a stored list offline, a paper not on the phone says it needs internet, not "Downloads when you open it".
- Rows are not tappable yet: opening a paper is F038's start sheet.

**D-035 (2026-12-23) Exam controller and timer (F037).**
- Timer (`lib/domain/timer.dart`, pure Dart): elapsed never goes down and is saved with the exam (`seen_ms`) on every
  tick (1 s) and tap, with Android's boot clock read at that moment (`boot_count`, `boot_ms`: `SystemClock.
  elapsedRealtime()` and `Settings.Global.BOOT_COUNT` over the `studyroom/boot_clock` channel in `MainActivity.kt`; no
  dependency). With a boot reading from the same boot, elapsed = the saved value + the boot clock since, and the wall
  clock is not read: moving the clock back or forward, with the app running, asleep or killed, changes nothing
  (review: a Dart stopwatch restarts with the process and stops in deep sleep, so the first build gave time back to
  a student who killed the app and set the clock back). Within a run the stopwatch also counts, so time moves on
  between boot readings. After a restart, or without a boot clock (iOS for now), the wall clock − `started_at` counts
  the time away and the saved value stands; those limits are Open_Questions Q-19 (ASSUMED). This keeps Exam_Engine_
  Spec §3's "monotonic while the app runs" (a forward time correction no longer shortens an exam on Android).
- Times are whole seconds in UTC (`started_at` truncated at start), so what drift saves reads back identical.
  `submitted_at` = `started_at` + min(elapsed, duration): never before `started_at` (F020 refuses that for good) and
  never past `end_at`, so a phone reopened more than 7 days later still sends an attempt course-service accepts.
- `ExamController` (`features/exam/data/exam_controller.dart`, a kept-alive `AsyncNotifier`): `build` reopens the
  phone's running exam with its answers, flags and end time, and submits it at once if the end time has passed (if
  that write fails, the exam stays open and the next tick submits it); `start` saves the session (end time, boot
  reading, the paper's bundle text) before the state shows question 1; `choose` (tap the chosen option again →
  blank), `toggleFlag`, `tick` and `submit` write to drift first, then change the state (tests inject a failing store
  and check nothing is shown). All changes run one after the other (two quick taps choose, then clear). A tap after
  the end time is not saved: it submits the exam. One running exam per phone: checked in the transaction and by a
  partial unique index declared on the table (`@TableIndex.sql`).
- The paper is pinned: `exam_sessions.bundle` keeps the bundle text the exam started with (D-030 carry-over), so a new
  release replacing `bundles` never changes a running or unsynced attempt. `ExamPaper.parse` reads it with the D-029
  mapping (`bonus = bonus_reason != null`, negative marking from the number's shortest decimal text) into read-only
  question maps, and `start` refuses a paper the engine can't grade.
- An exam the phone can no longer run (an update changed the rules or the parser since it started) is handed in
  **ungraded**: status submitted with its saved answers and no `attempt_results` row, so course-service grades it
  (F039). It is never left running, which would block every new mock until sign-out (content and code review). The
  same holds when the shipped rules file can't be read (a broken build; the rules providers no longer retry). If the
  ungraded hand-in write itself fails, the next launch tries again; a failed graded reopen submit is retried by the
  next tick.
- Submit grades on the phone (Dart engine, shipped rules; one `rulesFileProvider` now feeds both the grading and the
  readiness rules) and stores the session as submitted plus `attempt_results` (`source = local`: the golden-shape
  result, outcomes, `time_taken_seconds`, `time_up`) in one transaction; an exam is submitted once. The sync queue and
  server result are F039. Sessions record `course_id` and `demo` (a demo attempt is never to be sent to course-service).
- Sign-out wipes the three tables (`PrivateData`, Rule B6) and the store's `cleared` event drops the exam held in
  memory; a tap or tick still in flight writes nothing (every write checks the exam is still running; tested at the
  controller with the wipe at several delays).
- Attempt ids are UUID v4 from `Random.secure`. Schema 3 (exam tables) and 4 (boot clock columns): the first build
  of this feature reached the test phone at 3, so 4 is a real upgrade step, tested from a version 3 file.
- Device check: `integration_test/exam_kill_test.dart`, three launches with real `am force-stop` kills (a 1-minute copy
  of DU_B_2025-26): the boot clock is read and saved on Android; same attempt, answers, flag and end time after the
  kill; submitted at the end time when reopened after it (2.00 / 3.4 %, matching the key). The demo build was
  installed over the schema-2 app and later over schema 3: both upgrades ran, the target picker, Papers (BN) and
  Course home open, leaving the demo (the wipe) runs, no errors.

**D-036 (2026-12-23) Start sheet, exam screen and answer sheet (F038).**
- Routes as Mobile_Guidelines §3: `/papers/:noteCode/start`, `/exam/:attemptId`, `/exam/:attemptId/omr`, all above the
  tabs (no bottom bar). Past papers rows and Course home's suggested paper ("Start this paper") open the start sheet.
- The start sheet loads the paper's bundle (downloading it if needed) and shows the duration, question count,
  negative marking and held count **from that bundle**, with its `source` line; Start hands the same text to the exam
  controller. A stale listing can't show one paper and run another (content review). A paper `ExamPaper.parse`
  refuses (no `source`, a stem or option that isn't a rich field), or the marking can't run (`checkGradable`, e.g.
  negative marking with 3 places), is refused here, before the timer starts, with "this paper has a problem" and
  no Try again (retrying can't change the paper).
- The timer has a row of its own under the app bar, with only Submit beside it; it wraps, never shrinks (code
  review: as the app bar title it was squeezed to a few pixels at text scale 2.0 and in demo mode). The question
  number, subject and answered count scroll with the question, so large text leaves room to read it (code review:
  with them fixed, Bangla at 2.0 left 118 px). Tested at 1.0, 1.3 and 2.0, EN and BN, signed in and demo, on
  360×690: the timer by its drawn size, the question area at least 380 px.
- Option letters follow the **paper's** language (ক-ঘ / A-D), not the app's. They are the ARB strings
  `examLettersBangla`/`examLettersEnglish` (equal in both files, a test checks); anything but 4 letters falls back to
  A-D rather than break a running exam.
- Question numbers are the paper's own `num` everywhere ("Question {num} of {last num}"), so the header, the answer
  sheet and the printed paper agree even where a number is missing.
- The bundle's `source` line is under every question (FR-3.4, Rule A4) and on the start sheet. Held questions look
  like any other during the exam; only the start sheet gives their count.
- Course home reads the running exam from the exam controller through a select (changes only on start/submit, never on
  the clock's ticks), after the controller has loaded; so a saved exam is offered at launch and one past its end is
  handed in when the app opens. Handing in (Submit, time up, also from the answer sheet or a dialog) returns to Course
  home with a SnackBar until F039 adds the result screen.

**D-037 (2026-12-23) Result screen, attempts sync queue and whose attempts these are (F039).**
- Handing in writes the exam's status, the phone's result and a `sync_queue` row with the exact
  `POST /api/v1/attempts` body in **one transaction**, so a submitted mock is never left unsent and never sent twice
  with different bodies. A demo mock gets no queue row: nothing from the demo leaves the phone.
- Sending: one run at a time (a second call waits for it and runs again after). Offline/5xx: retried after 30 s,
  doubling, at most 6 h, same body. A resend after a lost answer gets 200 with the stored result (course-service
  replays it). 409 means course-service holds a **different** body under this id (or another learner's): the attempt
  is read back with `GET /api/v1/attempts/{id}` and kept only if it is this one (same note code, release, start and
  hand-in times, and every choice); otherwise `conflict`, retried at the longest wait. 401: stop until the next
  sign-in, not counted as a try, code `unauthorized`. Another refusal (4xx) or a body that isn't this attempt's
  result: kept, retried after 6 h, code stored. A try planned more than 6 h ahead is due at once (the wall clock was
  set back). Triggers: right after the hand-in, app resume, sign-in, and a timer for the student's next due row
  (other owners' rows don't hide it). The server's result replaces the phone's (`source = server`, status `synced`,
  row removed); when `grade_matches_client` is false the event `grade_mismatch` is logged with ids only.
- **Owner:** every exam records the uid that started it (`owner_uid`; null in the demo), and only that uid's exams are
  sent, with that uid's token. Before **each** send the token and uid are read together (the token on both sides of
  the uid) and the queued row is read again, and that token is passed to the request (never re-read), so a sign-out
  or another student's sign-in during a run can't put an attempt in their account (code review: it could). A sign-in
  clears any stored token before it saves the new uid (and fails if it can't), so an old token whose clear failed at
  expiry never pairs with the next student's uid. A sign-in as someone else first deletes the previous student's exams and queue
  (`keepOnlyOwner`) before the new token is saved; the same student keeps theirs, and when the saved uid is theirs
  the exams with no known owner are claimed first (an expired token never costs them their unsent mocks). Exams
  started before the uid was known (older installs) are claimed at the next launch check. Exams already submitted
  under schema 4 (before the queue) are never queued: only developer phones have them. Sign-out warns when mocks
  are still unsent ("n mocks haven't been sent yet and will be lost"), then wipes them (Rule B6).
- **Result screen** (`/result/:attemptId`, above the tabs): mark and percent, right/wrong/not answered/held (and
  bonus when any), time taken, by subject, the change since the last attempt at the same paper (with "Updated
  paper" when the release differs), and a status line: checked by the server / not sent yet (offline) / the server
  didn't accept your sign-in, tried again the next time the app opens (401; not "sign in again": signing out would
  wipe the mock, and nothing re-checks the session on a course-service 401 yet, see Noticed) / the server didn't
  accept it, tried later (other refusals) / demo. Marks have a real minus
  sign (U+2212, as the negative marking line) and the language's digits everywhere (counts too). The title is a
  heading in the page, not the app bar: beside the Demo badge at text scale 2.0 an app bar title is cut to a few
  letters (seen on the phone). An exam the phone couldn't grade says so and shows the server's result once it
  arrives. A hand-in the student didn't see (time up while away or found past its end; or a paper that can't be read
  again on reopen, with its own words) leaves a notice on Course home with "See your result", cleared once it is
  opened and forgotten when the session changes.
- **Readiness and best score come from the mocks on this phone** (`StoredActivity`) until the server progress is read
  (F043): average of the last 3 mocks' percent; coverage = distinct questions graded right (by re-grading the stored
  answers) over the course's scored questions, counting only questions the set's current release still scores when
  that bundle is on the phone (as course-service; without it the older release's count, until F043); minutes = mock
  time in the last 7 days. A paper's best is its attempt with the highest mark, the latest on a tie (course-service's
  pick), shown by its percent. Practice minutes join with F041/F042. Demo mocks feed only the demo.
- Mutation checks: 25 mutants, 23 caught. Two equivalent: dropping the explicit JSON content type (dio's default is
  JSON) and dropping "still queued?" before storing a result (the foreign key refuses a result for a wiped exam).

**D-038 (2026-12-23) Review screen (F040).** `/review/:attemptId?filter=&subject=`, opened from the result screen
("Review answers") for a submitted exam on this phone.
- **One engine, one answer:** the review grades the stored answers with the same Dart engine and rules as the result
  (`paper.grade`), so its Wrong / Not answered counts are the phone's result counts (tested on the 4 demo papers with
  random sheets). It keeps no copy of right/wrong. Limit: once course-service's result replaces the phone's (F039),
  the result screen shows the server's counts; the two agree while both engines grade the same release (any
  `grade_mismatch` is logged). When corrections re-grade old attempts (P1, FR-16) the review must read the stored
  per-question outcomes instead of re-grading.
- **Held:** amber, info icon, "Under review, not scored"; no option is marked correct (the key of a held question is
  never shown), it is neither Wrong nor Not answered, and its explanation is hidden ("The explanation is hidden while
  this question is under review."): some held explanations name the disputed option (Q-20). **Bonus:** a badge, the paper's reason, and no option marked
  correct even if the bundle has a key (D-018). Until Q-14 is answered a bonus question with a pick is graded as the
  engine grades it, so a pick counts under Wrong, as on the result screen (the card itself says "Bonus question:
  everyone gets the mark"; recorded in Q-14 for the answer).
- Each option says it in words and icon as well as colour ("Your answer", "Correct answer"), and the screen-reader
  label carries both. An explanation shows through `RichQuestion`; none → "There is no explanation for this question."
- Filters (All / Wrong / Not answered / Flagged, each with its count) and the subject chips sit in the list header, so
  they scroll away at text scale 2.0 instead of taking half the screen; counts follow the chosen subject; a filter
  with nothing shows "No questions match" and "Show all questions". The title is a heading in the page (as D-037).
- A paper that can't be read again, or that this build's engine refuses to grade (`GradingError`, from the rules or
  the paper), shows "This paper can't be shown on this phone." without Try again (retrying won't help); the result
  screen hides "Review answers" for an unreadable paper. An explanation that is there but can't be read says so
  ("can't be shown in this version of the app"), never "no explanation". The outcome word is "Right", as on the
  result screen.
- Mutation checks: 14 mutants, 14 caught.

**D-039 (2026-12-23) Subject drill (F041).** `/practice` (setup) → `/practice/drill` (full screen).
- **Pool:** the target's sets **downloaded to this phone** (`PapersRepository.storedBundle`; no download from
  Practice), questions of the chosen subject that are not held, not bonus and have an answer key. A bonus question
  is left out (no option is shown as correct for one, D-018/D-038; without a key it can never be answered right,
  Q-14; no demo set has one). Count 10/20/30; a smaller pool gives a shorter drill and the setup says so.
- **Network:** the course's set list is read as Course home reads it (`papers.course`, its stored copy offline), so
  Practice opens offline once the course has been read. A set whose stored release is older than the release the
  course lists is fetched again (as Start does for a mock), once per release per app run, so a server still answering
  an older release can't make the setup fetch in a loop; offline the stored copy is used and the next read retries. The setup is read again
  whenever a bundle is saved (`AppDatabase.bundleSaved`, a plain signal, not a drift `watch()` stream, which never
  completes in widget tests): a paper downloaded from Past papers, or a new release, joins the pool without a
  restart.
- **Order (Exam_Engine_Spec §7):** never answered → last answered wrong → last answered right, shuffled within each
  group (`drillRandomProvider`, seeded in tests). "Last answered" is derived, not a `question_stats` table: the
  session's stored mocks and drills are graded with the result's engine and the latest attempt that answered a
  question (not blank, not skipped, not held) decides. One source of truth: it can't drift from the attempts, a
  correction re-grade (P1) changes it with them, and the sign-out wipe takes it.
- **Stored like an attempt:** one `exam_sessions` row per set drawn (`mode = drill`, `status = drilling`, untimed),
  created at Start; every answer (or skip, saved as null) is written before the outcome shows. Ending (after the last
  question, or "End practice" after asking) closes the drill's sessions **together**: a set with no answers is
  removed; each other set becomes one attempt (API_Design §3: one release per attempt) and, signed in, is queued in
  the same transaction with a `mode: drill` body (every shown question, null = skipped; no flags, no client mark)
  and sent by the F039 queue; the demo never queues. Sessions a killed app left open are closed the same way when
  Practice next opens.
- **Time:** course-service sums time taken per attempt, so a drill across two sets must not count its minutes twice.
  Answers are taken in time order from the drill's start; each one's time is since the answer before it (a clock
  moved back adds nothing); a set's attempt is submitted at its own last answer and started that much earlier
  (never before the drill started). Time left open after the last answer is not counted.
- **Changes earlier features:** Course home's minutes and coverage (F035/F039, `StoredActivity`) now count drills
  too (a drill session at most 180 minutes, Q-15), as course-service counts any mode. The sign-out warning (F030/F039)
  names unsent practice apart from unsent mocks.
- **Instant explanation (FR-4.7):** an option is tapped once; then right / wrong / skipped in colour, icon and words,
  "Your answer" and "Correct answer" on the options (and in the screen-reader labels), the explanation (or "no
  explanation" / "can't be shown", as the review), and Next / See summary. The summary counts right, wrong, skipped
  and done. A drill's server result has no mark (accuracy only): the sync accepts it by its counts.
- Mutation checks: 20 mutants, 18 caught; after review, 5 more (bonus left out, newer release fetched, figure
  notice, the save signal fired and watched), 5 caught. Two equivalent: skipping a blank in "last answered" (the engine already
  grades a blank as blank, never right or wrong) and an answered option staying tappable (the controller answers a
  question once). A third survivor showed a redundant check (the downloaded list beside the stored bundle), removed.

**D-040 (2026-12-24) Progress screen (F042).** `/progress` (the fourth tab) for the chosen target.
- **Source:** the attempts stored on this phone, through the same `CourseActivitySource` as Course home
  (`StoredActivity`), so the two never show another readiness, and it works in the demo and offline. Counted as
  course-service's `GET /me/progress` counts (API_Design §3): mocks with their stored percent; per paper the mock
  count, best (highest mark, latest on a tie; `bestMocks`, now shared with Past papers) and last; accuracy by subject
  = right/wrong over every mock and drill answer, graded by the paper each ran (blank and held are not answers);
  coverage and minutes as D-037/D-039. Reading course-service's progress (attempts from another phone, or ones made
  before a reinstall) is **P1**: D-037's "until F043" meant this, and F043 is the leaderboard.
- **Readiness:** the same estimate as Course home, always labelled "estimate", with its inputs shown: the mean of the
  latest mocks (at most rules `last_mocks`), coverage, minutes in the last 7 days, and a note that it does not predict
  the admission result. "—" before the first mock, even with practice answers.
- **Weakest subject (FR-7.3, Q-21 ASSUMED):** named only once a subject has 10 answers; the lowest share right,
  compared exactly; ties → more answers, then subject id. "Practise <subject>" opens `/practice?subject=`. Before
  that, a notice says when it will be named.
- **New student (FR-7.4):** nothing done (no mock, no answer) → "Take your first mock" and Go to Past papers; no
  empty charts. Practice answers without a mock show the subjects and "No mocks yet".
- Each paper card has "See last result" (`/result/:attemptId` of its latest mock). A mocked paper the course no
  longer lists still counts, titled "A paper no longer in this course".
- Differences from course-service, by design or harmless: a mock handed in whose result can't be read counts in
  subjects and coverage but not in the mock count until its result arrives (the server always has one); a bonus
  question without a key counts as wrong in its subject, as on the server (D-025, Q-14). Cards on the same instant
  are ordered by note code, descending, as the server.
- Mutation checks: 17 mutants; 14 caught at first, 3 survivors showed missing tests (a tie with fewer answers later,
  equal percents without a mark, See last result on a paper whose best is not its last), added; 17/17 caught.

**D-041 (2026-12-24) Study Room leaderboard in the app (F043).** `/leaderboard`, full screen, opened from a card on
Progress that only a signed-in student sees (hidden in demo mode; the route itself says "Sign in to see the
leaderboard" and calls nothing).
- **Call:** `Campus365Api.studyRoomLeaderboard` (`GET /api/v1/study-libraries/leaderboard`, the one read-only call
  phase D adds to the app's Campus365 client), first page of 20, tabs Weekly / Monthly / All time sending
  `weekly` / `monthly` / `all` (Q-04's default). Parsed with course-service's client rules (Campus365_Integration
  §2a): only the documented `LeaderboardResponse` layout and `LeaderboardEntry` names; any other layout or name is a
  shape error (logged as `c365_shape_error {endpoint: leaderboard}`, no payload) and a 4xx (e.g. a timeframe the
  server doesn't know) a request error, both shown as "This leaderboard isn't available right now" with Try again;
  unreachable says so. Two additions, both on documented fields: without `current_user_entry` the own row is the
  entry marked `is_current_user`, and a negative `total_participants` is ignored. Names and points are shown as sent,
  never "fixed" (§8); nothing from the board is stored.
- **Own row:** "Your place: #rank · points" from `current_user_entry`, else the row marked `is_current_user`. A row
  is highlighted and labelled "You" only when it is marked `is_current_user` or has `current_user_entry`'s `user_id`
  (never by rank and name: two students can share both). Not ranked → said so.
- **Refused token (Rule I4):** the call reads its token with `SessionController.currentToken()`, which carries the
  session it was read in. `renew` refreshes once (calls refused at the same time share it), stores the fresh token
  and the call is retried once; a refused refresh, or a second refusal (`expireIf`), ends the session as expired
  ("Please sign in again", token cleared, unsent attempts kept as D-028). Only for the session the token was read in:
  after a sign-out or another sign-in a late refusal changes nothing (no refresh, no token written beside another
  student's uid, no expiry of the new student); a token already replaced by a refresh that finished meanwhile is
  used without refreshing again (a second refresh of the old token would be refused and end a valid session).
  Campus365 unreachable during the refresh keeps the session and shows the offline message.
- Phone (2026-12-24): signed in with the test account, the beta API answered all three timeframes in the documented
  layout (Q-04 note); Weekly and All time empty, Monthly 2 rows, the test account not among them ("not on this
  leaderboard yet", confirmed from `is_current_user` and `user_id`). Demo: no card.
- Rows are stacked (rank and name, then points), not a ListTile, and the tabs scroll: at text scale 2.0 on a 360 dp
  phone a ListTile left no room for the points, and three fixed tabs faded their labels out.
- Mutation checks: provider/API/screen 15 mutants, 12 caught at first; 2 survivors showed missing tests (a negative
  participant count, "You" known only from `current_user_entry`), added; 1 equivalent (the session check before the
  token read: a demo session has no stored token). Session renewal (after the code review) 9 mutants: 7 caught (one
  after an added test: no refresh sent once signed out); 2 equivalent (duplicate stale-session checks that run
  anyway).

**D-042 (2026-12-24) Settings (F044).** `/settings`, full screen, opened from a gear beside the sign-out icon on Course
home (the icon stays: one tap to sign out; Settings holds it too). Its title is a heading in the page, not the app bar
(beside the Demo badge at text scale 2.0 an app bar title is cut, as on the result screen).
- **Language and theme:** each has "Same as the phone" (the default) plus English / বাংলা, or Light / Dark. A choice
  applies at once (the app rebuilds with the new locale or theme; no restart) and is saved as a drift `preferences`
  row (`language`, `theme`), read once at launch (`SavedChoice` in `app/locale.dart`; a choice made before the saved
  value arrives wins; an unknown value follows the phone). They are the phone's, not the student's: kept at sign-out.
  A save that fails still applies until the app closes and says so (in the language just chosen). The saved value
  arrives a moment after launch (drift), behind the launch screen; the first frames may follow the phone.
  "English" and "বাংলা" are each written, and read out, in their own language.
- **Target:** the chosen course's title (in the app language) and "Change target", which pushes the picker; a choice
  returns to Settings (D-031). With no course list on the phone (offline, never loaded) only "Change target" shows.
- **Account:** Sign out (asks first, as on Course home) or, in the demo, Leave the demo.
- **About:** app name, `Version 1.0.0 (build 1)` from `app/app_info.dart` (a test keeps it equal to pubspec.yaml; no
  package for one string; in Bangla with Bangla digits, Rule C3), the disclaimer and the sources (wording ASSUMED,
  Q-22). A build made with `--build-name`/`--build-number` would differ from About; nothing passes them today.
- Mutation checks: 14 mutants, 14 caught (after the code review added tests for a save the database refuses, the
  target title's language, the version's digits and the language names' own locale).
- Phone (2026-12-24): signed in (target fixed in a temporary build, as the phone can't reach course-service) Bangla and
  Dark applied at once and kept after closing the app; text scale 2.0 in Bangla, title whole, version in Bangla
  digits; Sign out from Settings asked first and kept the language. Demo: Bangla target title, Change target back to
  Settings with the new title, Leave the demo; 0 Flutter errors; phone restored (font 1.0, app language and theme
  following the phone).

**D-043 (2026-12-24) A release APK on every push (asked by the human).** `.github/workflows/release-apk.yml` builds
`flutter build apk --release` on every push (Java 17, Flutter from pubspec's `environment.flutter`). On the default
branch it deletes the rolling `latest` release and its tag and creates it again at the pushed commit, marked Latest,
with `studyroom-course-<short sha>.apk`; on other branches the APK stays a run artifact (14 days) so a branch never
replaces what is shared. One run per ref at a time, never cancelled midway. Signed with the debug key as the release
build type already is (a demo build, not a store build); no secret is used. Defines from repository variables with
the demo defaults (DEMO_MODE true, beta Campus365). The same build was made locally and run on the phone (demo
opened, 0 Flutter errors). Note: the app allows no cleartext HTTP, so a non-demo build needs an `https`
COURSE_API_BASE (Q-12). Amended the same day: the first run built the APK but stopped at the artifact upload ("Artifact storage
quota has been hit" on the account), before the release step; the default branch now skips the artifact (the release
holds the APK) and the upload on other branches is best effort (`continue-on-error`).

**D-044 (2026-12-24) The L3 gate (F045): the whole app on an emulator, and the local stack with a fake Campus365.**
`integration_test/exam_flow_test.dart` drives the real `App` (router, assets, rules, real clocks, drift on a file in
the cache folder) through its screens. "Restart" is a new ProviderScope and a new database connection over the same
file, which proves the exam is restored from storage (the real process kill stays F037's check). Expected counts
come from the shipped bundle's own answer key, never from the app's grading. The signed-in flow uses an in-process
fake Campus365 for the app (sign-in is unit-tested against recorded shapes) and a real course-service that validates
the synthetic `e2e-token` against `apps/backend/tests/e2e/fake_campus365.py` (`infra/docker-compose.e2e.yml`), so no
real account or beta call is involved. It is under `tests/` so the secret and Campus365-call checks treat it as a test
double, and ruff checks it with the backend tests (it also passes `mypy --strict`, run by hand). Debug builds allow plain HTTP to 10.0.2.2, localhost and 127.0.0.1 only (a
debug-source-set network security config; release builds are unchanged and still HTTPS-only, Q-12). `verify.sh e2e`
picks `E2E_DEVICE` or the first emulator (never a phone by itself: `flutter test` uninstalls the app and its data),
fails without docker, checks the stack serves the course the test takes, and afterwards (also on Ctrl-C) deletes the
synthetic student's attempts and puts the normal stack back. After the code review (FAIL: a missing docker only
skipped the signed-in flow; the restore check didn't cover the end time) both were fixed, with the reviewer's
should-fixes (mark from rules.json, the review's answer key checked, `settle` fails on timeout, the fake's `/me` in
the documented shape). The F037 kill check
is opt-in (`F037_KILL_CHECK=true`): one `flutter test` pass can't kill the app and would leave its phase file behind.
Through the human's adb tunnel `flutter test` can't connect, so on the phone the file is built as the app (§9 step 4);
the signed-in flow there needs port 8100 in the tunnel.

**D-045 (2026-12-24) Redesign every screen before P1, in the Campus365 web's look (asked and approved by the human).**
The human asked for the whole app to follow campus365.app and its Study Room before P1 starts, and approved the
proposal on the design canvas (https://claude.ai/artifact/R9qZKu2BQcJdPoZx3ZKoFL) on 2026-12-24.
- Look: Plus Jakarta Sans (800 headlines, tight letter-spacing) for Latin, **Hind Siliguri** for Bangla (the human's
  choice over Noto Sans Bengali and Anek Bangla); both bundled with their OFL licences, never fetched at run time
  (offline, and no request to a font server). Indigo #4F46E5 -> violet #7C3AED -> fuchsia #D946EF gradient on hero
  cards and the active tab; cool grey ground; white 16-24 px cards; pill buttons; 150 ms taps as on the web.
- Navigation: **no side drawer** (the human's choice). A floating frosted bottom bar (Home, Papers, Practice,
  Progress, with labels) whose gradient bubble springs to the tapped tab; hidden on exam, result and review.
  Settings opens from the avatar on Course home; the leaderboard from Progress and the Home tiles.
- Motion: every animation has a Reduce Motion path (MediaQuery.disableAnimations) with no movement beyond a fade.
- Answer states keep colour + icon + words (Rule E5); exam behaviour, marks and keys are untouched: this is a visual
  change only, and every existing test must still pass.
- Tracking: `feature.py` has no add command, so the eight entries (F047-F049, F068-F072; F050-F067 were taken) were
  added to `feature_list.json` as `not_started` in phase D with the human's approval. Phase D therefore reads 29/37
  until they pass; the P1 gate waits for them.
- F047 (built 2026-12-24), where the build departs from the canvas, and why:
  - White text never sits on #D946EF (3.5:1): the hero gradient and the primary button end on #C026D3 (4.7:1);
    #D946EF stays in the bar's bubble, behind an icon. The hero's two white circles are 3% and 2% (over #C026D3 a
    white overlay above 3% drops white text below 4.5:1). Light answer colours were darkened so their words keep
    4.5:1 on the grey ground and on a 10% tint of themselves over a card or the ground, as the review and drill tags
    draw them: correct #136C35, wrong #B91C1C, held #9A4409, blank #475569. Chips draw on an opaque 6% tint over the
    card colour, so a chip reads the same on any surface. (Found by the reviewer: the first build checked chips on
    cards only and the hero's bare stops only.)
  - The hero's slowly drifting gradient was dropped: an animation that never ends costs battery and keeps widget
    tests from settling. Motion is one-shot only.
  - The bottom bar sits below the content (Scaffold.bottomNavigationBar), not over it: content scrolling behind
    a floating bar would need every screen's padding changed, and the last row could hide under it. So there is no
    blur (nothing behind to blur); the bar is the card colour at 95% with the brand glow.
  - Bar labels shrink to fit their tab instead of being cut with an ellipsis (Bangla at text scale 2.0).
  - `scripts/review_diff.py` skips only its e-mail check for `apps/mobile/assets/fonts/OFL-*.txt` (every other rule
    still runs there): the Hind Siliguri licence's copyright line carries the foundry's contact address, and the OFL
    requires it to ship unchanged. A change to the harness's own gate, made in F047; the human should know.
  - Bar tabs are equal height and laid out from the top, so the selected icon stays in the bubble at any text size;
    each tab tells TalkBack "Tab n of 4" as Material's bar did. A loading PillButton keeps its colours (busy, not
    disabled).
- F069 (result and review, built 2026-12-24), where the build departs from the canvas, and why:
  - Review stays one scrolling list with its filters. The canvas showed one question at a time with "Previous wrong /
    Next wrong", but that would change how review works, and F069 is a visual change only. It could be a P1 idea.
  - The review stem is normal weight (the canvas had 600): a bold stem makes its maths bold, and in physics bold can
    mean a vector. Seen on the phone; a test now keeps every question text at most w500.
  - Words on the result hero are pure white (the canvas faded some to 90%), so they keep full contrast on the
    gradient. The status line sits on the hero as a white pill with light-theme colours, in dark mode too.
  - The mark counts up once, the first time it is shown (none under Reduce Motion). A server mark arriving while the
    screen is open replaces it at once, without counting. TalkBack always hears the whole mark, never a step.
  - "Review answers" is the gradient pill, "Back to Course home" the outlined one under it (the gradient one when the
    paper can't be reviewed). Count tiles are two to a row, one at large text.
  - The student's own flag is grey with an outlined flag; "Under review, not scored" stays amber with an info icon,
    so the two are never confused (the exam-content reviewer's warning from F068).
  - A filled option letter takes white or dark ink, whichever contrasts more with its circle: Flutter's brightness
    guess gave 2.8:1 on a dark-mode answer colour (caught by a test). Letters and tag icons grow with the text.
- F070 (practice and drill, built 2026-12-24). The canvas had no practice board, so this follows the review's look:
  - The letter circle, its ink, the explanation box and the subject pill are shared by the review and the drill
    (`core/widgets/answer_parts.dart`), so an answered question looks the same in both.
  - The subject pill has its own 10% tint over the card: on the drill's grey ground the page colour made it vanish
    (seen on the phone).
  - The drill's outcome chip keeps its live region, so TalkBack reads "Right" or "Wrong" as soon as it appears. The
    thin bar under "Question n of m" is decorative; the heading says the same.
- F071 (progress, leaderboard, settings and the shared states, built 2026-12-24):
  - The readiness ring and the filling bar are shared widgets (`core/widgets/readiness_ring.dart`, `fill_bar.dart`),
    used by Course home, Progress and the result, so the three draw the same estimate and the same bars.
  - Progress: readiness on the gradient hero with its inputs; the weakest subject, accuracy by subject and each paper
    as cards; the paper's version and mock count as chips; "See last result" a second (outlined) pill. The leaderboard
    link is one card, read as one button.
  - Leaderboard: the three periods stay a TabBar (scrollable, so labels are whole at text scale 2.0), drawn as pills
    (the chosen one on the gradient). Your place is on the hero. Places 1-3 have a gradient badge, the rest a tinted one;
    the student's row is a highlighted card and says "You" in a chip. A long rank shrinks to fit its circle at 2.0.
  - Settings: each group is a card under its heading. Each heading is its own semantics node: next to a card with one
    row (Account) it was read as part of that button (seen with uiautomator on the phone); so is the About text, which
    otherwise joined the licences row's button. About has a new
    "Open-source licences" row (showLicensePage), so the bundled fonts' OFL can be read in the app.
  - Shared states: `Notice` is rounder with a hairline border and a top-aligned icon, everywhere it is used. An icon that
    grew with the text was tried and dropped: at 2.0 it pushed Past papers' Try again off a 360×690 screen. The target
    picker's error state uses the pill button, like the other error states.
  - Not changed, for the human: `AppDurations.fill` is 600 ms (set in F047, used by the ring and the bars), longer than
    Rules E6's 300 ms. It runs once, never on an answer, and is skipped under Reduce Motion; say if it should be 300 ms.

**D-046 (2026-12-24) `import --all` and a daily catalogue sync (F051, FR-2.4, FR-10.7).**
  - `import --all` imports every PUBLISHED set. Pages are fetched and checked first (the page's `language_primary` must
    agree with the catalogue's `edition_version`), then each set is built and stored on its own, as with `--demo`; one
    failing set never stops the others. A PUBLISHED entry the catalogue parser rejects is reported as FAILED (a nightly
    job must not lose a set silently); a catalogue with no PUBLISHED set stops the run (exit 2: likely an outage); a
    derived course id the app can't open (`[A-Za-z0-9_-]+`) fails that set.
  - Course per set: a demo set keeps its `demo_sets.json` course; any other set goes to
    `<university>-<unit>-<language>`. That id is the scheme the demo courses already use, so new DU Unit-A Bangla years
    join `DU-A-bn` (keeping its demo title and flag) instead of making a second course. A new target becomes a course
    titled from `content/catalog/course_titles.json` (Q-24, ASSUMED; Rule C1 keeps the Bangla wording out of code).
    `CourseSpec.is_demo` replaces the importer's hard-coded `is_demo = True`.
  - Twins: derived only when a paper has exactly one Bangla and one English set (same university, unit, year, set
    label), by the catalogue's `edition_version`, from the catalogue alone: links are stable and run both ways whichever
    sets import, and a twin that failed to import is not served, so the API reports none (D-024). (A first version
    grouped the pages that parsed; it linked sets to twins whose bundle then failed and missed twins that failed the
    page checks, frozen per release. Found by the content reviewer and the first real run.) A set whose page language
    disagrees with its `edition_version` is refused. A release keeps the twin it was first stored with: otherwise a twin
    published later would make the stored release "built differently" (refused by D-021) every night. Demo sets keep
    D-021's strict rule (a changed twin in `demo_sets.json` is refused). The stored twin is read in `store.py` after the
    set's advisory lock (`lock_set`, `stored_twin`), so all importer DB access stays in store.py.
  - `--all` never writes `content/bundles/` (Content_Pipeline §9: only demo bundles are committed).
  - The schedule is a `sync` command (a loop that wakes at least hourly and runs `import --all` at `CATALOG_SYNC_AT`,
    UTC), not cron: it needs nothing on the host, runs the same in compose and on a server, and a failed run never ends
    the schedule. Locally it is the compose service `catalog-sync` under profile `sync` (off by default), which mounts
    the checkout read-only because the importer reads `content/` (the course-service image ships only `app/`). So it
    also reads the checkout's `.env` files, like the importer on the host; compose sets the variables it relies on.
    `init: true` lets `docker stop` end it at once.
  - Out of scope: withdrawn sets stay as stored (Q-25, OPEN); re-grading after a new release is F052.

**D-047 (2026-12-24) Corrections: re-grade on import, tell the student on the phone (F052, FR-16, Q-26, Q-27).**
  - The importer re-grades in the set's own transaction, after storing it, on every run (not only on a new release): a
    release is never current without its attempts graded on it, and an attempt that committed on the old release while
    a release was being stored, or that a failed re-grade left, is taken by the next run. An unexpected re-grade error
    rolls that set back and fails it alone; the other sets still import. Only attempts on another release of the set
    that were graded on a corrected question (answer, held or bonus changed) are touched. Making an older stored
    release current again re-grades onto it the same way (the current release is what students are marked on).
  - "Comparable" releases only (`app/domain/corrections.py`): the same question ids and negative marking, and each
    corrected question's stem, options and figure (`svg`) word for word the same. Per attempt, also no question it
    answered may read differently (review would show the student's letter against text they never read). Otherwise
    the old grading stands and the run reports "not re-graded: <reason>" for a human to look at. A changed negative
    marking is not a corrected answer: the student would be told "the answer key was corrected" for a penalty change,
    so it is reported, not applied. Choices are never changed. Only corrected questions' outcomes are rewritten.
  - Every mode is re-graded (practice and drill feed accuracy and coverage). One `attempt_correction` row per re-grade
    keeps the mark before and after; `GET /me/corrections` lists the unseen ones, `POST …/seen` closes one. A late
    submit on an older release is re-graded at submit and listed too (the phone showed the old key's mark). The
    attempt's `grade_matches_client` becomes `null`: the phone's mark was for the old key, not a mismatch.
  - `attempts/results.py` holds `graded_questions`/`result_values`, shared by submit and re-grade (moved out of
    `attempts/service.py` to avoid an import cycle with the corrections service).
  - The app takes corrections after its queue is sent (launch, sign-in, resume, each hand-in): it reads the attempt
    back and fetches the bundle of the release the attempt is now on with `GET /sets/{code}/bundle?release=` (current
    or not: a later release that corrected nothing leaves the attempt on its release, and a phone that only asked for
    the current bundle would wait forever; found by both reviewers). It replaces the result and the exam's paper in
    one transaction, so review and the subject figures use the corrected key with the same answers. A mock whose mark
    changed gets a Course home notice (drift `correction_notices`, schema 6) until dismissed; a later correction keeps
    the first old mark, one that brings it back removes the notice, and a re-run after a failed "seen" changes
    nothing (a dismissed notice stays dismissed). Practice and drill results change silently.
  - Between a late submit's answer (the re-graded result) and the correction run right after it, the result screen
    can briefly count a corrected question with the new key while review still has the old paper; the hand-in starts
    the correction run as soon as the send returns.
  - An attempt that is not on this phone (taken on another phone, or wiped at sign-out) has nothing to update: its
    correction is marked seen (Q-27: one phone per student; a second phone keeps its old result until an attempts-list
    sync exists). One still queued, a demo's or another student's waits.
  - Reviewers' remaining notes, not done: the correction's release ids are not tied to the attempt's set by a composite
    key (only the service writes them).

**D-048 (2026-12-24) Fix my mistakes is a drill over the student's own mistakes (F053, FR-6.2, Q-28).**
  - The list is derived, not stored: from the attempts on the phone (mocks and drills of the target, demo or not as the
    session is), each graded by the result's engine on its own paper, so it never disagrees with a mark and follows a
    correction (F052 replaces the paper). The latest showing decides: a mock shows its whole paper (an unanswered
    question was left blank), a drill the questions it asked (skipped = blank). Nothing new to sync or wipe.
  - A session is a drill (`DrillController.startMistakes`, `subject` null): its answers are saved as `drill` sessions
    and sent like any drill, so a right answer takes the question off the list on this phone, and the drill order and
    progress count it too. Up to 20 at a time, oldest mistake first (nothing is starved). Questions are shown as the
    downloaded papers read now; one since held, or from a set no longer on the phone, is left out.
  - It lives on the Practice screen as a card under the subject drill (count, "Up to 20 at a time", start), not a
    separate route: the outline's "Fix my mistakes · Practise" is that card.

**D-049 (2026-12-24) Flash cards are a self-rated deck that leaves no record (F054, FR-6.3, Q-29).**
  - A deck is drawn like a subject drill (`drawDrill`: never answered first, then last wrong, then last right) from the
    subject and count chosen on Practice, so the setup is shared; a "Flash cards" button sits under "Start practice"
    and takes the same one-start-at-a-time guard (D-048).
  - Front: the question and its options (many questions read "which of the following", so the stem alone can't stand);
    back: the correct option marked in colour, icon and words, and the explanation. A card is rated only after its
    answer shows, by button or by swipe (right = Know it, left = Again); Again puts it at the back of the deck.
  - Pure domain (`FlashDeck`, immutable) under a session-bound controller. Nothing is stored or sent: the student rates
    themselves, so it must not feed mistakes, progress, readiness or the drill order, and there is nothing to sync
    until the XP feature decides what a deck earns (the web gives +5 XP at 70%; the summary already shows "known first
    time").

**D-050 (2026-12-24) Delete my course data deletes on the server first, then on the phone, with the sync held (F060,
FR-9.3).**
  - Server: `DELETE /api/v1/me` (new `privacy` module) deletes, in one transaction, the learner's attempts (answers and
    corrections by `ON DELETE CASCADE`) and their `learner` row; 204, also when there is nothing; logged as
    `course_data_deleted` with the count only. The learner row is safe to delete: a cached identity skips the upsert,
    but every attempt submit already calls `ensure_learner`, and a test submits again with the same token right after.
  - Phone: Settings → Account → "Delete my course data" (signed in only; the demo has nothing on a server), asks first
    in the danger colour. `DeleteMyData` runs inside `AttemptSync.hold`, which waits for a send in flight and defers any
    run asked for meanwhile, so nothing queued re-creates an attempt between the two deletes. Only after the server's
    204 is the phone wiped (`ExamStore.clear`): exams, answers, results, the queue, correction notices. A failure
    leaves both sides as they were, and says so. The account, the sign-in, the target and downloaded papers stay.
  - After review: the server locks the learner row before deleting (an attempt stored at the same moment waits on
    its foreign key and starts over afterwards), maps a racing write (`IntegrityError`) to a retryable 503, and
    rolls back under `suppress` with the error type logged only. The app follows Rule I4: a refused token is
    refreshed once and the delete sent again; a refused refresh (or the fresh token refused) ends the session
    ("sign in again"); Campus365 unreachable for the refresh reads as offline. Any other refusal (e.g. an older
    server without the route, 404) says "refused", nothing deleted.
  - Known gap: if the phone can't be wiped after the server's 204, the queue is still there and the next sync may
    send a queued attempt again, putting it back on the server. The message says to try again, and trying again
    deletes it on both sides. Rare (local storage failing), so no separate repair step.

**D-051 (2026-12-24) Downloads lists what is stored on this phone, and deleting one touches only that copy (F063,
FR-3.5).**
  - Settings → Storage → "Downloaded papers" (with the total) opens `/settings/downloads`: every row of `bundles`,
    newest download first, as "{year} admission test (Set …)", the university code, the bundle's own unit label, the
    version, and its size. Size = UTF-8 bytes of the stored text, in decimal units as Android counts them (KB whole
    and rounded up, so nothing stored shows 0; MB with one decimal above 999 KB). Labels are read inside SQLite
    (`json_extract`, guarded by `json_valid`) so no paper is parsed to list it; a damaged copy is listed by its code
    and can be deleted.
  - Delete asks first (it says practice and Fix my mistakes draw only from downloaded papers, that results and
    reviews stay, and that it downloads again online), then removes that row and fires `bundlesChanged` (renamed
    from `bundleSaved`), so Practice reads its papers again and Past papers stops saying "Saved on this phone" (its
    tab stays alive under Settings, so `papersListProvider` watches `bundleRevisionProvider`, now in `core/db`). The
    Downloads list listens to that event before its first read, so a change made meanwhile is read too (a drift
    `.watch()` query was tried: it leaves a timer pending in widget tests). Side effect, accepted: Past papers now
    reads again on every download too (one more course-listing request while the start sheet downloads a paper; a
    304 fires nothing), which also fixes the old lag where a paper just downloaded still said "Downloads when you
    open it". Exams keep their own copy of the paper (D-030), so a
    running exam, results and reviews are untouched; the paper downloads again when opened online.
  - Shown signed in and in the demo alike: bundles are public content kept across sign-out, and the demo's own
    papers ship in the app (not in `bundles`), so they are never listed or deleted.
  - The unit label is the bundle's own (it may already say the version, e.g. "Unit A — Bangla Version"); the version
    is still shown, because an English bundle's unit label doesn't say "English".

**D-052 (2026-12-25) The daily reminder is one local notification; the streak counts days with an answered question
(F059, FR-9.2, FR-17, Q-30).**
  - Packages approved by the human (2026-12-25): `flutter_local_notifications` 23.2.0, `timezone` 0.11.2,
    `flutter_timezone` 5.1.1. Android: compileSdk 37 (`maxOf(flutter default, 37)`), desugaring, the boot permission
    and the plugin's receivers; `inexactAllowWhileIdle`, so no exact-alarm permission (it may come a few minutes late).
    The phone's zone comes from `flutter_timezone`; Asia/Dhaka if it can't be read.
  - Settings → Reminder: off by default. Turning it on asks the phone for permission (never at launch); a no keeps it
    off and says how to allow notifications. Then 8 in the evening, changeable with the time picker (Material's own
    format: 12-hour in English, 24-hour in Bangla, Bangla digits). Saved as the `reminderTime` preference (kept at
    sign-out). A save that fails puts the phone back as Settings shows it. Off cancels the notification first.
  - The notification's words (title, text, Android channel name) are in the app's language: a saved reminder is
    scheduled again whenever the app's language is known or changes, so at every launch too (`ReminderSync` in
    `MaterialApp.builder`). It says nothing about the student.
  - Streak (Q-30's default, ASSUMED): consecutive local days with at least one question answered with a choice
    (mocks and drills; the demo's exams count only in the demo); today counts once answered, and until then a run to
    yesterday still stands ("answer today to keep it going"). Course home shows it under the next-step card and
    waits for its first read before showing, so nothing jumps; it reads again after every answer saved.
  - Known limits: an answer's time is its last change, so flagging an answered question on a later day moves it to
    that day (only possible within one mock); the card doesn't change by itself at midnight (it reads again on the
    next answer or visit). iOS is set up but untested (no Mac, F067).
  - On, but notifications since turned off for the app (or the reminder's channel blocked) in the phone's settings:
    Settings says so under the switch, checked on opening, after turning on and whenever the app comes back.


**D-053 (2026-12-25) The university admission guide is one sourced document per university, public, loaded all or
nothing (F074, FR-21, Q-32 to Q-36).**
  - Asked for by the human on 2026-12-25 ("Admission Aid"): a section with every university's admission facts.
  - Storage: `guide_university` (migration `0005`) holds each university's whole document as jsonb, validated by one
    Pydantic model (`app/modules/universities/document.py`), with the list's filter columns copied out. A document rather
    than a dozen tables: the facts vary a lot between universities, the app reads whole pages, and the admin panel
    (F077) can edit and re-validate one document. Separate from `university` (the importer's course targets); the id is
    the same code (`DU`), so a course can link to its guide page.
  - Sources (Q-36): every section names its sources (URL, title, date checked); an unknown fact is absent, never
    guessed; every source must be cited and every citation must exist. Third-party portals (such as the one the human
    pointed to, marked "all rights reserved") are only a pointer to official circulars, never copied.
  - Loading: `python -m app.importer guide` from `content/universities/`, all or nothing (one bad file → nothing
    written), and the table then holds exactly the files' universities (F077 will change this once admins edit).
    A load of no files is refused unless `--allow-empty` (a wrong `--dir` must never wipe the guide). An unknown fact
    is an absent key: a file with an explicit null is refused.
  - One read policy: documents are validated when written (the loader; F077 likewise) and every read serves them as
    stored, so `/guide`, the list and a page always agree; a schema change means a reload.
  - API: `GET /guide` (all of it, ETag/304, for the app's offline copy), `GET /universities` (filters, pages),
    `GET /universities/{id}`. Public: no token, so the demo and signed-out students can read it; no student data.

**D-054 (2026-12-25) The guide's first data comes from Wikipedia and official admission pages (DU, RU, JnU, RUET,
BUP, HSTU), and unsourced facts stay out (F075, Q-36).**
  - Coverage: 62 public universities (every one on the UGC list as Wikipedia gives it, except Shariatpur Agricultural
    University, which no source describes yet) and 108 private ones (name, year, website, category only).
  - Sources: each university's English Wikipedia article (name, Bangla name, year, website, coordinates, hall count
    where the article states it; counts the article itself contradicts are left out), the Wikipedia list of
    universities (category, private universities), the Bangla Wikipedia GST page (23 members, 2026-27) and
    agricultural cluster page (9 members), the list of admission tests (14 universities with their own test from
    2024-25), and official pages and circulars for 2026-27: DU (portal: units, window, exam dates and times,
    helplines), RU (portal: window, exam dates, eligibility), JnU (portal: exam dates, eligibility), RUET (circular:
    window, fees, exam), BUP (circular: window, fees, exam per faculty, helplines), HSTU (portal: helplines). The other
    official sites refused automated reading (bot checks), need a browser, or didn't answer: Q-37 asks the human.
  - The GST 2026-27 member list (23) is Bangla Wikipedia's; its reference is an older gstadmission.ac.bd page, so it is
    unconfirmed until the official list is read. KUET, CUET and RUET are labelled `own` because the cited list says
    they hold their own tests from 2024-25; F075's wording still names the combined CKRUET test.
  - PSTU is in both the GST and the agricultural cluster lists; it is labelled GST (its general units), one value only.
  - `short_name` and `profile.admission_test` became optional (absent when unsourced), as F074's rule for every other
    fact; the list returns them as null. A Bangla name not read verbatim from a cited source is the English name for
    now (all private universities: their only source is the English list); the check counts untranslated names, short
    names and Bangla addresses with less detail than the English.
  - Private ids are `P-` + initials, so they can never collide with a public university's code.
  - review_diff allows an institution's role address (helpline@, admission@, info@ …) on a university, education or
    government domain, on an "email" line in content/universities/ only.

**D-055 (2026-12-25) Admission Aid: the name in Latin letters, the Campus365 logo from the brand kit (F073, FR-20,
Q-34).**
  - The app's name is "Admission Aid" in both languages (Android label, iOS display and bundle name, title, sign in, launch,
    About, the licences page). The line with it says what it is and by whom: "Campus365 · University admission prep" /
    "Campus365 · বিশ্ববিদ্যালয় ভর্তি প্রস্তুতি" (it replaces "Campus365 · Study Room"). The leaderboard keeps "Campus365
    Study Room": that is the Campus365 product it shares. The notification shows the app's label, so the reminder
    channel ("Study reminder") keeps its name. Its small icon was the launcher mipmap: with the new full-colour icon it
    would be a blob (Android draws small icons from alpha only), so it is now `drawable/ic_stat_reminder`, the same
    logo paths in one colour on a 24dp grid, kept in release builds by `raw/keep.xml` (it is named only from Dart).
  - Launcher icon (Android): an adaptive icon whose layers are vector drawables redrawn from the kit's
    `Campus365_Icon_Color.svg` (foreground), the "Cosmic" tile gradient (background) and a one-colour copy
    (monochrome, for Android 13+ themed icons). The logo is drawn at scale 0.27 (about 57% of the 72dp visible
    circle, as the kit's app-store icon): it stays inside the 66dp safe zone and keeps the kit's clearspace (one C-arc
    stroke) to the edge of the launcher's mask. Android 7 gets the kit's rounded app tile
    (`Campus365_Icon_AppTile_Cosmic.svg`), rendered with flutter_svg into each density as a PNG with transparent
    corners. The applicationId stays `app.campus365.studyroom.course` (renaming it would make a new app on phones).
  - In the app the badge is the kit's SVG on a white rounded tile (flutter_svg, already a dependency), so its colours
    stay true on the gradient. iOS app icons are not changed yet (Android first; Noticed).
**D-056 (2026-12-25) The Universities tab reads the public guide defensively, keeps it offline, and opens links
through the app's own channel (F076, FR-21, Q-33, Q-35, Q-36).**
  - A fifth tab, "Universities" / "বিশ্ববিদ্যালয়" (Q-33), with two views: the admission routine (every unit's
    application opening, last day and exam date from today on, by date; an opening already passed is left out) and
    every university with search (English or Bangla name, short name, code) and filters (public/private, type,
    division). A university's page is a route inside the tab.
  - `GET /api/v1/guide` is public: the app sends it without the bearer token, so it works signed out and in the
    demo. The body is stored exactly as served in `catalog_cache` (`guide`, `guide:etag`) and revalidated with
    `If-None-Match`; offline or a portal's page → the stored copy, with the date it was downloaded.
  - Parsing follows "ignore what you don't know": an optional section that doesn't parse (a pin outside Bangladesh,
    a window that ends before it opens, no source) is left out and the page says "Not yet collected"; a university
    without a name, profile or source is skipped. `short_name` and `admission_test` may be absent (F075's schema).
    Only http(s) links are opened.
  - Links (website, Wikipedia, circular, sources, helplines, "Open in Maps") go through a small `studyroom/links`
    method channel in MainActivity.kt and AppDelegate.swift instead of a package (Rule G6): `ACTION_VIEW` for web and
    `geo:`, `ACTION_DIAL` for `tel:` (never a call by itself), `ACTION_SENDTO` for `mailto:`; iOS opens Apple Maps.
    When nothing can open it, the screen says so and copies the link (for "Open in Maps": the address and the pin).
  - Failures: "no internet" only when course-service can't be reached and nothing is stored; a 404 or a body that
    isn't the guide says "can't load it right now" instead. The guide's `district` is English only, so the Bangla
    page shows the division alone (a data limitation until the guide has a Bangla district).


**D-057 (2026-12-25) The guide's admin panel: Campus365 admins on an allowlist edit whole documents, validated like
the files, with every save recorded (F077, Q-32).**
  - Who: the Campus365 uids in `GUIDE_ADMIN_UIDS` (outside git; empty means nobody). Campus365 owns identity: the
    panel's sign-in passes the email and password to Campus365's login once (never stored or logged) and hands the
    Campus365 token back to the page, which keeps it in `sessionStorage` (gone when the tab closes) and sends it as a
    bearer token; every admin route checks it through `/auth/me`, like the app's routes, then the allowlist. A valid
    account that isn't on the list is signed out again and refused (403 `not_guide_admin`).
  - The page is served by course-service at `/admin/guide`: three static files (HTML, CSS, plain JavaScript, no build
    step and no third-party code) under a strict Content-Security-Policy (`default-src 'none'`, scripts and calls from
    the same origin only, no framing); every text from the server is put on the page as text, never HTML. English only:
    it is a staff tool; every fact a student reads is still entered in English and Bangla.
  - What a save is: the whole document, checked by the same `parse_document` as the content files (schema, sources,
    no nulls, dates), so the app can never get a document the files could not hold. Each save names the version it
    started from (the content hash): a save from an old version is refused (409 `edit_conflict`), never merged; the
    page then shows the admin's edits as JSON to copy, and reloads. A save that changes nothing records nothing.
  - Record: `guide_change` (migration `0006`) keeps every save (who, when, the hashes before and after, the whole
    document after), never updated or deleted; `guide_university.edited_by`/`edited_at` mark the last panel save.
  - Files and panel together: `python -m app.importer guide` leaves a university last saved in the panel as it is
    (reported as "kept"), so a content-file load never silently undoes an admin's edit; `--replace-panel-edits` makes
    the files win again (and drops universities only the panel added). The app sees a save on its next refresh: the
    `/guide` ETag comes from the content hashes.
  - No delete: universities are added and edited, not removed, from the panel (a removal goes through the files).
  - Review round 1: the panel's queries live in the repo (row lock `FOR UPDATE`, insert, change record, history),
    the admin check in `deps.py`; a required choice starts empty ("choose"), so a new university or section never
    gets a value nobody picked; a number or date the browser can't read refuses the save instead of dropping the fact;
    a Campus365 session is logged out again when `me` fails after login; sign-out evicts the token from the identity
    cache at once; every 500 is `no-store` too. No sign-in throttle of our own (Q-38). A guide admin's uid stays in
    the history after `DELETE /me` (F060): the audit trail of a public document, recorded in Data_Model.

**D-058 (2026-12-25) The human's answers to the open questions: what P1 still builds.**
  - Asked one at a time with options on 2026-12-25; recorded in docs/Open_Questions.md (ANSWERED).
  - Q-37 → F075 ships with what is sourced; the tests whose sites couldn't be read show "not yet collected" and are
    filled through the admin panel (F077).
  - Q-23 → F050 ranked mocks use **ranked-only papers**, listed in a file in `content/` (reviewed in git like the
    grading rules): never in practice, answers on the server until the student submits. A late upload (offline phone)
    is graded, and ranked if the phone shows it was handed in on time, within an upload grace window (24 h default).
  - Q-07 → F061 question reports are stored by course-service and listed on an admin page; a key fix still goes
    through the importer (Rule A1).
  - Q-31 → F062 is Sentry, crash reports only, no analytics, off until the student says yes on first launch; the DSN
    comes from the human outside git (empty: nothing sent).
  - Q-14 → a bonus question with no key counts as bonus only (new F078); Q-25 → a withdrawn set is hidden, old
    reviews still open (new F079); Q-10 → application id `app.campus365.admissionaid` (new F080).
  - Deferred (blocked as "deferred", not built in P1): F055 XP sync (Q-02), F064 social sign-in (Q-05), F058 pricing
    (Q-03: free for now), F056 doubts (Q-08), F057 CampusMate (Q-09). F066's dependencies no longer include F055 and
    F058 (the human's approval), so the Android release waits only on F052, F060 and F062.
  - `feature.py` has no add command: F078-F080 and the F066 dependency change were made in `feature_list.json` by hand
    with the human's approval (no state set to passing).

**D-059 (2026-12-25) Question reports (F061, FR-5.5, Q-07): stored by course-service, closed by staff.**
  - `POST /api/v1/reports {note_code, release, question_id, reason, note?}` stores one report in `question_report`
    against the release the student reviewed (404 `question_not_found` when that release has no such question). One
    open report per learner and question (partial unique index, one `INSERT … ON CONFLICT` statement): a repeat
    replaces its reason and note and answers 200; a new one 201. No client id: the request is safe to repeat as it is.
  - Reasons: `wrong_answer`, `wrong_question`, `typo`, `image`, `other`; the note is optional, trimmed, ≤ 500
    characters. The note, uid, username and token are never logged.
  - Staff = the guide admin list (`GUIDE_ADMIN_UIDS`, Q-39 ASSUMED), on the same page `/admin/guide` ("Question
    reports"): newest first, open by default, with how many open reports the question has; never who reported. "Mark
    done" records who and when (a second time changes nothing); a student can then report it again. Closing a report
    changes no question: a fix still comes only from the importer (Rule A1). The page heading is now "Admission Aid
    admin".
  - Deleting my course data (F060) deletes my reports (FK cascade on `learner`).
  - The app: "Report this question" under every reviewed question; signed in only (the demo says to sign in); a sheet
    with the five reasons (one required) and an optional note, Send pinned above the keyboard; sent at once, never
    queued: offline or refused is said in the sheet, which keeps what was written. A refused token is refreshed once
    (Rule I4). After a report the button reads "Reported. Report again" for the rest of the app run.
  - Review round 1: the note limit is 500 **code points** on both sides (the app's field counts them, with its own
    counter, and cuts a paste at a whole character), because Flutter's `maxLength` counts characters and a Bangla
    conjunct is one character but several code points: a long Bangla note would otherwise be refused every time.
    A learner row deleted by `DELETE /api/v1/me` between `ensure_learner` and the insert is tried once more, then
    503 (never 500). The release must be of the report's set (composite FK). A replaced report gets a new
    `updated_at` and comes back to the top of the staff list. "Reported" is forgotten when the session changes
    (Rule B6). The staff view is driven in a test (`tests/modules/reports/reports_view.js`).

**D-060 (2026-12-25) Ranked mocks (F050, FR-4.8, Q-23): ranked-only papers, started and marked on course-service.**
  - Which papers: the list in `content/ranked/ranked_sets.json` (`sets`, `grace_hours`), reviewed through git and copied
    to `apps/backend/app/domain/ranked_sets.json` by `scripts/sync_assets.py` (a demo paper is refused: it ships in the
    app with its answers). The list starts empty (the human's choice): no paper leaves practice until one is added. A
    malformed list stops start-up, never "nothing ranked".
  - A ranked-only paper is never a mock, practice or drill: `POST /attempts` refuses it (409 `ranked_only`) and the
    app leaves it out of practice and drills. `GET /sets/{nc}/bundle` serves it with every answer, explanation and
    bonus reason null (`answers_withheld: true`, ETag `"W-…`) until that learner has handed it in.
  - Once per learner: `POST /ranked/{nc}/start` creates `ranked_attempt` (server id, `started_at` on the server's
    clock, `ends_at`, `upload_by` = end + 24 h); a repeat before the hand-in returns the same one (the timer never
    restarts); after it, 409 `ranked_already_taken`.
  - The phone times it from the server's start (the clock offset measured at start, stored as
    `exam_sessions.clock_offset_ms`), never grades it, and queues the hand-in (`submitted_at` on the server's clock)
    for `POST /ranked/{nc}/submit`, so a phone offline at the end still hands in. The server grades it through the same
    attempt service (mode `ranked`, a mark like a mock: progress and readiness count it), and answers with `on_time`
    and the paper with its answers, which the phone stores with the exam for review.
  - Ranked = `on_time`: handed in by the end + 1 minute (the phone's message can take a moment) and received by
    `upload_by` (Q-23: a late upload is graded, not ranked). The stored hand-in time is kept between the start and
    `upload_by`, so a retry of the same body is the same attempt.
  - Q-40 (ASSUMED): deleting my course data deletes my ranked attempt too, so it could be taken again.
  - Review round 1 (FAIL, fixed):
    - A paper and its language twin are one ranked mock (`app/modules/ranked/policy.py`): either is ranked when
      either is listed; both are withheld, never mocks or practice; started once, in either language (409 otherwise).
      Two starts of one learner run one by one (the learner row is locked). `sync_assets.py` refuses a demo paper's twin.
    - Graded on a release corrected meanwhile (F052), the result and the released paper are that release's; the phone
      stores that release with the exam (it used to refuse the answer for good).
    - The released paper is read without the visibility filter: a set hidden before the hand-in still releases its paper.
    - The stored hand-in is never after its receipt; a retry keeps the first one.
    - Q-41 (ASSUMED): `on_time` trusts the phone's hand-in time within the grace window (Q-23's choice). Any client
      can claim an on-time hand-in up to 24 h late; with a second account, after seeing the answers. Visible to the
      human before the leaderboard (F065).
    - Listing a paper hides nothing already served: list it before its first import (in `ranked_sets.json`'s note).
    - `DELETE /me` between the grading and its read-back: the phone's retry gets 404 and stays queued (rare; the data
      is deleted on purpose).
    - Round 2 PASS. Left as it is: two identical first hand-ins at the same moment, each claiming a time after its
      receipt, are clamped to two receipts, so the second gets 409; the phone sends one at a time and its retry then
      matches the stored one (after the long wait).

**D-061 (2026-12-25) Crash reports (F062, FR-18, NFR-S3, Q-31): Sentry, crash reports only, consent first.**
- Package `sentry_flutter` 10.10.0. Your answer to Q-31 ("Sentry, crashes only") was taken as the dependency approval (Rule G6).
- The DSN is the build define `SENTRY_DSN`; the release workflow reads the repository secret `SENTRY_DSN`. Without
  one, nothing is sent and the student is never asked.
- Consent: a card on Course home, "Help us fix crashes?" (Send reports / No thanks), shown from the first launch until
  answered; Settings → Crash reports changes it. The answer is the drift preference `crashReports` (`on`/`off`), a
  setting of this phone kept at sign-out. Sentry starts only after a yes (at that launch and every later one) and is
  closed on a no. A card, not a pop-up over the first screen: it never blocks signing in or an exam (Q-42).
- What is sent: every event is rebuilt by `core/analytics/crash_scrub.dart` from a short list: the error's type and
  scrubbed message, stack frames (code locations only, no source lines or variables), how it was caught, release,
  environment, OS name and version, app name, version and build, runtimes. Never: the user, breadcrumbs, tags, extra,
  the request, the device's name or id, route names, culture or timezone. Messages lose emails, tokens and JWTs,
  `Bearer`/`token=` values, URL queries, ids of 24+ characters with a digit, and numbers of 7+ digits (Latin or
  Bangla), and are cut to 500 characters.
- Off in the SDK: sendDefaultPii, breadcrumbs (max 0, beforeBreadcrumb drops all), sessions, performance traces
  (beforeSendTransaction drops all), logs, metrics and feedback (their before-send hooks drop all), screenshots, view
  hierarchy, threads, client reports, the packages list, scope sync to native.
- The native Android SDK is started: on a phone it is what delivers the reports. The Dart SDK writes each report,
  already scrubbed, and hands it to the native SDK, which only forwards it. Its own collectors are off: the Java
  crash handler and ANR (options), and the NDK, app-hang and historical-ANR collectors plus send-default-pii
  (AndroidManifest.xml meta-data). A crash inside Android code (a plugin) is therefore not reported. That trade is
  deliberate (NFR-S3 "never").
  - The SDK itself turns on native logs and metrics (`sentry_native_java_init.dart`). Nothing in the app calls them.
    Adding a native logging integration (logcat, Timber) or the shake-to-feedback form (off in the manifest) needs a
    review first, since those would skip the Dart scrubber.
  - The first build had the native SDK off. The reviewer found this sent nothing on a phone: with no native SDK
    running, the report was handed to it and dropped.
- Start and stop run one after the other and end at the latest wish. A no while Sentry is starting closes it once
  started; a yes taken back before it ran never starts it.
- Scrubbed from messages: emails (also with a Bangla local part); JWTs; values after `Bearer`, `token`, `password`,
  `secret`, `api_key`, `session`, `cookie`, `otp` and the like (with `:` or `=`); URL queries; ids of 24+ characters
  with a digit; numbers of 7+ digits (spaces, dots or dashes between). Kept: short numbers with no key word before
  them (a 6-digit code, a small id), since they can't be told apart from a line number.
- Device check: `apps/mobile/tool/crash_probe.dart` runs the real reporter on Android and sends to
  `scripts/crash_probe_listener.py` on the build machine. The emulator is used because the phone's tunnel can't reach
  this computer. The check: nothing before a yes or after a no; reports arrive, scrubbed, as `event` items only.
- Backend: no crash service. F062's feature entry says mobile+backend, but Q-31 asked what the app should use;
  course-service's logs already carry no personal data (Rule B2).
- Tests: `test/core/analytics`. The real SDK runs with a capturing transport and a planted user, tag, breadcrumb,
  log, feedback, transaction and an email/token message: only the scrubbed `event` leaves. With the scrubber removed
  the test fails. Reporter race tests use an injected init/close.

**D-062 (2026-12-25) Bonus questions without an answer key count as bonus only (F078, Q-14).** The human's answer to Q-14.
- Rule: a bonus question with no answer key (not held) gives +1 to everyone. Its outcome is `bonus`; it is counted
  only in `bonus`, never in right, wrong or blank, overall or per subject. It still counts in `scored_total` and its
  subject's mark. A bonus question with a key is unchanged (+1, counted by the student's choice and in `bonus`).
  Held still wins.
- Where the rule lives: `rules.json` gets `bonus_without_key: "bonus_only"`; both engines refuse any other value.
  Golden cases G13-G15 were added. G13 and G14 fail under the old rule, which counted a pick as wrong and a blank as
  blank. `scripts/check_grading.py` implements the same rule and the new count identity:
  right + wrong + blank + held + bonus-only == questions.
- Shown: the result's Bonus tile and the review's "Bonus" chip were already there. The review's Wrong and Not answered
  filters now leave these questions out.
- Kept out of practice, drill and mistakes (already, by `drillable`). Kept out of coverage: course-service's query
  drops them from the denominator. The phone subtracts the new listing field `bonus_only_count` (an older stored
  listing without it counts none).
- Stored attempts are not re-graded because of this rule (only when a correction re-grades one anyway, F052, are
  all its outcome rows rewritten). The mark is the same under both rules (+1 either way); only the stored outcome of
  such a question (`wrong`/`blank`) and the counts of attempts submitted before this change differ. Re-grading stored
  attempts needs the human's yes (grading-rules skill), and nothing a student sees as a mark changes.
- Exam-content review: FAIL on one point, fixed. The phone's covered set still counted a question the current release
  made bonus only, while course-service did not; it now leaves it out too, with a test that fails without the fix.
  Also done:
  - A correction re-grade (F052) now writes every outcome the new grading changed, not only the corrected question's,
    so an old attempt's rows agree with its re-graded counts. A test covers it.
  - The coverage doc comment now says non-held, non-bonus-only.
- Left as it is (cosmetic): a subject made only of bonus-only questions shows its mark with 0 right, 0 wrong and 0
  not answered on the result's by-subject row; the Bonus tile above counts it.

**D-063 (2026-12-25) Withdrawn sets are hidden by the daily sync, not deleted (F079, Q-25).** The human's answer to
Q-25: hide a set the question bank withdraws, keep old results and reviews.
- `import --all` (and so the daily sync) ends by giving every stored PUBLISHED set that the catalogue no longer
  publishes the catalogue's status, or `WITHDRAWN` when it is gone from it. The reads already show only PUBLISHED
  sets (D-024), so this one status change hides it from course lists, set details, the current bundle and so
  practice and drill pools. Nothing is deleted; a set published again becomes PUBLISHED again on its next import.
- Results and reviews: attempts, their stored marks and the phone's stored copy of the paper are untouched. The
  bundle route still serves a stored `?release=` of a withdrawn set to a learner who has an attempt on it (the
  phone's correction fetch; its review reads the phone's own stored copy), and to nobody else. A ranked-only set
  keeps its answers withheld on that path until the ranked hand-in.
- Not withdrawn: a set whose catalogue entry the parser rejects (its status is unknown) and one whose page fails
  this run. Refused: more than half of the stored PUBLISHED sets and more than 5 in one run (a truncated catalogue
  would otherwise empty the app overnight); the run exits 1 and the report says so; `--allow-mass-withdrawal` is
  the explicit override (never set by the daily sync). A dry run reads no database, so it can't list withdrawals.
- Also left alone: every set, when an invalid catalogue entry has no readable note code (it could be any of them).
  A database error while withdrawing is reported like a refusal (exit 1); the imported sets stay committed.
- Known edge: `import --all --catalog-file OLD.json` withdraws the sets published after that file; the mass guard
  limits it and the next sync from the live catalogue publishes them again.

**D-064 (2026-12-25) The application id is `app.campus365.admissionaid` (F080, Q-10).** The human's answer to Q-10,
done before any store upload (the id can never change after it).
- Android `applicationId` and `namespace`, the Kotlin package of `MainActivity` (moved to
  `kotlin/app/campus365/admissionaid/`), and the iOS bundle id (`…admissionaid`, tests `…admissionaid.RunnerTests`).
  The method channels follow the new name: `admissionaid/boot_clock` (Android) and `admissionaid/links` (Android and
  iOS, `AppDelegate.swift`), matched with Dart by the brand test.
- Unchanged, not user-visible: the Dart package `studyroom_course`, the bundle and rules schema names
  (`studyroom.bundle/1`, `studyroom.grading/1`) and the importer's User-Agent.
- To Android this is a new app: a phone with the old `app.campus365.studyroom.course` build keeps it next to the new
  one, with its own data (attempts not yet synced stay in the old app). Nobody outside the demo has the old id.
- The release workflow now names the APK `admission-aid-<sha>.apk`.

**D-065 (2026-12-25) course-service runs 4 uvicorn workers; NFR-P1 is measured with `tools/load_test.py` (F065).**
- The tool: `apps/backend/tools/load_test.py` (httpx, already a dependency: no locust, no downloaded `hey`). It
  starts a local stand-in for Campus365 `GET /auth/me` (synthetic UUID learners, no real account or token) and
  course-service (log level INFO, as compose runs it) against a throwaway `*_load` database copy; erases each of
  the 50 learners (DELETE /me), seeds 20 mocks each over the 11 papers of the course with the most papers, ANALYZEs,
  then runs 30 s of reads and 30 s of attempt uploads with no pause between requests (the strictest reading of "50
  concurrent users"). The reads are every list/detail read the app makes (not the
  sign-in handshake `GET /me`): course list and detail, my progress, my attempts and
  one attempt, my corrections, a bundle, the university list, one university and the whole guide. The client runs
  in 5 processes, because one process saturated before the server did. Each endpoint must meet its p95 (nearest
  rank), not only the pooled number.
- Not measured: ranked submit, because no paper is ranked-only yet (Q-23: the list starts empty); its marking is
  the attempt upload's code. Campus365 latency is not in the numbers either: the local stand-in answers at once,
  and a real `/auth/me` adds its time to each cache miss (once per token per worker per 60 s).
- Result: one worker (the image until now) is CPU-bound and misses both targets on every endpoint (reads p95
  444-480 ms, submit 1,571 ms). Four workers meet both (worst read p95 257 ms, `/me/progress`; submit 429 ms;
  0 failures). So the
  Dockerfile sets `WEB_CONCURRENCY=4`. Each worker has its own DB pool (up to 15 connections, 60 in all, plus the
  catalog-sync container's; Postgres allows 97 for users), so a second app instance or an overlapping deploy needs
  smaller pools or a bigger `max_connections`. Each worker also has its own Campus365 identity cache: a learner's
  token can cost up to 4 `/auth/me` calls and learner upserts per 60 s instead of 1, and Campus365 throttling (429)
  reaches learners as 503 `identity_unavailable`, so watch that once deployed.
- Because the cache is per worker, an admin sign-out that evicts the token in one worker would leave it cached in
  the others for up to 60 s. The admin panel's routes therefore check the token with Campus365 on every request
  (`current_learner_checked_now`); learner routes keep the 60 s cache as before. The admin check still stores the
  identity it got (learner routes may use it). Trade-off: the admin panel answers 503 whenever Campus365 is slow or
  down, even for a token another request has just checked.
- Found on the way: without fresh planner statistics (a table that just grew from almost nothing), the coverage
  query of `/me/progress` plans from the questions to every learner's answers (p95 above 1 s); with statistics it
  starts from the learner's attempts. Autovacuum keeps them in a running service, so the test ANALYZEs after
  seeding; a freshly restored or bulk-loaded database should be ANALYZEd too.

**D-066 (2026-12-25) course-service is deployed with Dokploy at https://api-studyroom.salmandev.io.** At the human's
request, course-service runs on their Dokploy VPS as one compose service (`infra/deploy/docker-compose.yml`): its own
Postgres 16, course-service (runs `alembic upgrade head` before uvicorn, so a deploy always migrates first) and the
importer (guide, `import --all`, then the daily sync, F051). It is a compose stack rather than a Dokploy application
plus a Dokploy database so the whole service, migrations and importer included, is described in git and runs the same
locally. A separate Dockerfile (`infra/deploy/Dockerfile`, repo-root context) carries `alembic/` and `content/`; the dev
image stays app-only (D-026). The release APK now points at it by default (`COURSE_API_BASE`, release-apk.yml); debug
runs keep `http://localhost:8100`. Secrets (the database password) are set only in Dokploy, never in git.

**D-067 (2026-12-25) Release builds sign with an upload key from outside git, else with the debug key (F066).**
`android/app/build.gradle.kts` reads the upload key from `android/key.properties` (gitignored) or from four
environment variables (CI), one source only (the file when it exists). With nothing configured (no file, the
variables unset or empty, as GitHub gives an unset secret), a release build is signed with the debug key as before,
so the GitHub "latest" demo APK keeps building with no secret and keeps installing over earlier builds. Configured
but incomplete, or a missing store file, fails the build naming what is missing (never a value): a half-set key must
never produce a debug-signed "release". Checked on 2026-12-25 with `signingReport` and two release builds: nothing set
and all-empty give `CN=Android Debug`; a missing password or store file fails with the names; a throwaway test key
(deleted afterwards) gives that key's certificate. Google Play App Signing is assumed: the key here is the upload key, which Google can reset; the
app signing key stays with Google. CI does not sign with the upload key yet (it would need repository secrets).

**D-068 (2026-12-25) The admin console is a React app in `apps/admin`, served by nginx at
https://admissionaid.salmandev.io.** At the human's request (a full admin panel and API docs, F081-F087) and their
choice of stack: React 19.3.1, react-router 8.5.5, Vite 8.4.6, TypeScript 5.9.3, Vitest 5.1.2 with Testing Library and
jsdom, ESLint 10 + typescript-eslint 8.77, Prettier 3.10, openapi-typescript 7.13.0 (the API types are generated from
`packages/api-contract/openapi.json` and `verify.sh` fails when they drift), fonts self-hosted with @fontsource
(Plus Jakarta Sans, Hind Siliguri). Exact versions, lockfile committed. TypeScript stays on 5.9 because
typescript-eslint and openapi-typescript don't support 6/7 yet. The image (`infra/deploy/admin.Dockerfile`, node
24.24.0-alpine3.25 to build, nginx 1.30.9-alpine to serve) is a fourth service in the deployed compose; nginx forwards
`/api/` to course-service, so the console has one origin, needs no CORS and sends no cookies; strict CSP
(`'self'` only, no inline code). Sign-in reuses the guide panel's Campus365 flow (`POST /api/v1/admin/session`):
console admins are the new `ADMIN_UIDS` only (least privilege: they may also edit the guide, but a guide editor
in `GUIDE_ADMIN_UIDS` doesn't get the console, which will hold student data from F085); a refused account is
signed out again and
shown its own uid (403 `not_admin`, `details.uid`) so it can be added; the token lives in the tab's sessionStorage
only. Nobody is an admin until an id is added in the Dokploy environment: the agent never types the human's real
Campus365 password, so the human signs in once and hands over the uid shown. The console is English-only: it is a
staff tool (the app's EN+BN rule covers the student app); Bangla content shows in Hind Siliguri. The old
`/admin/guide` page stays until F086 replaces it.

**D-069 (2026-12-25) The console's University guide section edits the guide (F086); the `/admin/guide` page stays
for now.** The console edits the guide with the F077 routes (`/api/v1/admin/guide/...`), unchanged except that the
list rows gain `category`, `division`, `unit_count` and `oldest_check` for filters. The form is built from a
description of `document.py` like the old page's, with the same promises, now tested in Vitest: every one of the 170
committed documents (and the backend's TU and QZ fixtures) comes out of the save unchanged, keys the form doesn't know
are kept, an empty fact is left out (never null or ""), a number or date it can't read refuses the save, an unticked
section isn't sent, a required choice starts on "(choose)", and a conflicting save shows the edits as JSON before
reloading. The old page is not removed: that would delete its tests, which Rule G2 leaves to the human, and it is the
only page for an account that is only in `GUIDE_ADMIN_UIDS` (the console signs in `ADMIN_UIDS` only, D-068). Q-43 asks
the human whether to remove it.

**D-070 (2026-12-25) The API docs are the console's public `/docs` page, built from the committed contract, with a
reads-only try-it (F087).** The page bundles `packages/api-contract/openapi.json` at build time (the admin image
already copies it), so the docs match the code that `verify.sh contract` generated them from, and a Vitest test
fails if any operation of the file is missing from the page. It loads lazily (its own ~230 kB chunk), so the rest of
the console doesn't download the contract. Descriptions are shown as text (backticks as code), never as HTML. The
try-it sends GET only: a docs page must not be able to change or delete data (`DELETE /api/v1/me` with an admin's
token would delete the admin's own course data). Public reads go without a token; admin and staff reads go with the
signed-in admin's session (the token is never shown); student routes aren't sent, because the session is the admin's
own Campus365 token and would act as the admin's own student account. Every operation shows a curl line with
`$TOKEN` instead. Who may call each operation comes from its security and path: no security is public (the two
`POST .../session` routes are labelled as sign-ins, with the Campus365 account in the body); `DELETE .../session`
accepts any Campus365 bearer and ends it; under `/api/v1/admin/` the `admin` tag is console admins and the others are
guide/report staff; everything else is a student's bearer. ASSUMED as Q-44.

**D-071 (2026-12-26) Import now runs the daily sync's `--all` inside course-service, one import at a time by a
database lock (F088).** The human asked for an Import now button on the console. It does exactly what the daily
sync does (every PUBLISHED set, withdrawals included, never `--allow-mass-withdrawal`), so there is one import path
and one report format. It runs in a thread of course-service with its own event loop and engine, because the
importer's fetcher is blocking (one request at a time, a 1 s delay, D-046) and must not hold up the API; the request
answers as soon as the run's row is stored (201 with the run), and the console page re-reads the run every 4 s until
it finishes. Overlapping runs would fight over the same releases, so every real import, CLI and console alike, takes
a PostgreSQL session advisory lock on its own connection: no lock table, nothing to clean up, and a process that dies
frees it. That also makes "unfinished" decidable: whoever holds the lock knows any unfinished run is dead and closes
it as `Interrupted`. Who started a run is stored as the Campus365 uid and username of the console admin (staff names,
not students'); runs from the CLI or the sync have none. Not built: cancelling a run, Import now for single sets or
demo sets only, a confirmation dialog (Q-45 ASSUMED). The existing `test_content.py` expectation that
`/admin/import-runs` has GET only was changed to GET and POST: the route is new by design.

**D-072 (2026-12-26) The import log is the run's stored report, shown as the importer prints it (F089).** The human
asked for a detailed log of every import in the console. The run's `report` already stores, per set, every line the
command line prints (`_print_run`): outcome, counts, maths fallbacks, HTML removed, re-grade notes, ERROR/WHY/FIX.
So the console rebuilds the log from it rather than storing a second copy of stdout: one source, no new column, the
runs before F089 get a log too, and the filters (a set, problems only) work on structured data. Not kept: the
command line's own header lines (catalogue counts, the dry-run banner), which say nothing about a set, and the
bundle file path (`-> content/bundles/...`, only for `import --demo --write-bundles` from a checkout). A paper's
history is a containment query on `report->'sets'` and `report->'withdrawn'` (jsonb `@>`), newest first; with a
few hundred runs a year it needs no index yet. "Problems" are: not imported, maths left as MathML, HTML removed,
attempts not re-graded or failed, and a refused withdrawal (shown whatever the filter); a paper the bank withdrew is
not one. A code the history route can't take (a rejected catalogue entry's odd key) is shown without a link. The report holds question ids and content and release names, never a student's
data; the console admin who pressed Import now is shown by username only. ASSUMED as Q-46.

**D-073 (2026-12-26) Redesign 2.0 from the Admission Aid UI/UX concept (F090-F100).** The human approved the design canvas
https://claude.ai/artifact/JuqegH6P7uhPcXeuykmSSx, drawn from `Campus365_Admission_Aid_UIUX.pdf` in the Campus365 look
(indigo to violet, Plus Jakarta Sans + Hind Siliguri, the five-tab pill bar). Assumptions shown on the canvas and kept
unless the human changes them: the greeting uses the Campus365 username (no names stored, Rule B2); options are A/B/C/D
in the English version and ক খ গ ঘ in the Bangla one; universities show initials, not crests (crests need each
university's permission); the fifth tab is labelled "Unis". Every number on a screen comes from data the app already
has; a tile with no data source is left out rather than invented. Behaviour, marks and answer keys don't change.

**D-074 (2026-12-26) Redesign 2.0's first screens keep their behaviour; the introduction is once per phone (F091).**
The introduction (three steps, Skip, Next / Get started) shows once per phone, before the target: before sign-in on a
fresh install, or before the picker for a student signed in without one. A phone that already has a target (set up
before F091) counts as seen and saves it, so an update never shows it at the next sign-out; an unreadable store counts
as seen, so it can't trap anyone. The `onboardingSeen` preference holds only `yes` and survives sign-out (a setting of
the phone, not the student's). Departures from the approved canvas, by "behaviour unchanged" and D-073: the target
picker keeps its three steps (university, unit, version) instead of the canvas's one page with a language toggle and
Continue; its "change it any time in Settings" hint shows on first run only. Sign in keeps the D-045 form and adds the
canvas's privacy line; "Welcome back" (wrong for a first sign-in), "Forgot password?" and "Create an account" are left
out until the Campus365 web page URLs are known (FR-1.6, Q-47), and "your progress follows you to every phone" is
left out because progress is kept on this phone (`settingsDisclaimer`). The introduction's pictures are icons, not
the canvas's sample paper and timer numbers.

**D-075 (2026-12-26) Redesign 2.0 Course home shows only what the phone already counts (F092).** The greeting adds
the Campus365 username when signed in ("Good evening, name"; the demo has none) and the heading stays "Course home",
so the screen's title doesn't change. The stat tiles are the streak (days, F059; a streak the phone can't read is no
streak, so it shows 0, as the streak card does), the answers given in this course (right + wrong over every mock and
drill, as Progress counts them: the same question answered in two mocks counts twice) and the mocks handed in in this
course (a result stored or not); they appear once there is something to count, so a new student sees the first step,
not a row of zeros. As many tiles sit side by side as show every word whole (measured, so a 360 dp phone with large
text or Bangla gets two or one a row); the Bangla streak label is the short "টানা দিন" so it fits whole at text 2.0.
The canvas's "Saved" tile has no data (the app has no saved questions), so "Mocks taken" stands in its place; D-073
says such a tile is left out, so this replacement is for the human to confirm at the demo. "See why" (with an estimate only) opens Progress. Today's
mission is Q-48 (ASSUMED). The quick links are the weakest subject (FR-7.3's rule: 10 answers) to practise and the
next admission date in the guide, the target's university first. Continue stays right under the hero, above the
tiles (the canvas puts it lower): the next thing to do is never scrolled away; the streak card (F059) stays as it was
below it.

**D-076 (2026-12-26) Redesign 2.0 Past papers and paper details (F093).** A Past papers row now opens the paper's
details (`/papers/:noteCode`), whose "Start timed exam" opens the start sheet as before (its rules, then the timer), so
the rules are still read before every mock; Course home's next step still opens the start sheet directly. The details
read the paper from the bundle the exam will run, as the start sheet does (downloaded now if needed): questions,
minutes, the questions scored (all but those held for review), the mark per wrong answer, and the subjects with their
counts. Best and last are the stored percents of this paper's mocks on this phone (the last opens its result), with
how many were handed in; before the first, it says so. Nothing invented: the canvas's "Marks" tile became "Scored"
(the scored count, from the bundle). The canvas's "Saved" is called **Bookmark** in the app: "Saved on this phone"
already means downloaded (FR-3.5, BN "এই ফোনে সংরক্ষিত"), and two meanings of "saved" on one card would mislead.
Bookmarks are a drift preference, private, wiped at sign-out. "Practise without a timer" runs the paper's drillable
questions (not held, not a bonus question, with an answer: Exam_Engine_Spec §7) in the paper's order as a drill (one at a time,
answer and explanation after each; answers stored and sent as drill answers, so they count for coverage, the streak
and today's mission); a ranked paper has no Practise (its answers stay on course-service, F050), nor does a paper whose
timed mock is running (its answers could be looked up mid-exam); the summary's button goes back to the paper. The list keeps every
fact it showed (FR-3.1/3.2) and adds search (year, set label, version, in either language and either digits), an All
chip, one chip per decade that has papers, a Bookmarks chip, the sort (newest / oldest first, course-service's order
or its reverse), a "Showing n of m" live region, In progress (this paper's mock is running) / Done (handed in at least
once) badges, and the year block (decoration, hidden from screen readers, drawn at a fixed size so the card's words
get the room as text grows, and left out at text scale 1.6 and above). The canvas
showed no "All" chip and began on a decade; the app begins on All so a search never hides a paper behind a chip.
Search, filter and sort are kept while the screen is open (also while the list is read again: a paper downloaded, a
mock started or handed in, pull to refresh), not stored.

**D-077 (2026-12-26) Redesign 2.0 exam and answer sheet (F094).** The exam drops its app bar for a header: Leave (a
square button), the time-left pill and a gradient Submit (48 dp, shorter than a pill button so the question keeps its
room), over the answered bar with "n / m" beside it (TalkBack hears "n of m answered"; at text scale 1.5 and above the
bar is left out and the words go under the question's number, as before). The subject chip, the number and the flag
pill share a line and wrap when they don't fit (the Bangla flag label is long). The chosen option card lifts to 1.015 on
a spring (at once under Reduce Motion). "Clear my answer" appears under the options once a question is answered: it
calls a new `ExamController.clear`, which leaves the question blank and never chooses it again (a tap on the chosen
option still clears too; the grading and the saved row are the same as before). The answer sheet moves from the app
bar to the bottom row, between Previous and Next. The Demo badge (FR-1.2), which the app bar used to carry, sits
beside the answered bar (in the header at large text) and in the sheet's header. The design's blinking colon in the
timer is left out: a mark that flickers every second during a timed exam pulls the eye from the question.
The answer sheet shows the time left, three count tiles (answered, flagged, not answered: all from the running exam;
they stack when a label's longest word wouldn't fit a third of the width), subject tabs on a grey track, a grid of cells (answered filled, blank outlined, flagged with an amber dot, the
exam's question ringed and selected for TalkBack, each still showing the chosen letter as printed on the paper), a
legend, a note on the blanks ("A blank answer loses no marks": blank_mark is 0 in the grading rules) and Submit exam,
which returns to the exam and asks there, as its Submit does. The canvas showed four tabs and no All; the sheet keeps
All subjects first. Review 1 (contrast): the canvas's white on indigo becomes the theme's onPrimary (white in light,
dark ink in dark, where white on the lighter indigo is 2.98:1), and the header's Submit uses the hero gradient (white
on the accent gradient falls under 4.5:1 towards its fuchsia end). The grid's columns are as wide as the paper's
highest number needs at the student's text size ("120" at 2.0 stays on one line). The sentence on blanks is tied to
the grading rules by a test. Phone check (2026-12-26): on a 392 dp phone at text 1.0 "Previous" broke mid-word
in a full-width pill, so the bottom row's pills use a smaller side padding and Previous turns into a round arrow (with
its tooltip) whenever the word, measured at the student's text size, wouldn't fit its half, and always above text 1.5;
at text 2.0 in Bangla the subject tabs wrapped onto three rows with the words stuck to the top, so the tabs are one row
that scrolls sideways, each word centred in a 48 dp tab, and a tapped tab cut off at either edge scrolls fully into
view within the row (the page doesn't move). Tests measure in the test font, not the phone's, so they pin which way
Previous goes at chosen widths rather than copy the phone's.

**D-078 (2026-12-26) Redesign 2.0 result and review (F095).** The result's mark sits in a ring on a full-width gradient
(rounded at its foot, with the close button, the title and the Demo badge on it); the ring fills to the reported percent
once, and grows with the student's text size so the mark always fits inside it (on a screen too narrow for that, the
mark goes under the ring). The percent is read as a number only to draw the ring; every shown mark is the reported text.
Under the ring: the paper, the questions counted, the change since last time and the sync status, as before. One card
over the hero's foot holds right, wrong, not answered, under review (kept, even at 0: FR-5.1 names it), bonus (when any)
and the time taken (worded "Time taken" on the tile too: straight after the countdown, "Time" read as time left), as
many to a row as their longest word allows, the rows kept even. Each subject shows its name and
mark, the bar of its right answers and its counts in words (TalkBack hears the old line). Review answers and Back home
sit side by side when every word fits its half. "New personal best" and the confetti show only when this mark beats
every earlier attempt of the same paper (any release, as the comparison uses), and only once each of those has a mark
(a ranked attempt still waiting could turn out higher, and the pill must never show and then vanish): never on a first
attempt or a tie, and a later attempt never takes it away. The confetti is decoration (no taps, nothing for TalkBack) and under
Reduce Motion is shown where it lands. The review keeps its list with the filters (the canvas showed one question at a
time with Previous wrong / Next wrong, which hides how many are left on a 100-question paper); each card has the subject
chip and number at the start and the outcome at the end of one line, its options marked as before with the tags now on
their own tint (icon and words), the explanation on a violet-to-indigo tint with an edge (shared with the drill), and
Report centred. The canvas's per-question "−0.25" was left out: the grading engine doesn't report a mark per question,
and working it out in the screen would be a second place that grades (CLAUDE.md). The stem stays normal weight (bold
maths can read as a vector). "Mark" over the old hero's number is gone (the unused `resultMark` key with it). Not
changed, for the human (as in D-045): the ring fills in 1 s and the confetti falls in 1.4 s, longer than Rules E6's
300 ms; both run once when the result opens, never on an answer, and not at all under Reduce Motion. Say if they should
be shorter. Review 1: the confetti's colours moved to the palette, the white status bar icons are set only while the
hero is under them, and the hero keeps clear of side cut-outs. The phone check found two more, fixed: once the hero
scrolled away the status icons stayed white on the light page, and the cards slid under the clock. The page now sets
the bar icons for the theme, the hero's own region sets them white, and a strip the height of the status bar paints the
hero's gradient (the part still under it) or the page colour, so nothing scrolls under the clock. Review 2: the strip is read
again when the page changes size without a scroll (the hero growing, a rotation, a new text size), its gradient keeps
the hero's rounded foot, and the tests check what the system reads at the bar and what the strip draws.

**D-079 (2026-12-26) Redesign 2.0 practice hub and flash cards (F096).** Practice opens on a hub. "Recommended for you"
lists the two weakest subjects by the rule Progress already uses for the weakest subject (FR-7.3: at least 10 answers,
the lowest share right, compared exactly), only those this phone can drill, each with its share right as a number and
a bar; a tap drills 10 questions in it. The canvas's "from your last 5 mocks" and "Physics · Vectors" were not used:
the tally counts every mock and drill answer, and questions carry no topic, so the card says where its numbers come
from and names subjects only. Four tiles follow, two side by side when every word of their titles fits half the width:
Quick quiz (new: 10 questions from every subject in the drill order, never answered first; the canvas's "5 min" was
left out, a drill has no timer), Flash cards (a sheet picks the subject and the number of cards first), Mock exam
(Past papers) and Fix my mistakes (its count and "up to 20 at a time", or "nothing to fix yet"; it can't be tapped
while there is nothing, or while the count is not known). The subject drill keeps its card with the subject and number
chips under them. The old gradient hero went (the quick quiz's tile carries the gradient); the strings for the old
mistakes card's intro and button went with it. Flash cards: the title and subject at the top with the known count at
the end, the card turns over in one half turn (the front until edge-on, then the back the right way round), "Question"
and "Answer" on its own tint, two cards drawn behind it, and Again / Know it on their answer colours' tint (Again
now in the wrong colour, its swipe too). The canvas's back on the gradient was not used: the back keeps the options
with the correct one marked and the explanation, which need the card's colours. The flip takes 300 ms, not the
canvas's 640 ms: a student turns every card, so it stays within Rules E6 (the unused 640 ms token was removed). Review
1: the tiles, the recommended rows and Again / Know it give TalkBack their tap; nothing else starts while the flash
cards sheet is open; a recommended row and the quick quiz say how many questions they really have when the phone has
fewer than 10 ("Up to 3 questions from all subjects"); the disabled mistakes tile is not dimmed (its words say why);
the target icon and the flash cards tint come from colours that hold 3:1 in both themes.

**D-080 (2026-12-26) Redesign 2.0 progress and leaderboard (F097).** Progress keeps its title in the app bar and puts
the course with the study streak as a chip (F059's streak, hidden at 0) at the top. Readiness moves from the gradient
hero to a card as on the canvas: the ring draws the accent gradient over the border colour, the number in the card's
ink, the heading stays "Readiness (estimate)" and its inputs and note stay. The canvas's "↑ 4 this week" was not used:
the phone keeps no readiness history, and working one out from older attempts would need the coverage of a week ago,
which isn't stored. A new "Questions answered" card shows 7 bars, a day each or a week each (a segmented choice), the
total for the period beside it, and the chosen bar's count above it (the newest at first; a tap chooses another). Each
mock or drill counts on the local date it was handed in, with the answers the subject tally counts, so the bars agree
with Course home's total (Exam_Engine_Spec §6); weeks are the 7-day spans ending today, labelled by their first day,
not calendar weeks, so no week start is assumed. Every bar keeps 3:1 on the card (the other bars at 70% of the brand
colour, the chosen one violet to indigo, their soft tints in dark mode); TalkBack reads each bar with its dates and
count. At a large text scale the bars lie in rows with the count at the end. The subject card keeps "Accuracy by
subject" (the canvas's "Subject mastery" would claim more than the share right): name and percent on one line, the bar,
then "9 right of 12 answers". The weakest subject, the mocks and the leaderboard link stay below. The leaderboard's
period becomes the same segmented choice (the boards still swipe, and the choice follows). SegmentedChoice now stands
its segments one under the other when, side by side, a label would have to shrink below its size at text scale 1.0
(the leaderboard's three periods at 2.0 did). Review 1: seven bars side by side are about 42 dp wide on a 360 dp
phone, under the 48 dp target (Rules E4), so the columns are one target: a tap chooses the bar under the finger, and
TalkBack reads the chosen bar's days and count and moves with a swipe up or down; rows stay a button each. A label
that wouldn't fit under its bar at its own size never shrinks: day names fall back to their narrow form when the seven
stay told apart (Bangla's শ র সো ম বু বৃ শু; English's narrow letters repeat, so not there), else the bars lie in rows (the
Bangla month names do). A bar changes height over 300 ms (it moves on every period change, so not the 600 ms fill), and
a day with answers is drawn at least 4 dp tall. The leaderboard's boards no longer slide under Reduce Motion. At text
scale 2.0 its three periods stand one under the other above the board (about 165 dp on a 690 dp phone); usable, kept.


**D-081 (2026-12-26) Redesign 2.0 universities (F098).** The Universities tab keeps its title in the app bar, and its two
views become the segmented choice. The canvas's "Admission now" is named **"Admission dates" / "ভর্তির তারিখ"**: the
view lists upcoming application openings, last days to apply and exam dates, most of them not open yet, and the same
screen uses "now" for "Applications open now" (the content review found "Admission now" would tell a student a window
is open when it isn't). The view itself is unchanged (dates in order, by month). "All universities" keeps its search
and filters (All / Public / Private, Type, Division). Rows follow the canvas: the guide's short name in a tinted
square (an icon when the guide has none; no initials are made up), the name, then for the dates the unit, the kind as
a chip and the date with the days to go; for the list ownership · type · division · year founded, the unit count, and
"Applications open now" when a unit takes applications on the guide clock's today. At a large text size the square is
left out and the short name goes under the name. A university's page keeps the app bar; the gradient header holds the
square (silent to TalkBack: the app bar says the short name), the name (in the other language too when it differs,
which TalkBack skips), chips for ownership, type and year founded on a dark shade (a white tint would take the
fuchsia end of the gradient under 4.5:1), the website as a link, and right under the header the profile's sources,
which back those chips on whichever tab is open. The division is not a header chip: it is the location's fact, shown
with its own source on Travel. Then four tabs, Admission first: Overview (About: type, founded, admission test;
departments, rankings, links and helplines), Admission (a card per unit with the window, exam, seats, fee and
eligibility as icon lines, the circular as a button, its sources), Travel (location with Open in Maps, the routes with
their costs) and Living (the "Halls and living" section). Every fact stays with its own sources; a section without
sourced facts still says "Not yet collected"; Links is left out only when the website (in the header) is the one
link. No count of departments is shown in About: it would sit under the profile's source, and the count is already in
"Show all N" under the departments' own. The canvas's campus map picture and "Practise DU past papers" were not used:
the guide has no map image, and a university is not linked to a course. The four tabs use SegmentedChoice's new
compact size (12 instead of 14, less side room), so they fit in a row on the phone at text size 1.0 in English and
Bangla (checked with the real fonts); BN "আবাসন" for Living keeps room to spare. Switching tabs fades in 300 ms (none
under Reduce Motion), not Rise's 600 ms. Each line, chip group and heading is its own TalkBack node, so a card's facts
are read in screen order and never pooled with the next card's.

**D-082 (2026-12-26) Redesign 2.0 profile, settings, downloads and about (F099).** Course home's avatar now opens a
new **Profile** (tooltip "Profile"), as on the canvas; Settings is Profile's gear. Profile shows, on the gradient card,
the Campus365 username with its first letter in a white disc (indigo on white), "Campus365 account" and "Target: …"
(in the demo "Demo" and "Trying the demo, not signed in"; signed in offline at launch, with no name from Campus365,
"Campus365 account" alone). Its three numbers are only ones the phone has: the mocks taken in this course (the same
count as Course home's tile), the student's **weekly** Study Room rank (signed in, from the leaderboard the app already
reads; left out when not ranked, offline or in the demo) and the day streak. The canvas's "2 min ago" sync time is not
shown: the app keeps no time of the last send. "Sync and backup" says every mock is saved to the account, or how many
wait to be sent (and that practice answers wait too), read from the phone's queue; the demo says answers stay on the
phone. Rows: Downloads (with its total), Change target, About Admission Aid; Sign out (or Leave the demo) as a button
at the foot. Sign out also stays in Settings → Account, beside Delete my course data, so it is where students look for
it either way. **Settings** keeps language and theme with "Same as the phone" (the canvas has two languages and a dark
switch; a two-way choice would drop following the phone), now as segments; each language's name is drawn and
announced in its own language. The reminder and crash reports are switch rows under "Preferences"; the canvas's "Exam
sounds" switch and "Privacy and data" row were not built (the app has no exam sounds and no privacy page yet, F066).
The version is a line at the foot. **Downloads**: "Saved for offline" with the existing summary; the canvas splits
storage into papers and circulars, but the app stores no circulars, so the bar splits the papers into "Your target"
and "Other courses" (by the target's note codes), each part named with its size beside a dot (graphics 3:1 on the
card in both themes), drawn only when the target's list is read. Each stored paper says "Ready offline" with its size
and Delete. The target's papers that aren't stored are listed under "Not downloaded yet" with Download, which fetches
the paper as opening it online does; a ranked-only paper is never offered (it can't run from a stored copy, F050). No
percentage while downloading: the app has no progress for one request, so it says "Downloading" with a spinner. The
demo offers none (its papers are in the app). **About** (from Profile): the Campus365 logo settling in with a 300 ms
spring (at once under Reduce Motion; the canvas's 700 ms is longer than Rule E6), "Admission Aid", "Version … · by
Campus365", a one-line purpose, Sources, the disclaimer, the open-source licences and "Made for students in
Bangladesh". Privacy policy, Terms and Contact support are left out until those pages and the support contact exist
(F066). Rows across these screens use a shared NavRow: one TalkBack button of its words (or words only without a
tap), at least 56 dp tall. After the code review: "Ready offline" is said only of a copy that opens offline: a copy
served without answers (`answers_withheld`) or a paper the target lists as ranked-only says "Ranked mock: starts
online", a damaged copy "Can't be read: delete it" (the stored list reads both from the copy itself). The sync line
states the fact ("hasn't been sent to your account yet") without promising when it goes: a row refused by the server
may wait for a new sign-in or a later retry. Practice counts only handed-in drills still queued, not a drill left
open. A download refused for the session says to sign in again; one no longer served says so. Opening Profile signed
in asks Campus365 for the weekly leaderboard, as the Leaderboard screen does: a token refused twice ends the session
there too (Rule I4), which is the same handling, now reachable from one more screen. Unused keys settingsStorage,
settingsReminder and settingsCrashReports were removed. Known limit: a ranked-only paper of another course whose copy was
fetched again after the student handed it in (answers back, no flag) still says "Ready offline", since only the
target's list names ranked papers; it opens for review offline, but the ranked mock itself can't be taken again.

**D-083 (2026-12-28) All published papers in (F101-F108), the human's answers.** A dry run on 2026-12-28 checked the
catalogue's 126 published papers: 56 pass, 70 are refused. After reading every refused page (one set can have several
reasons): 31 sets have stems that say "[চিত্রটি মূল প্রশ্নপত্রে আছে / figure in the original paper]" in `<small>`
(60 questions whose figure is missing from the page); 24 list numbers 1..n complete but out of order; 8 have keys
naming several options ("A,B,D", 12 questions); 11 have five options (A-E), some mixed with four; 8 are an older format
with no `held` flags and no `release_version`; 9 use MathML the converter refused (`mfenced open`, `mspace linebreak`,
`mmultiscripts`); 4 use two JU C General Knowledge subject names not in subjects.json. JU_H_2018-19_S1 has no question 44:
it stays refused and goes to the question bank team. The human decided, one question at a time:
  - Missing figures: search the web for the original figures and add them. They come through the importer, never as a
    hand edit of a bundle (Rule A1): each figure is a file in content/figures/ with its source link, matched to its
    question and options by eye before it is added; the importer attaches it to the question. A question with no
    checked figure is imported as "Figure not available" and never scored (like held); a figure the question bank
    publishes later replaces ours. Every download is asked for first (file, source, size). (F106, F107)
  - Out-of-order numbers: sort by question number; a missing or repeated number still refuses the set. (F102)
  - Several options in the key: any listed option is right (+1), any other pick loses the negative mark, blank is 0;
    review shows every correct option. A grading rule, so rules.json, golden cases and both engines change. (F104)
  - Five options: supported end to end (importer, bundle, DB, both engines, exam, OMR with an E bubble only where a
    question has one, review, drill). (F105)
  - Older-format pages: imported with safe defaults: a missing `held` reads as not held, a null answer as bonus (the
    dashboard's bonus count for these sets is exactly their null answers), the release named from the catalogue's update
    date. The human accepted the small risk that a question under review is scored. (F103)
  - Maths (F101): text between MathML elements that is only whitespace or NBSP is ignored (Chromium draws none);
    `<mspace linebreak="newline"/>` as the first or last child of `<math>` is dropped (it draws nothing; DU_A_2020-21
    Q21). A break between parts still fails: its only use, JU_A_2017-18_S1 Q15 ("inverse of matrix M"), is broken
    LaTeX pasted into MathML (the stem shows `bmatrix4 & 2\\ -1 &`; the break is a matrix row). The content reviewer
    found it; the human decided (asked 2026-12-28): import that set with Q15 shown but never scored, using F106's
    unscored mechanism. Until F106, the set stays refused (otherwise the nightly sync would import Q15 scored). An
    earlier draft of F101 split such breaks into lines; it was withdrawn. The `mfenced`/`mmultiscripts` refusals were
    not those elements (already supported) but NBSP layout and two source bugs, which stay refused and go to the
    question bank team: DU_A_2018-19 Q81 explanation (`<mn>240</math>`, an unclosed `<mn>`) and DU_A_2019-20_EN Q29
    explanation (raw template code `{m('<mmultiscripts>…')}` in the text). JU_H_2018-19_S1 (no Q44) and
    JU_A_2017-18_S1 Q15 go to them too.
  - Unclosed maths (F103, the human's answer, asked 2026-12-28): 213 formulas in DU_A_2016-17, DU_A_2017-18,
    DU_A_2018-19 and JU_A_2022-23_S2 leave their last elements open before `</math>` (`…<mn>141</math>`); browsers
    close them, so the site shows them right. The importer now does the same, only for that exact fault (every other
    tag must pair up), at field level (`mathml_to_latex` stays strict), and the report counts them. DU_A_2018-19 Q81
    is therefore no longer a problem. No already-imported set changes (checked on all 56). Still for the team:
    DU_A_2016-17 Q68 explanation (`<frac>` for `<mfrac>`), DU_A_2017-18 (a `<mn>` closed by `</mrow>` in Q58's stem,
    a styled `<div>` in Q76's), JU_A_2024-25_S2 (`<code>` in an explanation), plus the `<small>` figure notes (F106).
  - The older-format bonus reason (content/catalog/old_format.json, after "Why:" in review) names the question bank,
    not the university: "প্রশ্নব্যাংকে এই প্রশ্নের কোনো উত্তর দেওয়া নেই, তাই সবাই নম্বর পায় / the question bank gives no
    answer for this question, so everyone gets the mark". The content reviewer found the first wording ("no answer
    was published") untrue: the 7 such questions are incomplete in the bank's copy (options or a figure missing, per
    their own explanations). The page's own script scores a null answer +1 for everyone, as bonus-only does. The
    reason is not in `source_hash`: a later change reaches a set only with its next release.
  - Several right options and older app builds (F104): an app installed before F104 ignores `accepted`, so it marks a
    listed option other than the first wrong on the phone until the hand-in syncs; course-service grades it right
    (the official mark; a different client mark is recorded, not refused, attempts/service.py). Accepted for rollout.
  - "Blank" fifth options (F105 content review; the human's answer, asked 2026-12-28): in JU_A_2021-22_S1 and S3 and
    JU_D_2021-22_S2 and S3, option E on 7 questions reads only "Blank", which the bank's explanations call "a form
    artefact, not a real option"; one is scored (JU_A_2021-22_S1 Q75, key C). The human chose: show it, don't score
    it, with F106's unscored mechanism. Until F106, a set with such an option is refused (otherwise the nightly sync
    would import Q75 scored). The DU C and DU IBA fifth options are real options.
  - Shown but never scored (F106): a bundle question gets `not_scored` (figure_missing, display_broken, blank_option)
    and is graded as held (the engines don't change; only the mapping to a graded question, the DB row and the app's
    ExamQuestion set held). The review hides its key and explanation as for a held question; the exam and review say
    why. The source's `held`, key and text stay as they are in the bundle. A figure from content/figures/ makes the
    question scored and the release `<release>-f<8 hex of the figures>`, so a stored release never changes; the
    release regex allows the suffix.
  - Figure-note questions answerable from their text (F106 content review; the human's answer, asked 2026-12-28):
    scored. 32 questions (structures, tables or graph options written out, or no figure needed) are listed in
    content/catalog/not_scored.json `answerable_without_figure`, each read by the content reviewer and the agent; the
    bank's note is still shown. The rest (~28) stay "Figure not available" until F107 finds their figure.
  - The bank's own figure wins (F106 review): a question with a `svg` or an image in its stem is never
    figure_missing, and a figure of ours for it is not attached but reported as unused.
  - Older app builds and F106: an app installed before F106 ignores `not_scored`, so it would grade such a question
    on the phone (and show its key in review) until the hand-in syncs; course-service grades it as held (the
    official mark). Accepted for rollout, as for F104.
  - Labels: the paper list and start sheet say "N questions not scored" and the result tile "Not scored" (held and
    not-scored questions are counted together there); the review keeps "Under review, not scored" for a held
    question and says why for a not-scored one.
  - F103's wording and verification command in `feature_list.json` were widened by the agent (the unclosed-maths
    answer, and test_mathml.py added to the command); state untouched.
  - Subjects (F101): JU C names a General Knowledge section after a department (Philosophy, Archaeology,
    International Relations, Journalism and Media Studies in two spellings, Drama, Fine Arts, Media, History,
    Bangabandhu Institute …): all map to `gk`; "General Knowledge - Bangladesh Affairs" / "- International Affairs" to
    `gk_bangladesh` / `gk_international`; "ইংরেজি (English)" (DU_A_2016-17) to `english`; "Economics" (JU B) is a new
    subject `economics` (অর্থনীতি). "General Knowledge - Science" (JU_C_2016-17_S1, three everyday-science
    questions) maps to `general_science`: the human's answer. Every name comes from a page recorded as a fixture.
  - F101's wording in `feature_list.json` was changed by the agent while it was active (state untouched): the original
    named `mfenced`/`mmultiscripts`, which the converter already handled; the real causes (NBSP layout, line breaks)
    and the full list of subject names replace it. The new subject labels reach the app's copy of subjects.json; they
    are checked on the phone in F108.
  - The features were added to `feature_list.json` by hand as `not_started` with the human's approval (no add command).
  - Phases 2-4 of the resources plan (PDF buttons, checking info, textbook library, brand kit, admin "coming next") are
    not started: the human asked for Phase 1 only.
  - F108, two departures the human approved in chat on 2026-12-29: (1) the deploy fix (the image copies content/figures)
    was committed and pushed as "F108 (in progress)" before F108 was verified, so the live sync could pick up F107's
    figures ("Yes, push the fix now"); (2) the rest of the phone check handed in three short test attempts on the
    human's own Campus365 account against the live servers, not a test account (Testing_Standards §9), because a review
    needs a finished attempt ("Hand in test attempts on my account"). The human signed in on the check copy themselves.

**D-084 (2026-12-31) Every question of the client's master SQL, in a bank of its own.** The human: "sob questions amar
database e chai" (I want all the questions in my database), about the file on their Drive.
  - **A bank beside our papers, not papers.** Many of its papers are incomplete, have no duration, or a doubtful negative
    mark, and 9,718 of its 38,553 questions are already ours from the publications site with richer content. So the bank
    has its own tables (F110) and touches no paper, key, attempt or readiness number.
  - **Everything is stored, not everything is shown.** A question without one clear key, with missing or equal options, a
    missing picture, lost maths layout or disagreeing answers stays in the database with the reason.
  - **Questions only a web site has are for practice only, with "answer not verified yet"** (the human's choice, asked
    2026-12-31): where the file cross-checked such keys, 1,547 of 1,660 agreed. The same words go on a question of a
    Campus365 paper whose key does not come from Campus365's own publication.
  - **A key is not trusted because the file says so.** An independent review found over a thousand "verified_gold"
    questions with another question's key (keys joined by number across sections), checked by eye and by rule; those
    papers are kept back whole (docs/Content_Pipeline.md §11). The list goes to the file's author.
  - **Permission (2026-12-31): the human confirmed we may use the avijatra.com and sattacademy.com questions**
    ("onumoti ase").
  - F110-F112 were added to `feature_list.json` by hand as `not_started` (no add command). F109 (Redesign 3.0) is paused
    on the branch `f109-redesign`, as the bank is the human's newer wish.

**D-085 (2026-12-31) Wrong and missing keys are restored from the original papers, never guessed (F113).** The human: "fix it
yourself, our system needs all the MCQs". The master SQL lost keys and maths when it was put together; the originals it
names are in the Drive folder `12_Admission_Database_Pipeline` (downloaded with the human's yes:
`gold_drive_publications_extracted_snapshot.zip`, 28,123,641 bytes, not in git).
  - They hold every question under its subject and number with its printed key, Campus365's own checked key and the proof
    (`keys.json`), clean maths, passages and pictures. The ready
    questions found there already had the right answer (20 only have their options in another order); the gain is the
    kept-back ones.
  - `verified` and `changed` (corrected with a proof) count as Campus365's own key; `solved` (no printed key) is ready but
    "not verified"; `held` stays kept back. When two originals
    disagree, or one of them holds the question, it stays kept back. An exam page whose notes say no key was printed
    counts as `solved`.
  - **Several right options** (`accepted_keys`): all are stored (`bank_question.accepted`) and any of them is right, the
    human's rule for papers since F104.
  - What no original settles stays stored and hidden. No key is solved or guessed by the importer or by the agent.
  - F113 was added by hand; F111 now depends on it.

**D-086 (2026-12-31) Redesign 3.0, the OMR answer sheet, replaces Redesign 2.0 (F109).** The client found the 2.0 look weak
and approved a new one after a prototype of every screen, with the words that all screens are built in one go and checked
together once. The look is the exam hall's own answer sheet: numbers, short names and subject pictures written in filled
bubbles, one loud colour (the student's sheet, five to choose from), one colour for the pen (the main action and what is
chosen), one for each subject; flat, Baloo Da 2 and Hind Siliguri; choices in sheets from below; "তুমি" in every Bangla
string. `docs/Mobile_Guidelines.md` §5 has the rules. *New for the student:* the sheet's colour (kept on the phone), a row
of question numbers over the exam, the answer sheet as printed (rows in two columns), every question of a result as a
bubble that opens its answer, and seven weeks of answers as a calendar, and "Once more" at the end of a
drill. *Gone, as in the approved design:* the gradients,
rings and confetti, the counting-up mark, the 7-day / 7-week bar chart, Home's stat tiles and greeting, the answer
sheet's subject tabs, "Keep answering" as a button (a tap beside the sheet does it), the words under Home's streak,
Practice's recommended block and its tile to Past papers, the result's second button home (the cross at its top does it),
the facts on a paper's card in the list that its own page says. Home's subjects are every subject answered, the weakest
first, without the ten answers Progress still asks before it names one as the weakest.
*Unchanged:* marking, answer keys, what is stored and sent, which questions are practised. *Different from the prototype:* a
wrong question in the result's map has a cross beside its red (Rule E5: some students can't tell red from green).
The icons come from
`lucide_icons_flutter`, a new package the human agreed to keep (2027-01-01). *Revisit if:* students say the bubbles are hard to read, or a sheet's colour fails on a real phone.

**D-087 (2027-01-01) Practice from the question bank is a room of its own (F112).** From Practice, for a signed-in student:
whose questions (all, or one university), a subject or all mixed, then how many, the language, verified answers only, the
chapter; one question at a time with its answer and explanation.
  - **Nothing of it is stored or sent**: no session, no answer, no mistake to fix. So it can't reach a mark, readiness, the
    answered questions, today's three or the streak, and every page says so. It has its own state (`BankRun`), never the
    drill's, which writes attempts. *Why:* the human chose "for practice only" for these questions (D-084), and a bank
    question is in none of our papers, so course-service couldn't grade an attempt of it.
  - **"Answer not verified yet" stands on the question before and after the answer**, and the end counts how many. Only a
    literal `verified: true` from course-service takes it away.
  - **A question the app can't show whole is left out** (a missing option, a key that is no option), never repaired.
  - **Online only.** 25,000 questions aren't a download, and a corrected answer reaches the next practice. Offline it says so.
  - "Once more" takes the next page of the same order, so none comes again before all have come.
  *Revisit if:* the client wants bank practice in the streak, or offline packs per university.

**D-088 (2027-01-01) Every university can be chosen as the target; RU and GST get real mocks.** The human asked why the first
page shows only DU and JU ("where is other universities?") and chose, from three options: all universities at the start,
plus mocks for RU and GST. Until now a target was a course with papers from publications.campus365.pro, which has published
DU and JU only. To build, after F112, as features of their own:
  - **Any university as the target.** One without papers of ours opens with practice from the question bank and its
    admission dates, and says plainly that it has no mocks yet. No readiness is made up for it.
  - **Mocks for RU and GST** from Campus365's own originals in the client's file (55 RU and 13 GST papers in
    `gold_drive_publications_extracted_snapshot.zip`, counted by folder; how many are complete is not known yet). Only
    papers that pass the same checks as ours: every question there, one clear key each from the original, a known
    duration and negative marking. A paper that fails stays practice only, with the reason; nothing is filled in.
  *Why not mocks for all:* the other universities' papers are mostly incomplete and largely from the two web sites, whose
  answers the human set aside for practice only (D-084).
  *What the 68 files hold (counted the same day):* transcriptions, mostly of printed coaching solution books, each key then
  checked by Campus365 itself (`keys.json`: 4,686 printed key and own solve agree, 65 corrected with proof, 772 solved
  because no key was printed, 259 held). 56 of the 68 have checked keys with 0 to 11 held questions each; the other 12 are
  photos of real papers with no printed key, so nearly all of their keys are only "solved". **What is missing is the exam
  rules:** most RU files state no time, total or negative marking, and some of GST's don't either; GST A is "answer any two
  of three subjects", which our exam can't do yet. So RU and GST mocks wait for the rules per unit and year from a source
  the human accepts. Nothing is assumed.
  *Built as F114 (2027-01-01):* the target is stored as `bank:<code>` where a course id stands for the others, so nothing
  ever asks course-service for it as a course. Listed in the picker under DU and JU for a signed-in student only (the
  bank needs an account; the demo shows neither). Names come from a file in the app, so Home says which one it is
  offline. The bank's page opens at the chosen one. Past papers and Progress say there are no mocks and lead to practice
  or another target. An exam still running from an earlier target comes first on Home.

**D-089 (2027-01-01) RU and GST mocks only where the exam's rules were found (F115, Q-49).** The human chose, from three
options that named the sources: build mocks for the sessions whose rules we have, not "the same rules for every year" and
not "wait for the official circular".
  - **RU 2023-24 (March 2024), units A, B, C:** 1 hour, 80 questions, 100 marks, one mark off per four wrong (Prothom Alo
    English, 2024-03-05). The article names no session; the March 2024 dates are those of 2023-24.
  - **RU 2025-26:** the same, 0.25 per wrong answer (admissionwar.com, a private site, updated 2025-11-20).
  - **GST C 2020-21:** 1 hour, 100 questions, 100 marks, 0.25 per wrong answer (printed on the paper, in the client's file).
  - Candidates: RU A 2023-24 groups 1-4, RU B 2023-24, RU A 2025-26 groups 1-2, GST C 2020-21. Each still has to pass our
    import checks. RU B 2025-26 has 92 questions in the file, not 80, so it stays practice only, as all others do.
  - 80 questions for 100 marks is 1.25 per right answer, so the mark per right answer becomes part of a paper, as negative
    marking already is; 1 stays the default and every stored paper keeps its marks.
  - The paper's page says where the rules come from. *Revisit when* the client sends the official circulars.
  *After both reviews (the same day):* twelve questions whose key the content review doubts are held back as "under review",
  never re-keyed by us (`under_review` in `file_papers.json`, each with why; the list goes to the file's makers). Two more are
  unscored: an underline that is missing and an option misread from the scan. The picker offers "Another unit" under a
  university whose other units have no papers, so a GST A or RU C student can still choose it, for practice only. A paper
  the site only announces doesn't push ours out. **An app from before this marks these papers with 1 per right answer until
  course-service's result replaces it**: there is no store release yet, so testers are told to update.

**D-090 (2027-01-01) Accounts are made and looked after in the app (F116-F119).** The human asked for sign-up, Google
sign-in, password reset, password change and account deletion. This replaces FR-1.6's "open the Campus365 web pages" and
reopens Google sign-in (D-058 had dropped it). Identity stays with Campus365 (D-002): the app calls its documented account
endpoints directly, and course-service gets no password from the app and makes no account.
  - **The app never says whether an email has an account**: an email request answered 400, 404 or 409 is shown like a sent one.
  - **A sign-up is never retried** by the app, and an unanswered one says the account may exist all the same. Back is
    held while it is sent, so its outcome is always seen.
  - **A wrong current password is told apart from an ended sign-in** by asking `/auth/me` with the same token (F117):
    Campus365 doesn't document which one its 401 means.
  - **Deleting the account (F118, F119).** Google Play asks every app in which accounts are made for a way to delete them, in
    the app and on a web page. Campus365's API has none (only its web site's own means), so the request goes to staff:
    course data is deleted in the same transaction, the request shows in the console with how long it has waited,
    and closing it empties the username and uid. The public page (`https://admissionaid.salmandev.io/delete-account`) asks
    for a Campus365 sign-in rather than a name in a form: nobody can ask for someone else's account, and no email has to be
    stored (Rule B2). So on that page, and only there and in the console, a password passes through course-service.
  *Revisit when* Campus365 offers an endpoint that deletes an account, or confirms Google sign-in for the app (Q-05).

**D-091 (2027-01-01) Google sign-in goes through the phone's browser and our own return page (F064).** The app asks Campus365
for Google's address with `redirect_uri=https://api-studyroom.salmandev.io/auth/google/callback`, opens it in the browser
(Google refuses a web view), and course-service's page at that address opens the app with the code, which the app hands to
Campus365 for the same token a password gives.
  - **The page opens our package by name** (`intent:` link), not an Android App Link: App Links need one fixed signing key,
    and each APK on GitHub is signed with another debug key. course-service reads nothing
    of it, keeps nothing and logs nothing (the proxy in front must not log addresses either: to check in Dokploy).
  - **An answer counts only with the `state` of the sign-in this phone started**, once, within 15 minutes: any web page can
    send the app a link, and a stranger's code would sign a student in to the stranger's account.
  - **No new package**: the app's own channels open the browser and take the answer. Android only for now; on iOS the button
    isn't shown.
  *Revisit when* the Play build has its key (an App Link then saves a tap), or Campus365 takes Google's ID token from the app.

**D-092 (2027-01-01) What "repeated" and "unique" mean in the question bank (F120, F121).** The client asked for practice of
unique and of repeated MCQs, each tagged with university, year and unit.
  - **Repeated** = the same question came in two or more different tests: another university, unit or session. Another set,
    shift or language of one test doesn't count, as in the client's own file (`same_exam_multi_shift`). **Unique** = once.
  - **A tag must be true (1): the same question.** The client's SQL joins questions by their stem alone: it has "Choose the
    correct sentence:" in 58 tests, each with other sentences. Compared with Campus365's original papers, 323 such tests had
    quite other options. So a stem that can't tell the question (no words of its own, or several right answers known for
    it) counts only where that test's original paper has these very options, compared to the sign
    (`app/importer/same_question.py`).
  - **A tag must be true (2): different tests.** The file lists one test under several names: a site's "JU Combined 2019" is
    JU A 2018-19, JU X 2023-24 is JU B, and CUET, KUET and RUET 2021-22 are the joint CKRUET exam. Two listings of about the
    same time that share a quarter of the smaller one (five questions at least) are one test, a list of no real unit
    ("Combined", "General") is none of its own beside a unit of that season (`app/domain/sittings.py`), and three pairs are
    named in `content/catalog/bank_same_tests.json`. The fuller name is the tag; practice by university still finds the
    question under each. The load prints every such pair, and the ones that share a little less, for a human to look at.
  - **A tag must be true (3): a web list's label is no proof.** Three lists held several papers (medical questions under "NU
    Science"): a question from another paper's page loses that label. And where Campus365's own papers of a test lack a
    question that its own paper of another unit has, the web list's unit is not believed (a third of the site's "JU A
    2019-20" are JU D's) (`app/importer/web_labels.py`).
  - **On the client's v2.3 file** (2027-01-01: the same questions, keys and appearances as the one live), of 32,950 ready:
    1,278 repeated, 31,620 once, 52 with no test known for sure (in neither choice). Real repeats are lost by these rules, and
    most tags still rest on the client's file alone, as the ZIP of originals holds only part of the papers.
  *Revisit when* the client's file says per appearance which options that paper printed.

**D-093 (2027-01-01) RU 2020-21 as mocks, with that year's own marking (F122, Q-49).** The client's v2.3 delivery has a rules
sheet for 60 RU and GST papers, but each of its links is only a portal's front page, and for RU 2020-21 it says 0.25 per wrong
answer where Prothom Alo (2021-09-21, read by us and again by the reviewer) says **0.20**: 80 questions, 1.25 each, 1 hour. So:
  - **The sheet is no source.** A session becomes a mock only when a page that states its rules was read, as in D-089.
  - **Four papers:** RU A groups 1 and 3, RU B groups 1 and 2. Group 2 of A stays out: its questions 67-76 are not in the scan.
  - **Not scored:** 13 questions with a place that can't be read in the scan. One of them (A group 3, 64) has a key the makers
    changed on the strength of the very digits that are faint. **Under review:** the makers' 6, and 5 of ours with why in
    `file_papers.json`. Group 3 of A is the weakest: 66 of its 80 questions count.
  - **A blank is no underline:** "____" in a stem was taken for a marked word, so a missing underline could pass unseen. Fixed;
    the eight earlier papers come out the same, byte for byte.
  *Revisit when* the data team gives the page each rule was read on.

**D-094 (2027-01-02) The GitHub release also holds an app bundle (asked by the human).** `release-apk.yml` builds
`flutter build appbundle --release` after the APK, on the default branch only, and puts `admission-aid-<sha>.aab` beside it.
  - **It is the store build of the checklist, not the demo:** `DEMO_MODE=false`; the same API addresses as the APK.
  - **Version code = the workflow's run number**, because Play refuses a code it has seen. The APK keeps pubspec's.
  - **Signed with the debug key**, as CI has no upload key (D-067), and the release notes say so: Play refuses it as it is.
  *Revisit when* the human has the upload key and wants CI to sign the bundle with it (repository secrets, set by them).

**D-095 (2027-01-02) Bangla first, and one common note in place of each paper's source line (F123, asked by the client).**
  - **Language:** the app opens in Bangla whatever the phone speaks, until the student chooses English in Settings. "Like phone" is
    gone from the language choice (the theme keeps it): with Bangla as the default it would be a second default. A language
    already chosen in Settings is kept.
  - **The note** (`PracticeNote`, key `practiceNote`) replaces the bundle's source line on the exam, start sheet, paper page, result,
    review, drill and flashcard, and is new under bank questions: collected from the internet, prepared with AI, AI can make
    mistakes, check with your books. The bundles keep their source line; the app no longer reads it.
  - **A drill question and a flashcard still name their test** ("DU A 2025-26", from the note code): they mix papers, and the
    client asked for these tags on practice questions (F121).
  - **"Answer not verified yet" stays** on the bank questions it is true of: the note is general, this is about one answer.
  - **About** says the same as the note; it no longer says that Campus365 checked every key, which isn't so for the bank.

**D-096 (2027-01-02) The client's whole archive in the question bank, and verified answers first (F124, the human's yes).**
The same delivery has a second file, 1988-2026: the 38,553 live questions with the same keys, and 12,798 from before 2015.
  - **Loaded by the same rules.** 51,351 questions, 42,876 ready (16,929 verified), 8,475 kept back. None of the 9,942 new ready ones
    is verified, 35 have an explanation. Of the live ready questions 687 get a higher
    count of tests, as older ones are now known, and one (C365-ADM-022191) loses its only tag.
  - **Practice starts with "Verified answers only" on**, since 60% of the ready questions are not verified: of 70 new ones taken at random and
    solved by hand, six had a wrong key or no right option, and four were doubtful or had no single right one. The switch says how many of
    the chosen subject are verified; a choice with none says to switch it off. "Answer not verified yet" stays on the rest.
  - **Those ten are kept back** (`_KEPT_BACK`); no key is changed. The others like them are not known: only a check of the keys finds them.
  - **Fourteen live questions stay in view** (`_READ_WHOLE`): an older paper of the archive wrote one formula as MathML, and the rule
    would have hidden them. Each was read and solved by hand. The rule itself stays as strict for every other question.
  - **Four leave**: RU 2020-21 questions our own mocks hold under review since F122 (a held question of ours is held here too).
  *Revisit when* the data team has checked the keys before 2015 against printed papers.

**D-097 (2027-01-02) Exam dates in the guide are read in the notice, not in the client's file (F125, the human's yes).** The client's
v2.3 delivery has 74 schedule rows. Its seven JU dates were all wrong (Unit A on 10 January; the schedule says 12 and 13), so
none of its rows is used as a source.
  - **Read in the university's own document:** JU (schedule of 21 December), KUET, SUST, BUTEX, CU, KU (rescheduled) circulars, MIST's
    portal. The PDFs are scans: read by eye. KUET's own site could not be opened, so its signed circular was read from a copy, and
    the page links to KUET's portal.
  - **Read in a news report that quotes the notice** (their sites refuse us): CUET and BUET (bdnews24), GST (Prothom Alo). The page names them.
  - **A unit has one exam date**: the first day, with the other days, girls' and boys' shifts in the note (JU).
  - **GST's A, B and C stand on the page of each of the 23 universities** the guide lists under GST (Q-36: that list is not official yet).
  - **Left out:** JU's application window (closed, and two closing dates seen), KU's fee and CU's times (not in an official document we read),
    ACAS and medical (held or not read).
  *Revisit when* a university changes its schedule: nothing watches their sites.

**D-098 (2027-01-02) What of the client's university directory goes into the guide (F126, the human's yes to the rows marked "Add").**
  - **Added, with the source "Campus365: university directory"**, since the file names none per fact: for 80 universities what it is, what the
    campus has (not AAUB, BMARU, BOU and NU), how to get there (new section `campus`: `intro`, `facilities`, `directions`, each `{en, bn}`) and, where we had nothing, a
    note on halls; the place of 36 and the Bangla names of 32; IUT and NITER as new pages.
  - **Rewritten, not copied:** the introductions leave out what nobody can check ("#1", "premier", "session-jam free"); facilities are only kinds of
    things (a library, labs), the same list in both languages; hall notes give numbers, no names, as many names in the file have changed since.
  - **Kept ours:** founding years (7 differ), websites (10 differ, several old names), hall counts (6 differ), places we had.
  - **Not taken:** phones and emails (no source, many of one pattern), rankings, seats, exam dates (D-097), and the 192 "logos and banners", which are
    drawn from one template: no real logo or photo among them.
  - **Directions are one text**, not `transport` routes: the file mixes bus, train and rickshaw in one sentence, and a route has one mode.
  - **From F125's review:** KU's application window (each unit's own rules on admission.ku.ac.bd) and SUST's 300 taka more for a Dhaka centre
    (its circular).
  - **IUT and NITER stand under "private"**: the guide knows public and private only. IUT is run by the OIC, NITER by government and
    industry together; their introductions say so.
  - **GST's days are one line in the Dates list** for all its universities: F125 put them on 23 pages, and the list showed each 23 times.
  *Revisit when* the client sends real photos with the right to use them, or a source per fact.

**D-099 (2027-01-02) Reminders every three hours, on from the first launch (F127, asked by the client; replaces D-052's "off by
default, never asked at launch").**
  - **Local notifications, no push server:** planned on the phone for a week ahead (three days when hourly), then one a day, sixty in all (iOS keeps 64): about a month for a
    student who doesn't open the app, then silence. Each has its own date: a repeating one starts today whatever date it is given
    (plugin 23.2.0). Planned again at every launch, when the app is left, when the guide arrives, when the target or the language changes;
    while the guide is still on its way the plan that is there stays.
  - **Hours:** from 9 in the morning to 9 in the evening, never at night. Every 3 hours is five a day; 1, 6 and 12 hours, once a day at
    the student's own time, or off, in Settings. Each leaves the phone when the next one comes, so they never pile up.
  - **Permission** is asked once by itself, after the introduction (Android 13+). A no is not asked again: Settings says what blocks it.
  - **What they say:** the next exam from 30 days before (the target's; everyone's when it has none left), the next last day to apply
    from 7 days before (everyone's: a student applies to many), and practice between them. Only the exam of the target's own unit (or of a
    university with one test) is taken for the student's: the evening before, get ready and sleep; on its morning one, then silence. Any other is
    "Next exam", no more. A streak about to end is spoken of that evening only. None within the step after an answer.
  - **On the lock screen** a reminder may now show the exam, the streak's days or the number of mistakes (D-052: nothing about the
    student). No name, mark or account is ever in it.
  - **A daily reminder chosen before stays as it was.** One who had turned it off can't be told from one who never touched it: on.
  - **Not built:** "admit card is out", "date changed", "result published", "new papers": the phone can't know them alone; they need a
    push service (Firebase), the human's decision and account.

**D-100 (2027-01-02) XP and the leaderboards are Admission Aid's own, counted by course-service (F129, F130; asked by the client, replaces
the "no XP" of Q-02 and the Campus365 board of D-041 in the app).**
  - **Why not Campus365's board:** none of its 808 endpoints lets another service give XP. The only one that changes points is for admins
    (`POST /admin/leaderboard/{user_id}/adjust`): course-service would have to hold an admin's sign-in, and our points would swamp its
    global ranking (5 to 10 for a whole chapter or course).
  - **What earns:** a practice question right for the first time 2, the same after a mistake 3, a paper's first mock 20 and half its percentage, the same
    paper again 10 (once a day), a mock and a practice on one day 10. Practice questions earn at most 300 a day. `app/domain/xp.py`; the app
    reads the numbers from `GET /me/xp`.
  - **Each thing once:** a ledger with one row per question, paper or day. Nothing is earned twice by sending it again. What the daily limit
    leaves out can be earned another day. A paper and its twin in the other language are one mock (D-060); their questions are two, as
    nothing says which is which.
  - **Only verified answers earn XP.** An answer not verified yet is practised as before and earns nothing: a wrong key must not pay.
  - **A mock with under a quarter of its questions answered earns nothing.** Not more is asked: leaving a question blank is right when a wrong answer
    costs marks.
  - **Work counts when course-service receives it**, so a phone's clock can't choose the week. Weeks start on Sunday, as Campus365's, in
    Bangladesh time.
  - **XP is never a mark:** grading, readiness and progress don't know it. A correction later changes marks, not XP.
  - **Not proof against cheating:** the answers of a paper are on the phone. The daily limit and "once" keep the gain small; a prize
    would need ranked mocks (F050).
  - **Privacy:** other students see the username (never a whole email or phone number) and the XP, no user id. A student can leave the boards. Everything goes
    with "Delete my course data".
  - **Question-bank practice is stored from now on** (D-084 stored nothing): what was answered, right or wrong, how long.
  - **In the app (F130):** a finished bank practice is handed in at once; without a connection it waits in memory while the app is open, tied to its
    student (never sent for another), and is forgotten with "Delete my data". It is not kept on the phone: no answer goes into the plain
    preferences, and losing one costs XP, never a mark. The board of "My unit" is the chosen target's; a bank target has none.
  *Revisit when* Campus365 has an endpoint for a service to add XP, or there are tens of thousands of students: a board sums its period for
  each request (one query); then keep totals per student and week.

**D-101 (2027-01-02) The main Campus365 server, and the Admission Aid StudyRoom (F128, asked by the client; answers Q-01).**
  - **`https://api.campus365.app` is the default** of the app, course-service, its deployment and the release build. Its OpenAPI (808 paths) is the
    snapshot now; everything we use is the same as on beta. It answers course-service from its own server as beta does.
  - **Tokens of beta are not valid there:** everyone signs in again. An account only on beta has to be made on the main server; course
    data belongs to a uid, so it follows only if the uid is the same (two test students had any).
  - **What breaks at the switch:** an app built for beta can't use course-service any more (its tokens are refused), so everyone installs the new APK;
    mocks not sent yet by a student whose uid differs on the main server are removed when they sign in, so send them before. The console's staff need
    their uids of the main server in `ADMIN_UIDS`. Two people had used the app when this was decided.
  - **The StudyRoom is made by the human** (no agent signs in to Campus365). Its id comes at build time (`C365_ROOM_ID`).
  - **Only an account made in this app joins**, once, at its first sign-in (the sign-up needs the email confirmed first), and the sign-up page says
    so. Someone who already had a Campus365 account, or comes with Google, doesn't join by themselves: nobody told them, and joining shows them to the members.
  - **A failed join is silent** and tried again at the next launch. The phone keeps the new account's username until then.

**D-102 (2027-01-02) The StudyRoom may be given by its invite link (F131).** The human sent the room's invite link, and its id can't be read from it
without signing in; Campus365's public list doesn't name the room. So `C365_ROOM_ID` takes either. **The id is better:** an invite can be reset on Campus365
(`/invite/reset`), and then no installed app joins any more until an update. The code is in every APK, so it is no secret: fine for a room that is
open to all. *Revisit when* the room's id is known.

**D-103 (2027-01-02) Everyone who signs in joins the StudyRoom, and a student's history comes back to the phone (F132, asked by the client).**
  - **The join is for every sign-in** (D-101 had it only for accounts made in the app): email, Google, or signed in already when the app is updated (they joined
    without seeing the note: a few testers, at the client's word). In the background, silent, once per account on a phone; being a member is fine. The sign-in page
    says so, as joining shows the student to the members. Who leaves the room is not put back, except after a reinstall or on another phone. The phone keeps a
    one-way mark of each account that joined, no name.
  - **The history comes back:** everything a phone shows (results, reviews, mistakes, streak, readiness, progress) is worked out from what it stores, and
    sign-out wipes that, so a second phone or a new sign-in started empty though course-service had it all. Now the newest 100 mocks and 200 drills (one per paper a
    drill drew from) it lacks are read back with their papers, after each sign-in and launch. A paper the phone had no copy of stays as a download, so its
    mistakes can be practised. Not brought back: an exam or drill left open, saved papers and the chosen target (phone only), and ranked papers whose
    answers are withheld.
  - **Corrections on two phones:** a correction is announced once per account, so a second phone would keep the old key and mark. The listed release is
    compared with the phone's: an attempt on an older one is re-read, with the usual notice.
  - **Bank practice waits on the phone** until handed in (a table of its own, schema 8), also over a restart: replaces D-100's "in memory".
  - **Campus365 keeps none of this:** its StudyRoom analytics count only sets made inside a room with its AI, and no endpoint takes a result from
    another service (D-100's check of all 808). So course-service is the one record of a student's answers.

**D-104 (2027-01-02) A student's performance over everything (F133, asked by the client).**
  - **One summary on course-service** (`GET /me/performance`), worked out from the stored answers each time it is asked: mocks, drills and question-bank practice of
    every course. The app shows it on Progress under the course's own numbers, and the staff console for each student: the same numbers.
  - **Accuracy counts right and wrong only:** blank, held and bonus questions are out, and so are bank questions whose answer is not verified; those are
    still counted as answered, and the page says so. It is never a mark and doesn't touch readiness.
  - **Time:** an untimed drill or practice counts 180 minutes at most (Q-15). **Days** are Bangladesh's: a mock or drill on the day it was handed in, a bank
    practice on the day it reached course-service, so several done offline can count as one day.
  - **A target without mocks** had "practice isn't counted" on Progress; it now shows this summary, or says it needs the internet.
  *Revisit when* students have tens of thousands of answers: then keep the counts.

**D-105 (2027-01-02) Everyone is on the leaderboard, and a student's choices are kept with their account (F134, asked by the client).**
  - **Everyone who has signed in is listed,** with 0 XP until they earn some, by name among equals. Not the demo: it has no account. Console staff only once they
    earned XP in the app. A unit's board stays with those who earned XP for that unit. A student can still leave the boards, as before (D-100).
  - **Campus365's own StudyRoom leaderboard can't show our XP:** it counts only quizzes made inside the room.
  - **Kept with the account:** the target, saved papers, language, light or dark, sheet colour and reminders, as plain text by the app's own names; course-service takes
    no other name.
  - **Only what a student changes while signed in is sent, name by name** (a PATCH; null is "back to the default"). Phones are shared: a setting left by the
    one before is never taken for the next one's. At a sign-in the account's choices replace the phone's; an account that never saved any leaves the phone as it is.
  - **Nothing is lost on the way:** the names still to send stay on the phone, with a one-way mark of whose they are, over a restart and an expired session.
    When the account can't be read at a sign-in (at most four seconds are waited), a choice made meanwhile wins and saved papers are put together. Two phones in
    use at once: the last change wins, and the other phone sees it at its next sign-in.
  - **Not kept:** a mock or drill left open at a sign-out (the app warns first), and the question bank's last filters.

**D-106 (2027-01-02) Which questions students do well and badly on (F135, asked by the client).** Worked out from the answers course-service already stores, no AI, on a console page
"Question insights" and on each student's page. Rules: each student counts once per question, with their **first** answer (a repeat shows memory, not difficulty); the answer is marked
by **today's** key, so a corrected key never shows a good question as hard; questions under review or gone from the current paper are left out, and so is an older release whose
wording or options changed; staff accounts are not counted; a question printed in several papers is counted for each paper apart. No student is named in the questions' figures.
*Scale:* read straight from the stored answers, fine for today's numbers. When it gets slow, a table of first answers filled at submit, and a statement timeout on this page.

**D-107 (2027-01-02) Two ways into the StudyRoom (F136).** The human mailed the room's id beside its invite link. The invite is tried first: an invite is
likely to work whatever the room's settings (assumed; Campus365 doesn't say). That turns D-102's order round, as the id is now there as well. When Campus365 refuses it (it was reset), the id is tried, so installed apps keep joining (D-102's worry). Read from Campus365's
public page on that day: the room is active and free, and had one member, its owner.
A phone remembers every way in it joined by, so adding or changing one doesn't put back a student who left the room.
