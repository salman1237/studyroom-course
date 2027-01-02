# campus365-openapi

`openapi.beta.json` is a read-only snapshot of the public Campus365 API spec
(`https://api.campus365.app/openapi.json`, the main server's, given by the human on 2027-01-02: OpenAPI 3.1, 808 paths, Bearer auth; the file keeps
its old name). Against the beta one of 2026-12-23: 4 paths more, none gone, and nothing the app uses has changed.

- Use it to look up paths and schemas instead of guessing (Rule I1). `review_diff.py` fails on Campus365 paths that are
  not in it.
- Refresh: `bash scripts/refresh_campus365_spec.sh` (prints added/removed operations), then review and commit.
