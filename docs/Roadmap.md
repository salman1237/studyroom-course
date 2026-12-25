# Roadmap

**Read when:** planning, or deciding whether something is in scope.

## Scope rule
Build **only** what the current phase lists. Ideas go to "Future" below and are not built without a new decision.

## Phases and the demo gate

| Phase | Goal | Who opens it |
|---|---|---|
| **P0 Setup** | runnable repo: backend skeleton, DB, compose, Flutter skeleton, contract export, CI | open now |
| **D Demo** | a working demo the client can hold: sign in with Campus365 (or guest), choose DU Unit-A, take a real past paper as a timed mock, see the result, review with explanations, drill a subject, see progress and the Study Room leaderboard | open now |
| **Demo gate** | the client tries the demo (`docs/Demo_Script.md`) and approves | **human only**: `python scripts/feature.py gate P1 --by "<name>"` |
| **P1 Full app** | ranked mocks, every target, corrections re-grading, mistakes, flash cards, XP sync, doubts/CampusMate, access & payments, reminders, release | after the gate |

`feature.py start` refuses any P1 feature until the gate is approved. Agents can't approve it (permission deny + hook).

## Phase D: what "done" means
- All `P0` and `D` features `passing`; `bash scripts/verify.sh all` green on the build VM (with the physical phone or an emulator for e2e); every mobile feature installed and checked on
  the physical phone (`docs/Testing_Standards.md` §9).
- A demo APK installed on a real Android phone; the `manual:` demo feature (F046) approved by the human after walking through
  `docs/Demo_Script.md`.
- The redesign (F047-F049, F068-F072, added 2026-12-24 at the human's request): every screen in the Campus365 web's
  look, as approved on the design canvas (D-045). It belongs to phase D, so the P1 gate waits for it; F072 is the
  human's check of the redesigned app on the phone.
- Demo content: the sets in `content/catalog/demo_sets.json` (DU Unit-A Bangla + English, and one Bangla-only target).
- Known demo limits, said out loud in the demo: answers ship inside bundles (no ranked mode), no XP sync to Campus365,
  no payments, no doubts/CampusMate, Android only.

## P1: indicative order (after approval)
1. Ranked mocks (server-only answers) and data deletion.
2. Import every published set; scheduled sync; corrections re-grading (FR-16).
3. Fix my mistakes, flash cards.
4. XP/activity sync to Campus365 (needs Q-02 answered by the Campus365 backend team).
5. Doubts and "Explain with CampusMate" (Q-08, Q-09).
6. Access and pricing (Q-03).
7. Reminders, analytics with consent, crash reporting.
8. Release: signing, store listing, privacy policy, iOS build.
9. Admission Aid (human request 2026-12-25): the new name and the Campus365 logo (F073); the university admission
   guide: course-service data and API (F074), the collected data (F075), the app's Universities section (F076), the
   admin panel (F077).

## Future (not planned; each needs a decision)
- Topic tagging and topic drills (needs teacher review)
- Live battles between students
- The 3D library / map from the separate `campus365-studyroom` prototype
- Offline-first sync of progress across devices beyond attempts
- Web version of the course
