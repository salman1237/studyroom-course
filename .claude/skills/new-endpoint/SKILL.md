---
name: new-endpoint
description: Add or change a course-service (FastAPI) endpoint the project's way - layers, schemas, Campus365 auth dependency, error envelope, tests, OpenAPI contract. Use whenever a task adds or changes a route.
---

# New course-service endpoint

Read first: `docs/API_Design.md` (conventions + catalogue), `docs/Rules.md` §D and §B.

1. **Catalogue:** add or adjust the row in `docs/API_Design.md` §2 (method, path, auth, phase, feature id).
2. **Test first:** `apps/backend/tests/modules/<module>/test_<thing>.py`
   - happy path; 401 without a token; 401 with a token Campus365 rejects (respx returns 401 for `/api/v1/auth/me`);
     503 when Campus365 times out; 404; 422; 409 if stateful (idempotency).
   - privacy: the response has no fields outside the schema; no token, email or answers in captured logs.
3. **Schemas** `modules/<module>/schemas.py`: Pydantic v2; inputs `ConfigDict(extra="forbid")`; marks and percents as
   decimal strings; localized labels as `{en, bn}`.
4. **Repo** `repo.py`: SQLAlchemy 2.0 `select()`; returns ORM objects to the service only.
5. **Service** `service.py`: business rules; raises domain errors (`NotFound`, `Conflict`) that `core/errors.py` maps to
   the envelope. Grading calls `app/domain/grading.py`, never inline maths.
6. **Router** `api.py`: thin; `learner = Depends(current_learner)`; `Depends(get_service)`. No session/model imports.
7. Register the router in `app/main.py` under `/api/v1`.
8. Run: `cd apps/backend && uv run pytest tests/modules/<module> -q && uv run mypy --strict app && uv run ruff check .`
9. **Contract:** `bash scripts/verify.sh contract`; commit `packages/api-contract/openapi.json`, then update the app's
   course-service client to match.
