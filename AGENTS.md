# AGENTS.md

This file is for any coding agent (Claude Code, Codex, Cursor, Copilot, etc.).
The canonical map is **`CLAUDE.md`**. Read it first; it routes you to `docs/`.

## Non-negotiables (summary)
1. Read `PROGRESS.md` at start; update it at end.
2. WIP = 1: one active feature from `feature_list.json`. Move states only with `python scripts/feature.py`.
3. Verify before claiming done: `bash scripts/verify.sh check`, then `python scripts/feature.py verify <ID>`.
4. Demo first: phase `D` only. Phase `P1` stays locked until a human approves the gate.
5. Answer keys are imported, never hand-edited. `held` questions are never scored. Grading rules are shared
   by Python and Dart through `content/grading/golden_cases.json`.
6. Campus365 owns identity. Use only endpoints in `packages/campus365-openapi/openapi.beta.json`.
   No real credentials or tokens anywhere in the repo.
7. Stack: FastAPI course-service (`apps/backend`), Flutter app (`apps/mobile`).
8. Never edit committed migrations, never force-push or rewrite history. Push after each verified commit.

## Layout
```
apps/backend               course-service (FastAPI, PostgreSQL)
apps/mobile                Flutter app (Android, iOS)
content/catalog            subject list, demo set list
content/grading            grading rules + golden cases (shared by Python and Dart)
content/bundles            imported question-set bundles used by the demo and tests
content/fixtures           recorded inputs for importer tests (HTML, JSON)
packages/api-contract      course-service openapi.json (exported, source of truth for the app)
packages/campus365-openapi Campus365 API snapshot (read-only reference)
docs/                      one topic per file (see CLAUDE.md table)
scripts/                   verify.sh, feature.py, review_diff.py, check_*.py
infra/                     docker compose (postgres + course-service)
.claude/                   settings, hooks, skills, sub-agents
```
