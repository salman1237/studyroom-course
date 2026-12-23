# StudyRoom Admission Course

An admission-test prep course for **Campus365 StudyRoom**, for university admission candidates in Bangladesh
(Bangla and English). A **FastAPI microservice** (course-service) plus a **Flutter** app, synced with the
Campus365 API and fed by the Campus365 question bank.

> This repository is set up for building with a coding agent (Claude Code). Start with **`CLAUDE.md`**.

## How to build it with Claude Code
1. On the build machine (VM with Flutter, Android SDK, Docker, uv, Python 3.12, Git):
   ```sh
   git clone <this repo> && cd studyroom-course
   bash init.sh
   ```
2. Open Claude Code in the repo folder and say **`continue`**. It clocks in (reads PROGRESS.md, picks the next feature,
   runs the checks), builds one feature at a time, verifies it, commits and pushes, and keeps going.
3. It works through **P0 setup** and **D demo**, then **stops** and tells you the demo is ready.
4. Show the client the demo using `docs/Demo_Script.md`.
5. If the client approves, open the full app yourself:
   ```sh
   python scripts/feature.py gate P1 --by "<client name>"
   ```
   Then say **`continue`** again. Agents can't open this gate.

## Status at a glance
```sh
python scripts/feature.py status     # progress per phase, active feature, gate
bash scripts/verify.sh check         # static + unit checks
bash scripts/verify.sh all           # everything incl. smoke and e2e (needs Docker and an emulator)
```

## The harness (what each part is for)
| Part | Where |
|---|---|
| Instructions | `CLAUDE.md` (the map), `AGENTS.md`, `docs/` (one topic per file) |
| Tools | `.claude/settings.json` (permissions), `.claude/skills/`, `.claude/agents/` (reviewers) |
| Hard rules | `.claude/hooks/` (dangerous commands, protected files, feature-state guard, stop-gate) |
| Environment | `init.sh`, `Makefile`, `.env.example`, `infra/` (from F003) |
| State | `feature_list.json`, `PROGRESS.md`, `DECISIONS.md`, git history |
| Feedback | `scripts/verify.sh` (3 layers), `scripts/feature.py verify`, `scripts/review_diff.py`, CI |

## External systems
- Campus365 API (beta): `https://betapi.campus365.app` — spec snapshot in `packages/campus365-openapi/`.
- Question bank: `https://publications.campus365.pro`.

Private repository: it contains the client's question content. Do not make it public.
