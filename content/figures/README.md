# Figures for "figure in the original paper" questions (F106, F107, D-083)

Some question-bank stems say `[চিত্রটি মূল প্রশ্নপত্রে আছে / figure in the original paper]`: the figure is missing from
the page. Such a question is imported as "Figure not available" and never scored, unless a checked figure is here.

- One file per question: `content/figures/<note_code>/<question_id>.png` (or .jpg / .webp), at most 400 KB.
- One entry per figure in `manifest.json`:
  `{"<note_code>": {"<question_id>": {"file": "<note_code>/<question_id>.png", "source": "https://…", "checked": "…"}}}`
  `source` is where the figure was found (an https link); `checked` says how it was matched to the question and its
  options (by eye, against the stem, every option and the key).
- The importer attaches the figure below the bank's own note, scores the question, and names the release with a
  `-f<hash>` suffix (a stored release never changes). A figure the question bank publishes later replaces ours:
  remove the entry then.
- Never edit a question, an option or a key here (Rule A1): only figures.
