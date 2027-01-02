# Content Pipeline (question bank → course-service → app)

**Read when:** working on the importer, bundles, MathML, subjects or corrections.

## 1. Source
- **Site:** `https://publications.campus365.pro` (Campus365 publication house). The live dashboard lists every
  question set ("note") with its status, quality scores and files.
- **Catalogue:** `GET /data/dashboard_data.json` → top-level keys `generated_at_utc`, `backend`, `links`, `summary`,
  `next_in_queue`, `universities[]`, `source_fidelity_summary[]`, `accuracy_summary[]`, `notes[]`, `reference_library`,
  `events`, `file_catalog`.
- **`notes[]` fields used:** `note_code`, `university_code`, `university_name`, `unit_code`, `unit_label`, `academic_year`,
  `set_label`, `edition_version`, `title_en`, `title_bn`, `subjects_json` (a JSON string), `total_questions`,
  `bonus_questions`, `has_explanations`, `status` (`PUBLISHED` / `UPCOMING` / …), `latest_qa_score`,
  `offline_html_url`, `local_pdf_url`, `updated_at`, `published_at`.
- **`universities[]`:** `university_code`, `name_en`, `negative_marking_default` (DU 0.25, JU 0.2, RU 0.2, others 0.25).
- **Questions:** each set's offline exam page (`offline_html_url`) embeds a JS object `const EXAM = {...}` (valid JSON):

| EXAM field | Meaning |
|---|---|
| `note_code`, `release_version` (e.g. `"v1 (14 Dec 2026)"`) | set id and its release |
| `university_en/bn`, `unit_display_en/bn`, `academic_year_en/bn` | display labels |
| `duration_min`, `negative_marking` | exam rules for this set |
| `language_primary` (`bn`/`en`), `source_en/bn` | language and source line |
| `subjects[]` | subject names, free text |
| `questions[]` | see below |

| question field | Meaning |
|---|---|
| `num`, `id` | position and stable id (e.g. `dua202627_1_01`) |
| `subject` | free text (needs mapping) |
| `q_html` | stem as HTML; may contain MathML `<math>` |
| `svg` | optional inline diagram |
| `options` | `{"A": html, "B": html, "C": html, "D": html}` (may contain MathML) |
| `answer` | `"A"`–`"D"`; `null` only on a held or bonus question (D-018) |
| `explanation` | HTML, may contain MathML |
| `held` | `true` = answer under review → **not scored** |
| `bonus_reason` | optional; bonus question → full mark to everyone |

Observed in DU Unit-A 2026-27 (BN): 90 questions, 15 per subject × 6, 28 with MathML in options, explanations use MathML.

## 2. Catalogue facts (2026-12-23)
- 91 sets listed: 88 published, 3 upcoming. DU Unit-A/B/C/D/FA/IBA, JU Unit-A/D/H (JU has several printed sets per year).
- DU Unit-A has Bangla and English **twin** versions of the same paper (`DU_A_2025-26` and `DU_A_2025-26_EN`, etc.).
- About 7,844 audited MCQs; 7 corrected questions and 222 answers under review on the corrections page
  (`/corrections.html`).
- The summary says 88/102 while the list shows 91 sets. Always count from `notes[]` with `status == "PUBLISHED"`.

## 3. Bundle format (what the app consumes)
`content/bundles/<note_code>@<release_slug>.json`, validated by `scripts/check_bundles.py` against
`content/catalog/bundle.schema.json`.

