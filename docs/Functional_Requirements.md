# Functional Requirements

**Read when:** building a feature. Every FR maps to one or more items in `feature_list.json` (field `fr`).
**Phase:** `D` = demo (build now). `P1` = full app (locked until the client approves the demo).

## FR-1 Sign-in and session
| Id | Phase | Requirement |
|---|---|---|
| FR-1.1 | D | A student signs in with their Campus365 email and password. The app calls Campus365 `POST /api/v1/auth/login` and stores the returned access token in secure storage. Wrong credentials show a clear message; nothing is logged. |
| FR-1.2 | D | **Try the demo** button: enters guest demo mode with the bundled demo sets. A "Demo" badge is always visible, and nothing is synced. |
| FR-1.3 | D | On launch, a stored token is checked with `GET /api/v1/auth/me`. A valid token goes to Course home; an invalid one tries `POST /api/v1/auth/refresh` once, then returns to sign-in. |
| FR-1.4 | D | Sign out calls `POST /api/v1/auth/logout` (best effort), then wipes the token and private data (Rule B6). |
| FR-1.5 | P1 | "Continue with Google" through Campus365's social sign-in, in the phone's browser (F064, Q-05); a new Google student gets an account. An account without a password can set one in Settings. |
| FR-1.6 | P1 | Create a Campus365 account in the app (`POST /auth/signup`), ask for its confirmation email again (`/auth/resend-verification`) and for a password reset email (`/auth/password-reset-request`). The links in those emails open Campus365's own pages. The app never says whether an email has an account. (Until D-090: "open the Campus365 web pages".) |
| FR-1.7 | P1 | Change the Campus365 password in Settings (`PUT /auth/change-password`). |

## FR-2 Course and target
| Id | Phase | Requirement |
|---|---|---|
| FR-2.1 | D | Choose a target: university → unit → language (Bangla/English where both exist). The choice is saved and can be changed in Settings. |
| FR-2.2 | D | **Course home:** target name, the days to the exam or readiness (FR-7.2) as the one big number, "Continue" (an unfinished exam, or the next suggested paper), today's three, the subjects answered and the next admission dates (Redesign 3.0, D-086; the tabs replace the shortcuts). |
| FR-2.3 | D | Demo targets: **DU Unit-A** (Bangla + English) and one Bangla-only target (DU Unit-B or JU Unit-A), as listed in `content/catalog/demo_sets.json`. |
| FR-2.4 | P1 | All published targets from the question bank (DU A/B/C/D/FA/IBA, JU A/D/H, then new universities as they publish). |
| FR-2.5 | P1 | **Any university as the target** (F114, D-088): the universities and admission tests that only the question bank has are listed under the ones with papers, for a signed-in student. Such a target opens with practice from its questions and the admission dates; Past papers and Progress say it has no mocks yet; no readiness is shown. |

## FR-3 Content: sets, bundles, offline
| Id | Phase | Requirement |
|---|---|---|
| FR-3.1 | D | **Past papers list** for the target: year, set label (JU), question count, duration, best score, and an "Updated" badge when a set's release changed; language, negative marking, bonus and held counts, the source and the other version on the paper's own page (Redesign 3.0, D-086). |
| FR-3.2 | D | A set's bundle downloads once and works offline (airplane mode). The list shows which sets are downloaded. |
| FR-3.3 | D | Questions render Bangla, English, maths (LaTeX from MathML) and simple formatting correctly, at text scale 1.0–2.0. |
| FR-3.4 | D | Every question, paper and result shows one common note (D-095, the client, 2027-01-02): collected from the internet, prepared with AI, AI can make mistakes, check with your books. A drill question, a flashcard and a bank question also name their test (university, unit, session). Nothing claims to be official (Rule A4). |
| FR-3.5 | P1 | **Downloads screen:** storage used per set, delete a download. |

