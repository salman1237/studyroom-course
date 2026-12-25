# University admission guide (FR-21)

One file per university: `<ID>.json`, where `<ID>` is the university's code as used in course ids (`DU`, `BUET`, …).
The schema is `apps/backend/app/modules/universities/document.py`; `uv run python -m app.importer guide --check` validates
every file, and `uv run python -m app.importer guide` loads them into course-service (all or nothing).

Rules (Q-36):
- Every section (`profile`, `location`, each unit, `halls`, `departments`, each ranking, each route, `living`) names
  its `sources`; each source has a URL and the date it was `checked`. Official circulars and university websites
  first, then Wikipedia or the UGC annual report, then reputable news.
- A fact nobody could source is left out (no null placeholders, no guesses). The app shows "not yet collected".
- Third-party admission portals are only a pointer to where to look: their text is never copied.
- Text a student reads is `{"en": …, "bn": …}`. Costs are whole taka and approximate, dated by their source.
- Dates are ISO (`2027-01-20`); a unit's `session` is `2026-27`.