```jsonc
{
  "schema": "studyroom.bundle/1",
  "note_code": "DU_A_2025-26",
  "release": "v1-2026-12-14",            // slug of release_version
  "source_hash": "sha256:…",             // sha256 of the EXAM JSON as canonical JSON (sorted keys, no spaces)
  "university": {"code": "DU", "en": "University of Dhaka", "bn": "ঢাকা বিশ্ববিদ্যালয়"},
  "unit": {"code": "A", "en": "Science Unit (Unit A)", "bn": "বিজ্ঞান ইউনিট"},
  "academic_year": {"en": "2025–26", "bn": "২০২৫–২৬"},
  "set_label": null,                     // JU: "Set-I" etc.
  "language": "bn",                      // primary language
  "twin_note_code": "DU_A_2025-26_EN",   // the other-language version, if any
  "duration_min": 45,                    // from the set (DU_A 2025-26 is 45 min)
  "negative_marking": 0.25,
  "source": {"en": "…", "bn": "…"},
  "subjects": ["physics", "chemistry", "math", "biology", "bangla", "english"],
  "questions": [
    {
      "id": "dua202526_1_01", "num": 1, "subject": "physics",
      "stem": {"html": "…", "latex_ok": true},
      "options": {"A": {"html": "…"}, "B": {"html": "…"}, "C": {"html": "…"}, "D": {"html": "…"}},
      "answer": "B",
      "explanation": {"html": "…"},
      "svg": null,
      "held": false,
      "bonus_reason": null
    }
  ]
}
```

- **HTML subset after cleaning** (`app/importer/html_clean.py`, D-020): `p, br, b, strong, i, em, u, sub, sup, span,
  table, tr, td, th, ul, ol, li, img` (data URIs only; `td/th` keep `colspan/rowspan`), inline maths as `<tex>…</tex>`
  (display maths as `<tex display>…</tex>`), `<mathml>…</mathml>` for a formula that could not be converted
  (`latex_ok: false`), and inline `<svg>` diagrams (shapes, text, local markers; no scripts, links, styles or external
  `url()`). Every removal goes into the import report; a removal that could change what a student sees (lost text,
  underline, colour or style; an unknown element; an unclosed formatting tag) **refuses the set**: look at it on the
  site, then either list the markup as harmless (with a test) or report it upstream. Harmless: layout-only `style` on
  wrappers, `class`/`id`, event attributes, `div`/`figure` → `<p>`, comments, `script`/`style`. A `<` that starts no
  tag (`0<x<1`) is kept as text. No event attributes, no external URLs in the output.
- **Nulls:** `answer` is null only on a held or bonus question (D-018); `explanation` is null when the source has none.
- **Never change meaning:** text, answer letters and option order stay exactly as in the source (Rule A1).

## 4. Importer (`apps/backend/app/importer`)
```
uv run python -m app.importer catalog                 # print published sets (code, unit, year, set, edition,
                                                      #   questions, bonus, QA score, updated); --file PATH reads
                                                      #   a saved dashboard_data.json instead of fetching it
uv run python -m app.importer import --demo           # import sets in content/catalog/demo_sets.json
uv run python -m app.importer import DU_A_2025-26     # import some of them (demo sets only)
uv run python -m app.importer import --all            # every PUBLISHED set (F051); DB only, never --write-bundles
uv run python -m app.importer sync [--at HH:MM]       # import --all every day at CATALOG_SYNC_AT (UTC, default 21:00)
  options: --dry-run (fetch, check, build; no DB, no files)  --write-bundles (also write content/bundles/)
           --catalog-file PATH (a saved dashboard_data.json; set pages are still fetched)
```

**`--all` (F051, FR-2.4, FR-10.7, D-046).** Every PUBLISHED set of the catalogue: valid sets in catalogue order, then
PUBLISHED entries the catalogue parser rejects (by note code). Each page is fetched and checked first, and its page
language must agree with the catalogue's `edition_version`; a set that fails is reported and the others go on. Each set
lands in a course: a demo set in its `demo_sets.json` course; any other set in course `<university>-<unit>-<language>`
(`JU-A-bn`). A course listed in `demo_sets.json` keeps its title and demo flag; a new target becomes a new course
(`is_demo` false) titled from `content/catalog/course_titles.json` (Q-24), and appears in `GET /api/v1/courses` once it
has a set. Twins: from `demo_sets.json` for a demo set; otherwise exactly one Bangla and one English PUBLISHED set (by
`edition_version`, from the catalogue alone, so a link is stable and runs both ways; a twin that failed to import is not
served and the API reports none, D-024) of the same university, unit, academic year and set label are each other's twin.
A release that is already stored keeps the twin it was stored with (an English version published later doesn't make its
Bangla twin fail every night; the Bangla release links to it from its next release). A PUBLISHED entry the catalogue
parser rejects is listed as FAILED (not skipped), a course id the app can't open fails that set, and a catalogue with no
PUBLISHED set stops the run (exit 2). `--all` refuses `--write-bundles` (§9: only demo bundles are committed) and,
unless `--dry-run`, checks the database before fetching any page. The `import_run.mode` is `all`. A dry run can't see
stored releases, so it may print a twin that the real run replaces with the stored one.

