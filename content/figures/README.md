# Figures for "figure in the original paper" questions (F106, F107, D-083)

Some question-bank stems say `[চিত্রটি মূল প্রশ্নপত্রে আছে / figure in the original paper]`: the figure is missing from
the page. Such a question is imported as "Figure not available" and never scored, unless a checked figure is here.

- One file per question: `content/figures/<note_code>/<question_id>.png` (or .jpg / .webp / .svg), at most 400 KB.
  An .svg is stored already cleaned (the importer refuses one its cleaner would change: no script, link, image,
  foreign object or event attribute); a raster file must be what its name says.
- One entry per figure in `manifest.json`:
  `{"<note_code>": {"<question_id>": {"file": "<note_code>/<question_id>.png", "source": "https://…", "checked": "…"}}}`
  `source` is where the figure was found (an https link); `checked` says how it was matched to the question and its
  options (by eye, against the stem, every option and the key); `from` (optional) names the question it was taken
  from, e.g. the same question in the paper's other-language version.
- `python scripts/check_figures.py` checks all of this (also run by `scripts/verify.sh check`).
- First figures (F107, 2026-12-28): four from the bank's own English twins (DU_A_2015-16 Q50, DU_A_2016-17 Q18,
  DU_A_2018-19 Q2 and Q21) for DU_A_2015-16_BN Q59, DU_A_2016-17_BN Q25, DU_A_2018-19_BN Q13 and Q17. A web search
  found no reliable source for the other 16 scored "figure missing" questions (JU B/C/D/H and two DU Bangla papers);
  they stay "Figure not available".
- The importer attaches the figure below the bank's own note, scores the question, and names the release with a
  `-f<hash>` suffix (a stored release never changes). A figure the question bank publishes later replaces ours:
  remove the entry then.
- Never edit a question, an option or a key here (Rule A1): only figures.
