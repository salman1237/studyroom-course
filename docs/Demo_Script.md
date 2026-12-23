# Demo Script (for the client)

**Read when:** preparing, checking or presenting the phase D demo. The human walks through this on a real Android phone
before approving F046 and the gate.

## Before the meeting
1. `bash scripts/verify.sh all` is green on the build VM (with the physical phone or an emulator attached for e2e), and
   every mobile feature has a device check line in PROGRESS.md (`docs/Testing_Standards.md` §9).
2. course-service is reachable from the phone (local network or a temporary staging host). Bundles for the demo sets are imported:
   `cd apps/backend && uv run python -m app.importer import --demo`.
3. Install the demo APK (`docs/Mobile_Guidelines.md` §8). Sign in once with a Campus365 **test** account on the beta API.
   Don't use a personal account in front of the client.
4. Turn on airplane mode once, open a downloaded set, and confirm it still works.

## The walk-through (about 10 minutes)
| # | Show | Say |
|---|---|---|
| 1 | Sign in with Campus365 (or **Try the demo**) | "Students use the same Campus365 account." |
| 2 | Choose **DU → Unit-A → Bangla** | "Each target is a course." |
| 3 | Course home: readiness "—", Continue, shortcuts | "Readiness appears after the first mock." |
| 4 | Past papers: years, Bangla/English twins, counts, negative marking | "Real past papers from the Campus365 question bank." |
| 5 | Start a paper: the rules sheet (e.g. 45 min, −0.25 for DU Unit-A 2025-26) | "Timing and marking follow each university." |
| 6 | Answer a few, flag one, clear one by tapping again, open the OMR sheet | "Like the real OMR." |
| 7 | Close the app completely, reopen | "Nothing lost; the timer kept running." |
| 8 | Submit → result: mark, right/wrong/blank, subjects, time | "Instant result, then confirmed by the server." |
| 9 | Review: wrong answers with explanations, maths rendered, a held question badge | "Every answer explained." |
| 10 | Practice: a 10-question Physics drill with instant explanations | |
| 11 | Progress: subject accuracy, readiness | |
| 12 | Leaderboard (signed in) | "Shared with Campus365 Study Room." |
| 13 | Switch to বাংলা and dark mode | |
| 14 | Airplane mode → open a downloaded paper | "Works offline." |

## Limits to state honestly
- Demo content only (a few sets); the full app imports every published set.
- No ranked mode yet (answers are on the phone in the demo).
- Course activity doesn't yet earn Campus365 XP (needs an API from the Campus365 team).
- No payments, doubts or CampusMate yet. Android only.

## After the meeting
- Write the client's feedback into `DECISIONS.md` (dated) and new or changed items into `docs/Roadmap.md`.
- If approved: `python scripts/feature.py gate P1 --by "<client name>"` (human only). Then say **"continue"** to Claude.