**Daily sync.** `sync` runs `import --all` every day at `CATALOG_SYNC_AT`, waking at least hourly to re-read the clock;
a failed run is reported and the schedule goes on (the next run retries every set). Locally it runs as the compose
service `catalog-sync` (profile `sync`, off by default):
`docker compose -f infra/docker-compose.yml --profile sync up -d --build catalog-sync`.

**Import now (F088, D-071).** A console admin can start the same `--all` run from the console (Content → Import
runs → Import now, `POST /api/v1/admin/import-runs`). It runs inside course-service, in a thread of its own with its
own database connections, and is recorded as an ordinary `import_run` with who started it (`started_by`,
`started_by_username`). **One import at a time:** every real `import` (demo, codes or `--all`, so also each daily
sync) and every Import now holds the PostgreSQL advisory lock `7318462001` on a connection of its own for the whole
run. A second one is refused before it fetches anything: the CLI exits 2 (`ERROR another import is running`), the
console gets 409 `import_running`. A dry run takes no lock. The lock goes with its connection, so a run killed by a
restart or a deploy frees it; the next import that gets the lock closes every unfinished run as `Interrupted` (no run
can be going while it holds the lock). **Progress:** the run's `report.planned` is the number of sets it will import,
and its counts and `report.sets` are saved after each set, so the console's run page (which re-reads it every 4 s
while it goes) shows "n of m sets done". A run that stops before its first set (no PUBLISHED set, the catalogue
can't be fetched) is finished at once with `report.aborted` and the reason in `report.error`; a run stored after the
request had already given up (a slow database) is closed at once as `NotStarted`. If the job answers just as the request
times out, exactly one side wins: the request cancels the hand-over only if the job hasn't answered yet (then the
job starts nothing); otherwise the request answers with the run. The console's button is off, and a run shows
"Running" and is followed, only while the server says `import_running` (the lock is held in this database, read
from `pg_locks`); an unfinished run otherwise shows "Didn't finish" until the next import marks it Interrupted.

**Import log (F089, D-072).** Each run's `report.sets` keeps, per set, everything the command line prints for it: the
outcome, release, counts, course and twin, every maths fallback and HTML removal (question id, field, detail), the
re-grade counts and reasons, and the ERROR/WHY/FIX of a set it didn't import; `report.withdrawn` and
`report.withdrawal_refused` keep the withdrawals. The console shows that as the run's **Importer log** (filter by note
code, problems only), and `GET /api/v1/admin/papers/{note_code}/imports` reads one paper's lines across all runs. The
report holds question content and release names only, never a student's data.

**Withdrawn sets (F079, Q-25, D-063).** After the sets are imported, `--all` hides every stored PUBLISHED set that the
catalogue no longer publishes: it takes the catalogue's status, or `WITHDRAWN` when it is gone from the catalogue
(`app/importer/withdraw.py`). Every course-service read shows only PUBLISHED sets, so it leaves the course lists and
practice; nothing is deleted, attempts and results stay, and the bundle route still serves a stored `?release=` of it
to a learner with an attempt on that set. A set published again is imported as usual and is PUBLISHED again. Left
alone: a set whose catalogue entry is invalid (unknown status), every set when an invalid entry has no readable note
code, and a set whose page fails this run (still PUBLISHED in the catalogue). `--catalog-file OLD.json` withdraws the
sets published after that file (the next sync from the live catalogue brings them back). Refused (exit 1, nothing hidden): more than half of the stored PUBLISHED sets and more than 5 in one
run, likely a truncated catalogue; `import --all --allow-mass-withdrawal` does it anyway. Each run's report lists
`withdrawn` and `withdrawal_refused` (also set, exit 1, when the database refuses the change); a dry run reads no
database and lists none. The daily sync never passes `--allow-mass-withdrawal`. Re-grading attempts after a new release is F052 (FR-16).

