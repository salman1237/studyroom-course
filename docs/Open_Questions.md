# Open Questions

**Read when:** a requirement is ambiguous. Check here **before guessing**.
- **ASSUMED** → the default is pre-approved: build it, and keep the code easy to change.
- **OPEN** → don't build what depends on it. `python scripts/feature.py block <ID> "Q-nn"`, note it in PROGRESS.md, move on.
- Answered → move the answer into the right doc and DECISIONS.md, then mark it **ANSWERED** here.

| Id | Status | Question | Default / what we do now | Blocks |
|---|---|---|---|---|
| Q-01 | ASSUMED | What is the production Campus365 API base URL, and when may the app switch from beta? | Use `https://betapi.campus365.app` for the demo, from config (`C365_API_BASE`). | release |
| Q-01a | OPEN (human can answer quickly) | What does `POST /api/v1/auth/login` return? The spec says `any`. Which field holds the access token, and is there a refresh token or expiry? | The client looks for `access_token`, then `token`, then `data.access_token`, and fails clearly if none is found. A human pastes a **redacted** real response into `docs/Campus365_Integration.md` §6. | F016 can be built with the assumed shape; F030 sign-in on a real device needs the answer |
| Q-02 | OPEN | How should course activity earn Campus365 XP / appear on the Study Room leaderboard? No public endpoint lets an external service award XP. | Phase D: no XP sync; course progress stays in course-service. Ask the Campus365 backend team for a service-to-service endpoint (e.g. `POST /api/v1/integrations/course-events`) with a service credential. | P1 XP sync |
| Q-03 | OPEN | Is the course free, paid, or partly paid? Through Campus Wallet credits or a study-room subscription? | Phase D: everything free. | P1 access & payments |
| Q-04 | OPEN | `GET /study-libraries/leaderboard`: which `timeframe` values exist (weekly / monthly / all?), and what is the response shape? On the web the weekly board looked unfiltered. | The app sends `weekly`, `monthly` and `all`; any it can't parse is hidden with "Not available". | F041 shape parsing (build with defensive parsing; confirm before the demo) |
| Q-05 | OPEN | Does Campus365 social sign-in support a mobile redirect (deep link) for the app? | Email + password only. | P1 social sign-in |
| Q-06 | ASSUMED | May the app ship demo bundles with answers and explanations inside (phase D)? | Yes for the demo build only; P1 ranked mode withholds answers. | — |
| Q-07 | OPEN | Where do question reports go: the publications corrections process, or a Campus365 support queue? | Phase D: no report button (FR-5.5 is P1). | P1 reports |
| Q-08 | OPEN | Doubts: reuse Campus365 study-room doubts (needs a study library `plan_id` per course) or build them in course-service? | Not in phase D. | P1 doubts |
| Q-09 | OPEN | "Explain with CampusMate": allowed per student per day? Cost? | Not in phase D. | P1 CampusMate |
| Q-10 | OPEN | Final app name, icon, and Android application id (it can't change after the first store upload). | Working name "StudyRoom Admission Course", id `app.campus365.studyroom.course`, a placeholder icon from the Campus365 brand colours. | first store upload (P1) |
| Q-11 | ASSUMED | Which sets are in the demo? | `content/catalog/demo_sets.json`: DU Unit-A 2025-26 (Bangla) + its English twin, DU Unit-A 2024-25 (Bangla), and DU Unit-B 2025-26 (Bangla). Change the file to change the demo. | — |
| Q-12 | ASSUMED | Where does course-service run for the client demo? | On the build VM or a laptop on the same Wi-Fi as the phone. A hosted staging server is P1. | — |
| Q-13 | OPEN | Who answers questions about answer keys that look wrong (beyond the publications corrections page)? | Report to the human in PROGRESS.md "Noticed"; never change a key (Rule A1). | — |
| Q-14 | OPEN | A **bonus question with no answer key** (`answer: null`, not held; e.g. DU_A_2024-25_EN Q31, "no option, or more than one option, is correct as printed"): the mark is +1 for everyone (Exam_Engine_Spec §2), but how is it counted and shown? §2 counts bonus questions in right/wrong/blank by the student's choice, so a picked option would count as *wrong* and review would show no correct option. The source page counts it only as "bonus". Should it enter practice/drill pools (§7) and the coverage denominator (§6), where it can never be answered right? | Until answered: the importer keeps such questions as published (D-018); no golden case for them yet. Proposed default for the human to approve: a picked option counts as *right* (the student got the mark), blank counts as *blank*, review shows "Bonus: no correct option", and questions without an answer key are left out of practice/drill pools and the coverage denominator. | Golden cases for this case (F019/F034); no demo set has such a question (the 4 demo sets have 0 bonus questions) |
