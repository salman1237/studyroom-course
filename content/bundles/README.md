# Question-set bundles

Written by the importer (`uv run python -m app.importer import --demo --write-bundles`, F015). One file per set and
release: `<note_code>@<release>.json`. Never edit by hand (Rule A1, hook-enforced). Validated by
`python scripts/check_bundles.py`.