Per set it prints the outcome (`imported`, `new_release`, `unchanged`, `made_current`; `checked` in a dry run; `FAILED`
with ERROR/WHY/FIX on stderr), the release, counts, and every maths fallback and HTML removal. Exit code 0 when every
set passed, 1 when any set failed (the others are still imported; a set whose DB part committed but whose bundle file
could not be written counts as failed), 2 when the run could not start (bad arguments, `demo_sets.json`, catalogue, or
the database probe). An unexpected error (a bug) stops the run with a traceback; its `import_run` row is still completed
with `aborted`. Each real run stores an `import_run` row: `report` = `{dry_run, write_bundles, aborted, sets:
[{note_code, outcome, release, questions, held, bonus, latex_fallbacks, html_removed, bundle_file, course_id,
twin_note_code, error, error_kind}], withdrawn, withdrawal_refused}` (each printed line also names the course and
the twin). `error_kind` says why a set wasn't imported (F082): `content` (the checks refused the page, or it would
change a stored release), `fetch`, `store` (the database refused it or a re-grade failed), `file` or `bug`; the
admin console shows `content` as refused and the rest as failed. Runs recorded before it have no `error_kind` and
are not split. `demo_sets.json` gives each set its
course (checked against the set's university, unit and language) and its twin (must be a published catalogue set; it
need not be a demo set). Changing a twin, or changing the importer, for a release that is already imported is refused: a
release is immutable (D-021). Before importing, the CLI checks that the database is reachable and migrated to the latest
revision (exit 2 otherwise).
Steps per set:
1. Fetch the catalogue entry; skip unless `status == "PUBLISHED"`.
2. Fetch `offline_html_url`. **It is a relative path** (e.g. `files/publications/University_of_Dhaka/...html`):
   URL-encode it and join it with `PUBLICATIONS_BASE`. Find `const EXAM = ` and parse the balanced JSON object
   (don't `eval`). Test fixtures: `content/fixtures/publications/DU_B_2025-26.offline.html` (no maths) and
   `DU_A_2025-26_EN.offline.html` (295 `<math>` elements).
3. Validate (`app/importer/exam_html.py`): `len(questions) == total_questions` (held and bonus included); bonus count
   == `bonus_questions`; `num` exactly 1..n (a page that lists them out of order is put in number order, each
   question unchanged, and the report says "questions sorted by number", F102, D-083; a gap or repeat refuses it;
   the site itself lists such a page grouped by subject tag, so the app's order differs from the site's, not the
   paper's. `source_hash` is of the page as listed: if the bank later only re-orders a page under the same
   `release_version`, the store refuses it as "different content", although the bundle would be the same);
   unique ids; an older-format page with neither `release_version` nor any `held` flag is read with the human's
   defaults (F103, D-083, `content/catalog/old_format.json`): not held, a question with no answer as bonus with that
   file's reason, release "v1 (<the catalogue's update date>)", noted in the report (a page missing only one of the
   two is refused; a new update date with the same page makes a second, identical release); option keys exactly A, B, C, D in order, or A-E on a five-option question (F105, D-083; a paper may mix both; the
   bundle writes `options.E` only there, and `answer`/`accepted` must be among the question's own options); every `answer` in
   A–D, or `null` on a held/bonus question only (D-018), or a comma-separated list of distinct options ("A,B,D", F104,
   D-083): any of them is right, the bundle keeps the first as `answer` and all of them as `accepted` (absent from a
   one-key question, so its bundle is written as before; the page can't send `accepted` itself). Any mismatch aborts
   that set with `ERROR / WHY / FIX` listing every problem.
   **Shown but never scored (F106, D-083):** a stem holding the bank's note `<small>[চিত্রটি মূল প্রশ্নপত্রে আছে /
   figure in the original paper]</small>` (that `<small>` is unwrapped, its text kept; any other `<small>` is still
   refused), a lone "Blank" option E, or a question on `content/catalog/not_scored.json` (reviewed; `display_broken`:
   its fields are kept as they come, lossy steps included) gets `not_scored` in the bundle and the report says so. A
   checked figure in `content/figures/` (README there; png, jpg, webp, or an .svg stored already clean, which the
   importer inlines only if its cleaner would leave it unchanged, F107) is attached below the note and scores the
   question again; the release then carries a `-f<8 hex>` suffix so a stored release never changes. The bank's own
   figure (a question `svg` or an image in the stem) always wins. `scripts/check_figures.py` checks the folder.
4. Convert MathML → LaTeX (§5) and clean the HTML (§3).
5. Map subjects (§6).
6. Build the bundle, compute `source_hash`, validate it against the schema.
7. Upsert `question_set` + `question` rows in one transaction. Same `note_code` + same `source_hash` → no-op.
   A new release → new `question_set_release` row; the previous release is kept for attempt history. The same
   release with a **different** `source_hash` is refused (a release is immutable; the source must publish a new
   `release_version`), and so is an importer change that would build a stored release differently. `negative_marking`
   with more than 2 decimals is refused (the column is `numeric(4,2)`).
8. With `--write-bundles`, after the set's transaction commits, write the bundle file (pretty JSON, UTF-8, sorted
   keys) and remove that set's older release file, so `content/bundles/` holds the current release of each set.

**Catalogue parsing** (`app/importer/catalog.py`): a broken top level (no `notes[]`/`universities[]`, a duplicate
`note_code` or `university_code`) fails the run; one invalid note (bad `subjects_json`, a PUBLISHED set without
`offline_html_url` or questions, a URL that is not a relative path, an unknown or invalid university) is skipped and
listed on stderr, so it never blocks the others. `University.negative_marking_default` is only a fallback: scoring uses
each set's own `negative_marking` (Rule A3).
The release (`release_version`) is not in the catalogue: it comes from the set page (step 2).

**Network etiquette** (`app/importer/fetch.py`): one request at a time, a 1 s delay between set pages, `User-Agent: studyroom-course-importer`,
and retries with backoff on 5xx only. Tests never hit the network: they use `content/fixtures/publications/`.

## 5. MathML → LaTeX
- Convert each `<math>` element to LaTeX; wrap it as `<tex>…</tex>`.
- If conversion fails or produces invalid LaTeX (the importer test renders it through a LaTeX sanity check), keep the
  original MathML inside `<mathml>…</mathml>` (same elements, text and presentation attributes; the HTML cleaner drops
  `class`/`id` and writes character references as characters), set `latex_ok: false` on that field, and count it in the import report.
  The app shows a `latex_ok: false` field through a fallback renderer (Mobile_Guidelines §6).
- Golden cases: `content/fixtures/mathml/*.xml` → expected `.tex`. Add a case for every bug you fix.
- Converter: `app/importer/mathml.py` (D-019). It emits only `ALLOWED_COMMANDS` (all render in `flutter_math_fork`);
  anything outside its element, attribute and symbol tables fails safe (`latex_ok: false`). A Bangla *word* inside a
  formula fails too (the renderer can't shape it); a single Bangla letter becomes `\text{…}`. A bare `<` in `<mo>`
  (invalid XML in the source) is escaped before parsing. A field's formula whose only fault is elements left open
  right before `</math>` (`…<mn>141</math>`, older pages) is closed there as browsers do and counted in the report
  (F103, D-083, the human's answer; `mathml_to_latex` itself stays strict, golden case 22); nothing else is repaired.
- Layout and line breaks (F101, D-083): text *between* elements, NBSP indentation included, is ignored (MathML Core,
  as Chromium renders it, draws no text outside token elements; this can only remove spacing, never a glyph); other
  stray text fails. `<mspace linebreak="newline"/>` as the first or last child of `<math>` draws nothing (browsers
  ignore `linebreak`) and is dropped; any other line break fails (JU_A_2017-18_S1 Q15: a matrix row in
  broken LaTeX; that set waits for F106, D-083).
- A golden case is `<name>.xml` with either `<name>.tex` (expected LaTeX) or `<name>.fail` (expected failure reason).

## 6. Subjects
`content/catalog/subjects.json` maps every subject string seen in the catalogue to one `subject_id` with labels:
`physics, chemistry, math, biology, bangla, english, gk, ict, general_science, accounting, business_org, finance,
marketing, production_management_marketing, …`. An unknown subject string makes the import fail with a FIX telling
you to add it to the map (and to ask the human if its meaning is unclear). JU C (F101, D-083) names a General
Knowledge section after a department (`General Knowledge - Philosophy (দর্শন)`, `- Fine Arts`, `- Media` …): every
such topic maps to `gk`, except `- Bangladesh Affairs` and `- International Affairs` (`gk_bangladesh`,
`gk_international`) and `- Science` (`general_science`, the human's answer). `Economics` (JU B) is its own subject.

**Normalise Unicode to NFC before every comparison.** The same Bangla word arrives in different forms: in
`DU_A_2025-26_EN` the question subject `রসায়ন` uses `য়` (U+09DF) while the catalogue uses `য` + `়` (U+09AF U+09BC).
They look identical but don't match as raw strings. Question subjects may also differ from the catalogue's
`subjects_json` (e.g. `উচ্চতর গণিত (Higher Mathematics)` vs `উচ্চতর গণিত (Mathematics)`), so map each question's own
`subject`, not the set-level list. Question text and options are stored as received (no normalisation of content,
Rule A1); only lookup keys are normalised.

Fixture facts worth a test: `DU_B_2025-26` has 60 questions, 45 min, 2 held; `DU_A_2025-26_EN` has 90 questions,
**45 min** (not 90), release `v2 (13 Dec 2026)`, 4 held.

## 7. Topics (P1)
Questions have only a subject. Topic tagging (NCTB chapter) is a P1 pipeline using the publication house's indexed
reference textbooks, with a teacher's check. Not in the demo.

## 8. Corrections (P1)
A changed `release_version` means answers or text changed. The importer stores the new release, finds questions whose
answer/held/bonus changed, re-grades stored attempts on those questions (server), and the app shows "An answer in
<set> was corrected; your mark changed from X to Y".
**F052 (D-047).** When `store_set` reports `new_release` or `made_current`, the importer calls the corrections service
in the same transaction (`app/modules/corrections/service.py`); every run calls it for each stored set, so an attempt a
release raced past (or a failed re-grade left) is taken by the next run, and an unexpected re-grade error fails that
set alone (rolled back). An attempt on another release is re-graded onto the current one only when the releases are
comparable (`app/domain/corrections.py`: the same question ids and negative marking, and every corrected question's
stem, options and figure word for word the same, so the student's letter still means what they saw), a corrected
question is among the questions it was graded on, and no question it answered reads differently. Its choices are kept; outcomes, counts, by-subject results,
mark and percent are graded again with the current key and negative marking; the attempt moves to the current release
and an `attempt_correction` row keeps the mark before and after. Other attempts stay as they are. Each set's line
reports `re-graded n attempt(s), not comparable n, failed n`, with a `not re-graded` line per reason. An attempt that
arrives later on an older release is re-graded at submit.
The app (`lib/features/result/data/correction_sync.dart`) asks `GET /me/corrections` after its queued attempts are
sent (launch, sign-in, resume, each hand-in). For each listed attempt on the phone it reads the attempt back, fetches
the bundle of the release it is now on (`?release=`), and replaces the stored result and the exam's paper (review
and the subject figures then use the corrected key with the same answers); a mock whose mark changed gets a Course home
notice. Then it marks the corrections seen. An attempt not on this phone is marked seen; one still queued waits.

## 9. Rights
The question bank belongs to Campus365 (the client). Bundles in `content/bundles/` are committed **only for the demo
sets** and this repository stays **private**. Never publish bundles or this repo publicly without the client's
written OK.

## 10. University admission guide (P1, F074-F075)
Not question content: facts about universities for the guide (FR-21). One file per university in
`content/universities/<ID>.json` (rules: `content/universities/README.md`; schema: `app/modules/universities/document.py`).
`uv run python -m app.importer guide --check` validates every file (also a `verify.sh check` step);
`uv run python -m app.importer guide` makes `guide_university` hold exactly those universities, in one transaction,
or nothing if any file is invalid (a load of no files is refused unless `--allow-empty`; explicit nulls are refused:
leave an unknown fact out). Every section cites its sources with the date checked (Q-36); third-party
portals are never copied. The admin console's University guide section (F086) and the F077 page (`/admin/guide`) edit the same documents in the database, validated
the same way; a university saved there is marked (`edited_at`) and the next `guide` load leaves it as the admins left it
(reported as "kept"), unless `--replace-panel-edits`, which writes the files' version (and drops universities only the
panel added). To keep a panel edit for good, copy it into the university's file (the panel's history holds the saved
document).
`python scripts/check_universities.py` (also runs the validator; `verify.sh check` runs it with `--no-schema`) checks what the
schema can't: every public university is there, the main tests have the expected admission test (own, GST cluster,
agricultural cluster), no source is a third-party admission portal, and it warns on sources older than 400 days and
on untranslated Bangla names, short names and addresses. F075 data: 62 public and 108 private universities, 2026-27
admission units for DU, RU, JnU, RUET and BUP (2026-12-25). The other tests show "not yet collected" until an
admin fills them in the panel (Q-37, D-058).

## 11. The question bank from the client's master SQL (P1, F110, D-084)
A second source beside the publications site: one `.sql` file the client gave on 2026-12-31 (88,797,416 bytes, not in git:
`campus365_bd_university_admission_2015_2026_master.sql`); since F124 (D-096) the whole archive of the client's v2.3 delivery,
`campus365_bd_university_admission_all_years_1988_2026_master.sql` (126,407,570 bytes). It fills the `bank_*` tables and nothing else: papers students
take for marks still come only from §1-§9.

```bash
uv run python -m app.importer bank FILE --dry-run   # read, check, count; no database
uv run python -m app.importer bank FILE             # replaces the whole bank in one transaction; safe to run again
uv run python -m app.importer bank FILE --originals ZIP   # the same, with keys and maths from the original papers
```

- The file runs in a temporary SQLite database that may not attach another file or set a pragma.
- **Every row is stored as given**: the columns the app needs, and the file's whole row in `raw`. What it claims is not
  trusted: it calls answers found on one web site "verified". When in doubt a question is kept back.
- **`verified`**: only when Campus365's own publication gives this key (`gold_drive_publication` in the cross-checks) and
  one of Campus365's papers has the question, and the file's own note doesn't say the key was matched from a web archive.
  Every other ready question is for practice only, always with "answer not
  verified yet" (the human, 2026-12-31).
- **`problems`** (any one: never shown):
  - `no_answer`: no single key A-D (a key E too: the file has no fifth option), or the file's note says two
    options are right or none is; `held`: by the file or by our own paper.
  - `key_misjoined`: in 31 papers the file joined keys by question number alone, so every section's question 6 has the
    last section's key ("start codon: UAG", explained with ecotourism). Found by rule: different questions with one
    number in one paper have equal keys in 60% or more of the pairs (by chance a quarter).
  - `answers_disagree`: a cross-check of the file names another answer. `differs_from_our_key`: our paper has the same
    question and options with another key; ours is the one that counts.
  - `reviewed`: read by eye and wrong in a way no rule sees (`_KEPT_BACK` in the importer).
  - `option_missing`, `options_equal`, `unreadable` ("[?]"), `figure_missing` (the file names pictures but doesn't carry
    them), `context_missing` (a passage or an underline that isn't there).
  - `maths_flattened`: "1 3" for a third, "k m s -1", "4.13x1016", LaTeX without its dollar signs; and in papers whose maths was MathML,
    every science question whose options are bare formulas, as a lost root ("58" for the root of 58) can't be seen. Fourteen
    read and solved by hand are exempt from this last rule (`_READ_WHOLE`, D-096).
- An explanation is stored only when somebody wrote it for that question: not the template "study cards", not the makers'
  notes ("own solve agrees"), not one text shared by different questions.
- `in_papers`: a current release of ours has the same stem and options (letters and digits compared).
- A file with less than half of the stored questions is refused (`--allow-shrink`); the load takes the import lock.

### Keys and maths from the original papers (F113, D-085)
`--originals gold_drive_publications_extracted_snapshot.zip` (Drive, folder `12_Admission_Database_Pipeline`; 28,123,641
bytes, not in git). Read in memory only (`app/importer/originals.py`): 217 papers as `questions.json` + `keys.json` (one
row per subject and number: key, state, proof) and 136 offline exam pages, 28,903 questions.

- A bank question takes from an original of **its own papers** (the file each appearance names) with the same stem; the
  same stem over other options is another question. The key row must repeat the start of its question, or it is not used.
- `verified`/`changed` → `verified`. `solved` (no printed key) → ready, not verified. `held` in any of them, or two different
  answers → kept back. Several accepted options → `accepted`, any of them is right. A formula the source itself broke
  ("10^{-} 5") → `maths_flattened`. The importer never works out a key.
- `answer`, `options` and `content` then come from the original and `restored_from` names it; `key_raw` and `raw` keep
  what the SQL said. Its passage comes along. A picture is still missing (`figure_missing`).
- `content` is what the app draws (`app/importer/bank_content.py`): escaped text or the page's cleaned HTML, `$...$` as
  `<tex>`, `__words__` underlined, "m^2" raised. A text that can't be drawn as written → `not_drawable`. Every formula of
  the ready questions was parsed with the app's own renderer on 2026-12-31.

- **In which tests a question came (F120, D-092).** The load marks each appearance `same_question` and `tagged`
  and counts `times_asked` (`app/importer/same_question.py`, `app/domain/sittings.py`), and prints the listings it took as
  one test: read the new ones. After a deploy with migration 0019, load the bank again before the app offers the choice:
  until then every question counts as asked once. It needs `--originals`: without the papers a question like
  "Choose the correct sentence:" that the SQL names for several tests is shown with none.

## 12. Papers of our own file (P1, F115, D-089)
Twelve past papers the site hasn't published come from Campus365's own file, `gold_drive_publications_extracted_snapshot.zip`
(not in git): RU A 2023-24 groups 1-4, RU B 2023-24, RU A 2025-26 groups 1-2, GST C 2020-21, and (F122, D-093) RU A 2020-21
groups 1 and 3, RU B 2020-21 groups 1 and 2. Chosen because each is
complete, every key was checked by Campus365 (`keys.json`), and its exam's time and marking are known.
**Each session has its own marking**: RU took off 0.20 per wrong answer in 2020-21 and 0.25 in 2023-24. Never copy a rule from
another year, nor from the data team's rules sheet (its links are only front pages): find the page that says it.
- **List:** `content/catalog/file_papers.json`: where each is in the ZIP, its labels, time, negative marking, mark per right
  answer, and where those rules were found (`rules_source`, shown to the student; `rules_url`, for us).
- **Build:** `python -m app.importer papers --originals ZIP` → `content/file_papers/<note_code>@v1.json`, committed, never edited
  by hand. Words, order and keys are the file's. A passage stands before each of its questions. A word the question calls
  underlined is marked only when the makers' note names it and the stem has it once.
- **Keys:** `verified` and `changed` count; `held` stays under review (its key and note aren't shown); `solved` (no key was
  printed) refuses the paper. Several right options stay several.
- **Doubts:** an unreadable place (`[?]`), a doubt in the makers' notes, a missing figure or underline refuses the paper unless
  the question is on a reviewed list: `not_scored.json` (shown, never scored) or `read_and_accepted` (the right option is clear).
- **Explanations:** the makers' proof without its opening words on how the key was checked; one that still speaks of their
  sources ("Book B", "S1 marks A") isn't shown.
- **Import:** every `import --all` stores them beside the site's papers (courses `RU-A-bn`, `RU-B-bn`, `GST-C-bn`) and the
  withdrawal step leaves them alone. A paper is left to the site once the site has published it (one it only announces isn't). One taken off the list is withdrawn.
- **Held back by us:** `under_review` lists questions whose key the content review doubts, each with why; they are stored as
  held, without their key or explanation. `no_explanation` lists proofs that are wrong in a detail. No key is ever changed by us.
- A changed paper needs a new `release` in `file_papers.json`: a stored release is immutable.