## FR-4 Exam (timed mock)
Full rules: `docs/Exam_Engine_Spec.md`.
| Id | Phase | Requirement |
|---|---|---|
| FR-4.1 | D | Start a past paper as a mock with the set's own duration and negative marking. A start sheet shows both, plus the question count, before the timer starts. |
| FR-4.2 | D | Exam screen: question, four options (ক খ গ ঘ or A B C D following the set's language), subject chip, timer, answered count, flag, previous/next. Tapping the chosen option again clears it. |
| FR-4.3 | D | **OMR sheet:** numbered grid (answered / flagged / blank); tap to jump. (The filter by subject went with Redesign 3.0, D-086: the sheet shows the whole paper as printed.) |
| FR-4.4 | D | The timer uses the saved end time. Leaving or killing the app doesn't stop it; at zero the exam submits itself. |
| FR-4.5 | D | Answers are saved on every tap. A killed app reopens the running exam with the same answers and end time. |
| FR-4.6 | D | Submit asks for confirmation and shows the number left blank. |
| FR-4.7 | D | **Instant explanation mode** (practice): after each answer, show correct/wrong and the explanation; not timed and not counted as a mock. |
| FR-4.8 | P1 | Ranked mock: answers are withheld until submit and graded only on the server. |

## FR-5 Result and review
| Id | Phase | Requirement |
|---|---|---|
| FR-5.1 | D | Result: mark, percent, right / wrong / blank / not scored (held), per-subject breakdown, time taken, and comparison with the previous attempt of the same set. |
| FR-5.2 | D | Review every question: the student's answer, the correct answer, and the explanation. Correct/wrong uses colour, icon and words (Rule E5). Held questions show "Under review, not scored"; bonus questions show the reason. |
| FR-5.3 | D | Filter the review: all / wrong / blank / flagged / by subject. |
| FR-5.4 | D | Attempts sync to course-service; the server mark is the source of truth (Architecture §4). |
| FR-5.5 | P1 | "Report this question" sends the set code, release, question id, a reason and an optional note to course-service, which stores it; staff read the reports on the admin page and mark them done (Q-07, answered 2026-12-25). A fix to the question itself still comes only from the importer. |

## FR-6 Practice
| Id | Phase | Requirement |
|---|---|---|
| FR-6.1 | D | **Subject drill:** choose a subject and a count (10/20/30); questions are drawn from the target's downloaded sets, preferring ones not yet answered correctly. Instant explanation mode. |
| FR-6.2 | P1 | **Fix my mistakes:** wrong and blank questions from all modes; a question leaves the list after it's answered correctly. |
| FR-6.3 | P1 | **Flash cards** from question + answer + explanation; swipe or buttons for "Know it" / "Again". |
| FR-6.4 | P1 | **Topic drills** after topic tagging (Content_Pipeline §7). |

## FR-7 Progress
| Id | Phase | Requirement |
|---|---|---|
| FR-7.1 | D | Progress screen: accuracy by subject, number of mocks, best and last mark per set, minutes studied this week. Every number comes from stored attempts. |
| FR-7.2 | D | **Readiness** per target (0–100): see `docs/Exam_Engine_Spec.md` §6. Shown with the words "estimate". |
| FR-7.3 | D | The weakest subject is named only after ≥ 10 answers in it, with a "Practise" button (FR-6.1). |
| FR-7.4 | D | A new student sees a friendly first step ("Take your first mock") instead of empty charts. |

## FR-8 Leaderboard
| Id | Phase | Requirement |
|---|---|---|
| FR-8.1 | D | Show the Campus365 **Study Room leaderboard** (`GET /api/v1/study-libraries/leaderboard?timeframe=`) with Weekly / Monthly / All time tabs and the student's own row. Read-only. Hidden in guest mode. **Replaced by FR-8.3 (client, 2027-01-02).** |
| FR-8.2 | later | Course XP is sent to Campus365 so it appears there too: needs an endpoint Campus365 does not have (Q-02, D-100). |
| FR-8.3 | P1 | **Admission Aid's own leaderboard** (F129, F130): XP counted by course-service from stored work, no AI; weekly, monthly, all time; everyone or my unit; usernames only; a student can leave it. |

## FR-9 Settings
| Id | Phase | Requirement |
|---|---|---|
| FR-9.1 | D | Language (বাংলা / English; Bangla until the student chooses, whatever the phone's language, D-095), theme (light / dark / system), change target, sign out, and About (version, disclaimer, sources). Since F099 (D-082) About is its own screen, opened from Profile; Settings keeps the rest. |
| FR-9.2 | P1 | Study reminders (local notifications, F127, D-099): every 3 hours from 9 to 21 by default, on from the first launch with the phone's permission asked once; about the next exam, the next last day to apply, and practice. Settings: every 1, 3, 6 or 12 hours, once a day at a chosen time, or off. |
| FR-9.3 | P1 | Delete my course data (calls `DELETE /api/v1/me` on course-service). |
| FR-9.4 | P1 | Delete my account: in the app (Settings) and on a public page without the app. The course data is deleted at once, staff have Campus365 delete the account and close the request in the console (F118, F119). |

## FR-10 Importer (course-service CLI)
Full spec: `docs/Content_Pipeline.md`.
| Id | Phase | Requirement |
|---|---|---|
| FR-10.1 | D | Read the set catalogue from `GET {PUBLICATIONS_BASE}/data/dashboard_data.json` (`notes[]`). |
| FR-10.2 | D | Parse a set's offline exam HTML (`offline_html_url`) and extract the embedded `EXAM` object. |
| FR-10.3 | D | Convert MathML in stems, options and explanations to LaTeX; keep the original when conversion fails and flag it. |
| FR-10.4 | D | Map free-text subject names to a fixed `subject_id` list (`content/catalog/subjects.json`). |
| FR-10.5 | D | Write a validated bundle (`content/bundles/<note_code>@<release>.json`) and upsert it into the DB. Re-running is idempotent. |
| FR-10.6 | D | `--demo` imports exactly the sets in `content/catalog/demo_sets.json`. |
| FR-10.7 | P1 | Import every published set on a schedule; detect release changes and re-grade affected attempts (FR-16). |

## FR-11 course-service API
Catalogue: `docs/API_Design.md`.
| Id | Phase | Requirement |
|---|---|---|
| FR-11.1 | D | Health: `GET /api/v1/health` (liveness) and `/api/v1/health/ready` (DB reachable). |
| FR-11.2 | D | Courses and sets: list courses, course detail with sets, set bundle with ETag. |
| FR-11.3 | D | Attempts: submit (idempotent by `attempt_id`), list my attempts, attempt detail. |
| FR-11.4 | D | Progress: my progress per course. |
| FR-11.5 | P1 | Reports, data deletion, ranked-mock endpoints. |

## FR-12..19 Full app only (P1)
| Id | Requirement |
|---|---|
| FR-12 | Doubts per question using the Campus365 study-room doubts API, or a course-service equivalent (Q-08) |
| FR-13 | "Explain this" through CampusMate (`POST /api/v1/campusmate/message`), with AI answers labelled (Q-09) |
| FR-14 | Course access and pricing (free past papers; paid features through Campus Wallet / study-room subscription, Q-03) |
| FR-15 | XP and activity sync to Campus365 (Q-02) |
| FR-16 | Corrections: a new set release re-grades past attempts on changed questions and notifies the student |
| FR-17 | Push or local reminders, streaks |
| FR-18 | Crash reporting and analytics with consent, no PII |
| FR-19 | Play Store release: signing, store listing, privacy policy, account/data deletion |

## FR-20..21 Admission Aid (P1, human request 2026-12-25)
| Id | Requirement |
|---|---|
| FR-20 | The app is called **Admission Aid** and carries the Campus365 logo from the official brand kit: launcher icon and brand header (F073, Q-34) |
| FR-21 | **University admission guide:** every university's facts for admission (category, public/private, established, location and map, website, Wikipedia, helpline, rankings, units, seats, fees, application window, exam date, circular, halls, departments, how to get there with costs, living costs), each fact with its source and the date it was checked; an admission routine by date; readable offline; managed from content files and an admin panel (F074-F077, Q-32, Q-33, Q-35, Q-36) |
