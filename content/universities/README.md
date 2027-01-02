# University admission guide (FR-21)

One file per university: `<ID>.json`, where `<ID>` is the university's code as used in course ids (`DU`, `BUET`, …).
The schema is `apps/backend/app/modules/universities/document.py`; `uv run python -m app.importer guide --check` validates
every file, and `uv run python -m app.importer guide` loads them into course-service (all or nothing).

Rules (Q-36):
- Every section (`profile`, `location`, `campus`, each unit, `halls`, `departments`, each ranking, each route, `living`) names
  its `sources`; each source has a URL and the date it was `checked`. Official circulars and university websites
  first, then Wikipedia or the UGC annual report, then reputable news.
- A fact nobody could source is left out (no null placeholders, no guesses). The app shows "not yet collected".
- Third-party admission portals are only a pointer to where to look: their text is never copied.
- `campus` (F126): `intro`, `facilities` and `directions` in a few words, without claims nobody can check ("top", "#1").
- Text a student reads is `{"en": …, "bn": …}`. Costs are whole taka and approximate, dated by their source.
- Dates are ISO (`2027-01-20`); a unit's `session` is `2026-27`.
- `short_name` and `profile.admission_test` are left out when no source gives them. `name.bn` repeats the English
  name until a Bangla name is sourced (`check_universities.py` counts these).
- Ids: public universities use their usual code (`DU`, `BUET`; course ids use the same code); private universities
  `P-` and their initials (`P-NSU`), a digit added when two collide.
- An institution's published role address (`helpline@`, `admission@`, `info@` … on `.ac.bd`, `.edu.bd`, `.gov.bd`,
  `.edu`) is allowed in an `"email"` field here and only here; never a person's address.
- `python scripts/check_universities.py` checks coverage (every public university, the main tests' admission test,
  no third-party portal as a source), then runs the schema validator; `--no-schema` skips the latter.
