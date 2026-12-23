---
name: import-question-set
description: Import or re-import question sets from the Campus365 question bank (publications.campus365.pro) into course-service and content/bundles, or change the importer. Use for any importer work, a new demo set, a parse failure or an unknown subject.
---

# Import question sets

Read first: `docs/Content_Pipeline.md` (all of it) and Rules §A.

## Importing
1. Dry run first: `cd apps/backend && uv run python -m app.importer import --demo --dry-run`. Read the report: counts,
   held, bonus, `latex_ok: false` fields, unknown subjects.
2. Unknown subject → add the exact string (any form; lookups are NFC-normalised) as an alias in
   `content/catalog/subjects.json`. If its meaning is unclear, ask the human; don't guess a mapping.
3. Real import: `uv run python -m app.importer import --demo --write-bundles` (needs the DB up and internet).
4. `python scripts/check_bundles.py --require-demo`, then `bash scripts/verify.sh sync`.
5. Run the `exam-content-reviewer` sub-agent on the new bundles (fidelity spot-check against the source).
6. Commit the bundles with the importer change that produced them. Never edit a bundle by hand (hook-enforced).

## Changing the importer
- Add a recorded fixture for the case you're fixing to `content/fixtures/publications/` (new file; recorded ones are
  frozen) and a test that fails before the fix.
- Parse `const EXAM = {...}` as balanced JSON; never `eval`. Resolve `offline_html_url` against `PUBLICATIONS_BASE`.
- Never change question text, option order or answer letters. Only lookup keys are normalised.
- Be polite to the site: one request at a time, a 1 s delay, retries only on 5xx.
