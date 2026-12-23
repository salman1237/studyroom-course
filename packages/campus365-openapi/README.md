# campus365-openapi

`openapi.beta.json` is a read-only snapshot of the public Campus365 API spec
(`https://betapi.campus365.app/openapi.json`, fetched 2026-12-23: OpenAPI 3.1, 804 paths, Bearer auth).

- Use it to look up paths and schemas instead of guessing (Rule I1). `review_diff.py` fails on Campus365 paths that are
  not in it.
- Refresh: `bash scripts/refresh_campus365_spec.sh` (prints added/removed operations), then review and commit.
