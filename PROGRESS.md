# PROGRESS

Read at session start. Update at session end (the stop-gate hook enforces it).
Keep it short: this is a handoff note, not a diary. Move older sessions to "Log" at the bottom.

## Status
- **F116-F119, account features (the human's request, 2027-01-01, D-090):** sign-up, password reset, password change, account
  deletion, Google sign-in (F064).
- **The client's v2.3 delivery (mail of 2027-01-01 11:04 to the human's other Gmail; five files in `~/Downloads`, downloaded with
  their yes):** the master SQL has the same questions, keys and appearances as the bank that is live; new are 714 pictures
  (`mcqassets.zip`; 353 of our kept-back questions have one), the data team's filled form (50 papers, 4,433 questions,
  exam rules for 60 RU and GST papers, the 12 doubtful keys, the 5 stuck papers) and 96 university profiles. Order agreed:
  F120/F121 repeated and unique practice, then the form's papers as mocks, then pictures and profiles. **The 12 RU and GST
  papers without printed keys were solved by the data team: not "verified", and the human decides before they count.**
- **F121 passing (2027-01-01): repeated / once in the app (D-092).** The choice on the bank page, its chip on the setup page,
  "Came N times" and a tag per test on each question. Reviewed: PASS, its points fixed. **Device check 2027-01-01:**
  TMRV07P5G / Android 16 (BS88823AA14C0601334), under the shared phone lock, on the check copy with a made-up student and made-up
  questions: the choice, a question with five tags, EN, BN, night, text 2.0; 0 Flutter errors, no crash; the copy removed, font
  1.0, night off. Pushed after the live bank was loaded again. **BN to review:** `bankAsked…`, `bankCame…`, `bankTagsMore`, `bankNoneRepeated`, `bankCountUnknown`.
- **F122 passing (2027-01-01): four mocks of RU 2020-21 (D-093):** A groups 1 and 3, B groups 1 and 2; 80 questions, 1 hour,
  1.25 per right answer, **0.20** off per wrong one. They count 75, 66, 77 and 78 of their 80 questions. Both reviews done, their
  points applied. **Live and checked there (23:24 UTC): the 4 papers with 0.20, the 11,482 older questions unchanged** (the same 5 sets fail as before). For the data team:
  the five keys we hold back, each with why, in `content/catalog/file_papers.json` (`under_review`).
- **The GitHub release also holds an app bundle (the human's request, 2027-01-02, D-094):** `admission-aid-<sha>.aab`, the
  store build without the demo, debug-signed until there is an upload key (F066).
- **F123 passing (2027-01-02, D-095):** Bangla first, "শুরু করো" on the sign-in page, one common note in place of each source line.
  Both reviews' points fixed. **Device check 2027-01-02:** TMRV07P5G / Android 16 (BS88823AA14C0601334, system language English), on the
  check copy: opens in Bangla; the note under a demo exam question, also night + text 2.0; English chosen in Settings is kept after a
  restart; 0 Flutter errors, no crash; the copy removed, font 1.0, night off. **BN to review:** `practiceNote`, `settingsSources`.
  Noticed: `.claude/agents/exam-content-reviewer.md:25` still asks for the source line (the human edits agent files); onboarding says
  "Real questions, just as they were set" beside a note that says "prepared with AI".
- **F124 passing (2027-01-02, D-096): the client's 1988-2026 archive in the bank, verified answers first (the human's yes).** Both shared
  Drive folders are in `~/Downloads` (unpacked in `Campus365_v2.3_2027-01-01/extracted`). 51,351 questions, 42,876 ready by a dry
  run against the live papers; no live key changes. Both reviews' points fixed.
  **Device check 2027-01-02:** the same phone, check copy with made-up questions: the switch on at first with its count, BN, night, text 2.0; 0
  Flutter errors; the copy removed. **Loaded live 2027-01-02 06:16 UTC** and compared row
  by row: 51,351 questions, 42,876 ready (16,929 verified), 2,417 repeated; no question gone, no key, option or stem changed; the four of F122 left
  the view; our 11,802 paper questions and 13 attempts the same. Backup: `~/Downloads/live_bank_backup_2027-01-02.sql.gz`. **BN to review:**
  `bankVerifiedOf`, `bankNoneVerified`.
  Noticed: the chapter rows on the bank's setup page count all questions while the switch is on (the API has no verified count per
  chapter). No file says "62,000 MCQs", the number the human was told. Pictures: 508 questions have one, 232 are kept back only for it.
- **F125 passing (2027-01-02, D-097): exam dates 2026-27 for 32 more universities**, each from its notice; a second reader compared every fact
  with the scans: PASS. Content only, no app change. **BN to review:** the new exam notes. Next F126: the "Add" rows of the client's
  profiles (places, Bangla names, directions, halls, introductions, IUT, NITER: the human's yes), then reminders every 3 hours (texts with the human).
- **F126 passing (2027-01-02, D-098): the client's university directory in the guide**, the rows the human approved. The review's points fixed
  (a metro station that doesn't exist, two travel times that disagreed). **BN to review:** the 82 `campus` texts, `uniCampusHas`. Then
  the phone look below.
- **F127 passing (2027-01-02, D-099): reminders every 3 hours, on from the first launch** (the human's yes to the texts). Two review rounds, all
  eight points fixed (`next_reminder_test.dart` now tests what is handed to the plugin; `nextReminder` is gone with the repeating notification).
  **Released on the human's word on 2027-01-02 as `6abd8ca`; CI and the release build passed.** **Device check of F126 and F127, 2027-01-02:**
  TMRV07P5G / Android 16 (BS88823AA14C0601334), under the shared phone lock, on a release-mode check copy (made-up student, real guide): the
  permission question at the first launch; 60 alarms from 15:00 on; "every 3 hours" and the other choices in Settings (BN, EN, night + text 2.0);
  North South University's introduction, facilities and directions (BN, night + text 2.0); the Dates tab; **the 15:00 reminder came at 15:11** ("last day
  to apply: SUST"; Android may hold it back to save battery); 0 Flutter errors, no crash; the copy removed, font 1.0, night off.
  **BN to review:** the `reminder…` strings. Waits for the human: a push service
  (Firebase) for what the phone can't know alone (admit cards, changed dates, results, new papers).
- **F129 passing (2027-01-02, D-100): XP and Admission Aid's own leaderboards on course-service** (the client's request: no AI). Bank practice is stored from now
  on. Reviewed: one blocker (XP cut by the daily limit was lost) and the other points fixed. Next: F130 (the app), F128 (main Campus365 server, StudyRoom).
- **F130 passing (2027-01-02, D-100): the app's own leaderboard, bank practice handed in, XP shown.** Reviewed: one blocker (a practice on its way could go to
  the next student's account) and the other points fixed. **Device check of F128 to F130, 2027-01-02:** TMRV07P5G / Android 16 (BS88823AA14C0601334), under
  the shared phone lock, on a release-mode check copy with a made-up student: the sign-up page's StudyRoom line, the boards (everyone, my unit), the XP
  rules with the switch, night + text 2.0; 0 Flutter errors, no crash; font 1.0, night off. Not seen there: the XP chips after a bank practice and a mock
  (widget tests only). **BN to review:** `leaderboard…`, `xp…`, `bankEndBody`, `bankPracticeOnly`, `createAccountRoom`.
- **F128 and F131 pushed on the human's yes (2027-01-02, `5e91d50`): the main Campus365 server and the StudyRoom by its invite link (D-101, D-102).** The GitHub variable
  `C365_ROOM_ID` holds the code of the link Abir mailed. **To check by the human, with the new APK:** a real sign-up, confirm, sign-in on the main server, and that the account
  shows in the room; the console's sign-in (`ADMIN_UIDS`/`GUIDE_ADMIN_UIDS` may need the main server's uids). Not known yet: whether the room is public and joins
  without approval (Q-52); its id would be safer than the invite. F131 was not reviewed by a second agent.
- **F129 and F130 pushed and live (2027-01-02, `1645c9f`, on the human's word):** course-service answers `/leaderboard`; the release holds that APK and AAB, still on
  the beta Campus365 server. The check copy is off the phone.
- **F132 (2027-01-02, D-103, the client's request): everyone who signs in joins the StudyRoom; a student's history comes back from course-service; bank practice waits on
  the phone until sent.** Reviewed: three blockers (a correction seen on one phone only, a delete undone by a history read, practice lost by a failed delete) and the other
  points fixed. **BN to review:** `signInRoom`, `xpWaiting`.
- **F133 (2027-01-02, D-104, the client's request): a student's performance over everything stored,** on Progress (also for a target without mocks) and in the console.
  Reviewed: two blockers (offline said "nothing to count"; console and app differed by the unverified ones) and the other points fixed. **BN to review:** `performance…`,
  `bankNoProgress…`.
- **Device check of F132 and F133, 2027-01-02:** TMRV07P5G / Android 16 (BS88823AA14C0601334), under the shared phone lock, on a release-mode check copy with a made-up
  student: the sign-in page's StudyRoom line; signed in with nothing on the phone, two mocks and a drill came back (readiness, averages, subjects, the weakest); 0 Flutter
  errors, no crash. Not looked at there: "All your practice" and the large text (widget tests only). Both released after it.
- **Seen by the human on 2027-01-02 with the `5e91d50` APK on the main server:** sign-in, a mock and its XP work; an account that was there before did not join the room (only
  accounts made in the app did): F132 joins everyone. The room's id is in a photo they sent, three characters unreadable: asked for, as it is safer than the invite.
- **Asked by the human next (2027-01-02):** every account on the leaderboard, also with no XP yet; preferences kept over a sign-out; which MCQs students do well and badly on.
- **F132 and F133 pushed and live (2027-01-02, `d1ffb8c`); CI and the release build passed.**
- **F134 (2027-01-02, D-105, the client's request): every account on the leaderboard; a student's choices kept with their account.** Reviewed: four blockers (on a shared phone one
  student's settings reached another's account, saved papers lost after a failed read, a deleted account's row made again at its sign-out) and the other points: that part
  was written again around "only what this student changed". **BN to review:** `leaderboardStart`.
- **F135 (2027-01-02, D-106, the client's request): question insights in the console**, and a student's own wrong questions on their page. Reviewed: first answers, today's key,
  questions under review, pictures and passages, staff left out, all with tests. Not looked at in a browser with real answers.
- **F136 (2027-01-02, D-107): the StudyRoom by its invite, its id as the fallback** (the human mailed both). Reviewed; its points are fixed. After the push `C365_ROOM_ID` gets both.
- **Checked on the phone (2027-01-02, check copy, made-up student, Bangla):** the leaderboard with students on 0 XP, "All your practice" (F133), and F134's sign-out and sign-in: the
  unit chosen before came back without asking. Not looked at there: a changed language or reminder coming back, a real join (F136: tests only). Not pushed yet.
- **The publishing guide for the client's other IDE was mailed on the human's request (2027-01-02).** Waits for the human: section 3 of it (developer account, upload
  key, publisher and contact, reviewers' account, room). Noticed: `docs/release/store_listing.md` is older than the texts in that guide; `CLAUDE.md` and
  the campus365-call skill still name the beta address (the human edits them).
- **GST today:** 2020-21 to 2025-26, units A-C, for practice; one mock (C 2020-21). C 2021-22 and C 2022-23 wait for their rules.
- **Next: more mocks. The data team's form was checked on 2027-01-01:**
  - *The 50 new papers* are 47 (three come twice), exported from the same master SQL as our bank. By their own sheet most are
    incomplete or mix several shifts, and are renumbered from 1. Seven are whole: BUTEX 2024-25 and ACAS 2023-24 (every
    question has a key), BUET 2024-25, CUET 2025-26, CKRUET 2023-24 (18, 26 and 31 questions without a key), GST B 2024-25
    and RU B 2025-26 non-commerce (keys solved by the data team: the human decides). Their exam rules are not checked yet.
  - *The rules for our 60 RU and GST papers can't be taken from the form as they are*: every link is a portal's front page, and
    two sessions differ from the news. RU 2020-21 took off **0.20** per wrong answer, not 0.25 (Prothom Alo, 2021-09-21, read:
    80 questions, 1.25 each, 1 hour). RU 2019-20 is said to have had no negative marking (a search excerpt; the page refuses us).
  - *BUTEX 2024-25 and ACAS 2023-24 can't be mocks as they are (read 2027-01-01).* The form calls their keys "printed, and checked by
    us", but: BUTEX 10 (parallel vectors, cross product 0, key 2), 14 (k = 1, key -1), 33 (-40 on both scales, key -40 and +40),
    46 (a lift at 1 m/s², key +40%), 47, 80, 88; ACAS 21 (key gives 0 for one term), 40 (an exponent lost), 88 (the integral is
    0), 96 are wrong or have no right option as typed; BUTEX 34 and ACAS 30, 44, 70 lost text. ACAS 37 is an accounting question
    in a science paper. Prothom Alo gives time and total marks (BUTEX 200, two hours; ACAS 100, one hour), no negative marking.
  - **Noticed: the same wrong keys are live in the bank's practice** (12 of 12 looked up: source `web`, shown as "answer not
    verified yet"). 16,005 of the 32,938 ready questions are of that kind. No key is changed by us: the human decides whether
    the app leaves them out unless a student asks for them.
  - *Built:* RU 2020-21 (F122). *One look by the human away:* RU 2022-23 (A groups 1-4,
    B; Dhaka Tribune: 80 questions, 1 hour, one mark off per four wrong) and RU 2021-22 (A groups 1-4, B; one off per five wrong):
    seen only in search excerpts, the pages refuse our fetch. *Not known:* RU 2024-25's negative marking, RU before 2019, GST C 2022-23.
  - RU 2025-26's rules, live since F115 from a private site, are confirmed by Prothom Alo (2025-11-12, `nil7iwkp14`).
- **The live bank was loaded again for F120 (2027-01-01, about 23:04 UTC, the human's yes), from the same two files as on
  2026-12-31.** Counted there: 38,553 questions, 32,938 ready; repeated 1,277, once 31,609, not known 52; 2,305 appearances
  without a tag. Compared row by row with a copy taken before: no question gone, no key changed, our 11,482 paper questions and
  10 attempts the same. Two changes besides the counts: 12 questions are now kept back, because the RU and GST papers of F115
  hold them (a doubtful key), and 10 "explanations" that were the makers' own notes ("Full stem fetched: ...") are gone. The
  two files were removed from the server: **send them again for the next load.**
- **F120 passing (2027-01-01): repeated and unique questions on the server (D-092).** Tests: `tests/modules/bank`,
  `tests/importer/test_same_question.py`, `tests/domain/test_sittings.py`. The reviews found many of the first 2,200
  "repeated" to be one test under two names or a web list's wrong label: fixed, 1,278 are left. **After the deploy the live bank must be loaded
  again** (`python -m app.importer bank FILE --originals ZIP`), or every question counts as asked once. The local database
  `course_f120` on the compose Postgres (a copy of the live data, for checking) can go: an agent may not drop it.
- **Real APK on the human's phone (2027-01-01, 22:27, their yes): `admission-aid-6e9ac50.apk` in place of the one of
  2026-12-27.** It opens without errors. "Continue with Google" stops with `start-answer`: Campus365 answered 200, but not
  with a Google address that returns to ours: the human confirmed that Campus365's API ignores `redirect_uri` and names its
  own callback. **Waits for a change in Campus365's server (Q-05)**; the app should then work as it is. No browser opened, nobody signed in.
- **F064 passing (2027-01-01): "Continue with Google" (D-091, Q-05).** (Commit cd1ffae went out before its verification had
  passed: a test's list of channels lacked the new one; fixed in the next commit, nothing in the app or server was wrong.) Campus365 allowed our return address (the human, "option
  B done"). Google's page opens in the browser; `https://api-studyroom.salmandev.io/auth/google/callback` opens the app
  with the code; only the `state` this phone started counts, once, for 15 minutes. An account without a password sets one
  in Settings. Tests: `test/features/auth/social`, `tests/modules/auth/test_google_return.py`. Reviewed: PASS; its seven
  points fixed with tests. **Device check 2027-01-01:** TMRV07P5G / Android 16 (BS88823AA14C0601334), under the shared
  phone lock, on the check copy with a made-up student: a stranger's link refused, the right answer signed in from the
  background into the same window, no code in the log, 0 Flutter errors; the copy removed. **Not seen: a real Google
  sign-in** (no agent signs in): the human tries it with the new APK; a failure shows a code (`start-…`, `finish-…`).
  Chrome only is expected to work for certain; try Firefox too. To check in Dokploy: Traefik's access log is off, or it
  keeps the one-time codes. **BN to review:** the strings from `googleButton` on, and `google_return.html`.
- **F119 done (2027-01-01): "Delete my account" in Settings (D-090).** What goes at once and what Campus365 deletes after
  that, the username typed to confirm, the request, then signed out with the phone cleared. Tests:
  `test/features/settings/delete_account_test.dart`. Reviewed twice: PASS. **Device check 2027-01-01:** TMRV07P5G / Android
  16 (BS88823AA14C0601334), under the shared phone lock, on the check copy with a made-up student and no server: the page in
  EN and BN, night, text 2.0, the request, back at sign-in with the message; 0 Flutter errors, no crash; the copy removed,
  font 1.0, night off. (After that only two lines of words changed.) **BN to review:** the strings from `deleteAccountRow`
  on.
- **F118 done (2027-01-01): requests to delete an account (D-090, Q-51).** Campus365 has no endpoint for it, so: the course
  data goes at once and the request shows in the console (Overview says so; Students → "Account deletion requests"), where
  staff close it after Campus365 has deleted the account; closing empties the uid and username. Public page without the app,
  for Google Play: `https://admissionaid.salmandev.io/delete-account`, in English and Bangla. Migration 0018. Tests:
  `tests/modules/privacy/test_account_deletion.py`, `apps/admin/src/pages/deletion.test.tsx`. The reviewer's points are
  fixed: no number of days is promised; "nothing was deleted" only when that is certain; ten refused sign-ins a minute is
  the page's limit (per process); one statement for the request. Found on the way and fixed: the console's confirm box was
  280 px tall. **For the human: who at Campus365 deletes the accounts, how fast, and a contact for a student who changes
  their mind (Q-51).** **BN to review:** the Bangla on that page.
- **F117 done (2027-01-01): change the Campus365 password, in Settings (D-090).** Tests: `change_password_test.dart`. A wrong
  current password is told apart from an ended sign-in. The reviewer's points are fixed: it never says "may have changed"
  after a refusal; the "forgot it" line says to send the mocks first. **Device check 2027-01-01:** TMRV07P5G / Android 16
  (BS88823AA14C0601334), under the shared phone lock, on the check copy with a made-up student: Settings, the page, changed,
  back in Settings. **Not seen:** a real change on Campus365. **BN to review:** the strings from `changePasswordTitle` on.
- **F116 done (2027-01-01): create a Campus365 account, the confirmation email again, "Forgot password?" (D-090).** Tests:
  `test/features/auth/account_api_test.dart`, `account_screens_test.dart`. The reviewer's points are fixed, each with a
  test: a reply that told which emails have accounts; the keyboard's "next" stopping at the eye; messages cut at large
  text; the outcome below the fold; back while the sign-up is sent. **Device check 2027-01-01:** TMRV07P5G / Android 16
  (BS88823AA14C0601334), under the shared phone lock, on a check copy with a made-up student and no server: sign-up to
  "Check your email", the email again, the address carried back to sign-in and on to the reset page; EN, BN, night. 0
  Flutter errors. Found there and fixed: the phone offered a saved password for the new account (the email hint).
  **Not seen:** a real sign-up. No agent makes real accounts: the human must try one (Q-50). **BN to review:** the strings
  from `forgotPassword` to `createAccountCheck` at the end of `app_bn.arb`.
- **F114 done (2027-01-01): every university and admission test of the question bank as the target (D-088).** Built
  with tests (`test/features/onboarding/bank_target_test.dart`). The review found and these are fixed, each with a
  test: the demo after an expired session opened the old bank target, a dead end (now the picker); eight universities the
  guide writes another way (JnU, CoU, six renamed ones) didn't get their own dates first; Progress gave a wrong reason;
  drills left open under the target before weren't closed. The second pass: PASS; `verify.sh check` OK. 
  **Device check 2027-01-01:** TMRV07P5G / Android 16 (BS88823AA14C0601334), under the shared phone lock, on check copies:
  the demo (DU as before, the new list not shown); then a copy with a made-up student and sample data and no server (the
  human was away from the phone, and an agent never signs in with a real password): the picker with all 50 others,
  Rajshahi's Home, Past papers, Practice, a practice, Progress, Profile, EN and BN, night, text 2.0. 0 Flutter errors, the
  copy removed, font 1.0, night off. **Not seen on the phone:** the live list in the picker itself (the same call as the
  bank's own page, seen live for F112). One stray tap of the script opened the human's "JU Verify" app; nothing was typed
  there, and the scripts now stop when another app is in front.
  For the client to check: "Jatiya Kabi / Govt Veterinary & Allied College (JGVC)" and "Rabindra University
  / Science & Tech (RSTU)" are the bank's own names, now seen by students. **BN to review:** the 12 new strings `targetOthers…`, `bankHome…`, `bankNo…`, `bankPractiseThese`,
  `bankOthers` in `app_bn.arb`.
- **F115 done (2027-01-01): RU and GST mocks where the exam's rules were found (D-089; the human's choice).** Eight
  candidates, all complete with keys Campus365 checked: RU A 2023-24 groups 1-4, RU B 2023-24, RU A 2025-26 groups 1-2,
  GST C 2020-21. Done: a paper's own mark per right answer (rules, golden cases G22-G24, both engines, migration 0017, API,
  corrections); the eight built from the client's file into `content/file_papers/` (`app/importer/file_papers.py`), stored by
  every `import --all` and kept by the daily sync; 1,698 server tests pass. The app marks and shows them ("out of 93.75", the
  rules and their source), and a stored `bank:RU` is told that mocks have come. The first reviews found and these are fixed: 14
  questions that could cost a mark unfairly, one untrue source line, students of units without mocks left with no target,
  an announced paper pushing ours out, a looser mass-withdrawal limit. Both second passes: PASS; `verify.sh check` OK,
  run alone (a run during edits and another test run had failed). **Device check 2027-01-01:** TMRV07P5G / Android 16
  (BS88823AA14C0601334), under the shared phone lock, on a check copy with a made-up student, the eight real papers and no
  server: the picker with GST and RU, "Another unit", RU A's six papers, a paper's page, the start sheet, a mock with one
  right and one wrong answer: 1.00 out of 91.25, 1.1%, 7 not scored; night and text 2.0 on the result. 0 Flutter errors;
  the copy removed, font 1.0, night off. Not seen on the phone: these pages in Bangla (tests cover them) and RU B and GST C.
  **For the file's makers:** the twelve questions in `under_review`, each with why. **Live 2027-01-01:** migration 0017 ran, the import
  stored all eight (121 → 129 published papers; the same 5 refused as before), read back from the live database. Noticed: the console's paper list doesn't show the mark per right answer. **BN to review:** `papersOwnMark`, `bankHasMocks…`, `bankChooseUnit`,
  `bankSomeUnitsBody`, `targetOtherUnit…`, `settingsSources`, and the labels in `content/catalog/file_papers.json`.
- **F112 done (2027-01-01): practice from the question bank in the app (D-087).** Built with tests
  (`test/features/bank`, 51): `/practice/bank`, `/setup`, `/run`. The reviewer's second pass: PASS; `verify.sh check` OK.
  The first review found and these are fixed, each with a test: a start left behind could open another subject's
  questions or open after the student had gone back; "answer not verified yet" could be out of view while the answer
  showed; a practice kept in memory after a sign-out mid-load; wrong words when Campus365 was unreachable; a university
  the bank no longer lists.
  **Device check 2027-01-01:** TMRV07P5G / Android 16 (BS88823AA14C0601334), under the shared phone lock, on a check copy
  the human signed in to, against the live bank (32,950 questions): the university list, Rajshahi, subjects, chapters, a
  verified and an unverified question, wrong answer, skip, end, summary; EN and BN, night, text 2.0; nothing counted on
  Home. 0 crashes, 0 Flutter errors; the copy removed, font 1.0, night off, the human's own app untouched.
  **BN to review:** the 30 new strings `bank…` in `apps/mobile/lib/l10n/app_bn.arb`.
- **F109 passing (2027-01-01): Redesign 3.0 (D-086).** The human accepted the removed tests below and the push. Every screen is in the new look and every mobile test describes it (2027-01-01: 1,561
  pass; `verify.sh check` OK). **Device check 2027-01-01:** TMRV07P5G / Android 16 (BS88823AA14C0601334), under the shared
  phone lock, on a check copy (`app.campus365.admissionaid.check`): `integration_test/exam_flow_test.dart` built as the app
  ended in "All tests passed!" (the signed-in part against the local stack is skipped there); by hand in the demo, EN and
  BN, day and night, the pencil and the blue sheet, text 1.0 and 2.0: welcome, sign-in, target, Home, papers, a paper, start,
  exam, answer sheet, hand-in, result, review, Progress, profile, settings, universities. 0 crashes, 0 Flutter errors; the
  copy removed, font 1.0, the human's own app untouched. Not seen on the phone: what only a signed-in student has (the
  leaderboard, a ranked mock, downloads, delete my data); tests cover them. Found there and fixed: Home's head and the
  menu at text 2.0, covers of two heights, the Bangla five in bubbles looking like a zero.
  Found and fixed while moving the tests: a minus sign dropped from a mark written in bubbles; a paper's page had lost the
  bonus count and the link to the other version; the words on small chips were under 4.5:1 on a panel; the Demo badge, the
  launch line and the mocks chart were pooled with other words for TalkBack; long places and points overflowed the
  leaderboard at text 2.0; the papers' sort sheet didn't scroll there; the routine's rows are read whole now.
  **For human review (Rule G2), tests that went with what the approved design removed:** Home's greeting, stat tiles and
  shortcuts; the sliding pill of the bottom bar; the gradients, score and readiness rings, confetti and the counting-up
  mark; cards rising in (profile, downloads, about, sign-in); the 7-day / 7-week bar chart (the calendar has its own
  tests); the answer sheet's subject tabs, count tiles and "This question" legend; "Previous" as a word; the universities
  page's four tabs, header chips and website button; Settings' target, account rows (on Profile now, tested there).
  Also: Home's link to the weakest subject (now a row of all subjects answered); Practice's "Mock exam" tile and recommended
  subjects; the facts on a paper's card (on the paper's page now, tested there); the result's "Back home" button.
  **Two reviewer agents (2027-01-01): NOT PASS first, PASS after all their points were fixed, each with a test:** an open result kept the
  old answer key beside a corrected mark; the sign-out question promised that answers come back (they don't); why a
  ranked mock didn't start lay below the fold; five options overflowed the answer sheet at text 2.0; Bangla numbers from
  100 up were cut there; a bonus question with a key was shown as wrong; "Once more" then "Done" could lock Practice;
  TalkBack couldn't use Home's target, streak and big number; the same admission date twice on Home; no drawing for O, Q, W,
  Y, Z (BOU read BU); tabs without title and Demo badge while loading or failing; the answered count (FR-4.2) was gone; a
  drill's "Wrong" was only spoken; percents rounded twice; two wordings. `integration_test/exam_flow_test.dart` moved too.
  **Test cases fewer than before, file by file (Rule G2; the gate names these 14; 1,561 mobile tests in all now):**
  | File (`apps/mobile/test/`) | Cases | What went, and what tests it now |
  |---|---|---|
  | `app/nav_bar_test` | 13→10 | the pill's slide, overshoot, and its label turning white; now: the bubble fills in place, Reduce Motion, both themes |
  | `app/theme_test` | 21→16 | contrast of gradients, tints and one list per old screen; now: every text colour on paper, panels, five sheets, covers, subjects, soft grounds |
  | `core/widgets/redesign_widgets_test` | 20→15 | `StatTile` and the compact segments (both deleted); `FigureRow` and the large-text cases are in `real_font_widgets_test` |
  | `features/auth/auth_look_test` | 17→14 | the gradient header and the logo's pop; now: 365 in bubbles, its one fill, the status bar strip |
  | `features/course_home/course_home_screen_test` | 32→29 | greeting, readiness ring, shortcut and leaderboard tiles; now: the number in bubbles, the sheet, the target |
  | `features/course_home/home_redesign_test` | 23→21 | stat tiles and the weakest-subject link; now: days or readiness, the streak, all answered subjects, dates, TalkBack |
  | `features/downloads/downloads_screen_test` | 27→26 | the card rising in |
  | `features/papers/presentation/papers_screen_test` | 18→17 | facts on the card; on the paper's page now (`paper_details_test`) |
  | `features/practice/practice_screen_test` | 31→30 | the "Mock exam" tile and the recommended block; now: subjects weakest first, "Once more" |
  | `features/progress/progress_screen_test` | 33→27 | the ring and the bar chart (8 cases); now: the calendar (6), its maths in `progress_test` |
  | `features/result/result_redesign_test` | 17→14 | confetti, score ring, gradient strip; now: the map of questions, keyed bonus, a correction while open |
  | `features/result/result_screen_test` | 29→26 | the counting-up mark; now: the mark fills in once and is never another number |
  | `features/settings/about_screen_test` | 5→4 | the logo settling in |
  | `features/settings/settings_screen_test` | 17→15 | change target, sign out, leave the demo: on Profile now (`profile_screen_test`); new: the sheet's colour |
  **BN to review:** 418 Bangla strings are new or changed ("আপনি" became "তুমি" everywhere):
  `git diff` of `apps/mobile/lib/l10n/app_bn.arb` in the F109 commit.
  Tools in the scratch folder `/tmp/claude-1000/s/108517934721/scratchpad`: `arb.py FILE.json` adds strings to both ARB
  files; `shoot.sh "('name~tap', '/route', bn, night, height)," …` draws screens with the real fonts into `shots/`
  (it writes `zz_shots_test.dart`: never commit it); `ft.sh FILE…` runs tests and prints each failure in a line.
- **F113 passing (2026-12-31, D-085): the bank's wrong keys and lost maths come back from the original papers** (never
  guessed): `python -m app.importer bank FILE --originals ZIP`, migration `0016`. The human: "fix it yourself, we need
  all the MCQs"; they also confirmed we may use the avijatra / sattacademy questions. 107 questions keep several right
  options (`accepted`). Reviewed twice by the reviewer agent; its last point (the downgrade) is fixed and tested.
  **Loaded live on 2026-12-31** and counted there: 38,553 questions, 32,950 ready (16,945 with Campus365's own key, 107
  with several right options), 5,603 kept back; our 121 papers and 9 attempts unchanged. 25,066 of the ready ones are not
  in our papers. Next load: `chmod 644` both files first (the container's user must read them; a file it can't read ends
  in a traceback, to make plain) and the daily sync holds the import lock around 21:00 UTC and after each deploy. Inputs, not in git: `/tmp/claude-1000/s/108517934721/scratchpad/master_sql/master.sql` and
  `.../gold/gold.zip` (the Drive file `gold_drive_publications_extracted_snapshot.zip`; download again if gone).
  `avijatra_admission_raw_papers.zip` (approved too) has not arrived: a Save window may be open in the human's Chrome.
  Ideas, not started: the originals hold questions the SQL merged away by stem ("Choose the correct sentence:"), 85
  pictures, and whole RU / GST papers that could become mocks.
- **F111 passing (2026-12-31): practice from the bank on the server:** `/api/v1/bank/universities`, `/subjects`,
  `/questions` (docs/API_Design.md §2). Reviewed: a ranked-only paper's questions are now left out when asked for
  (`modules/bank/policy.py`), not by a flag set at load time. For the client to check, names from their file: NU carries
  Jahangirnagar's short name, RSTU, JGVC, and ACAS beside Agri_Cluster (`content/catalog/bank_universities.json`).
  Next load drops one more maker's note (C365-ADM-003846). Next: F109 (branch `f109-redesign`), F112.
- **F110 passing (2026-12-31): the question bank** (D-084, docs/Content_Pipeline.md §11). Every question of the client's
  master SQL (38,553; 1,000 papers; 50,528 appearances; 1,221 written) goes into `bank_*` tables with
  `python -m app.importer bank FILE`. By rule 12,855 are ready with Campus365's own answer, 14,832 ready but "not
  verified", the rest stored with the reason. **Loaded into the live database on 2026-12-31**
  (counted there: 38,553 questions, 1,000 papers, 50,528 appearances, 1,221 written; 12,855 + 14,830 ready; 8,316 already
  in our papers; our 121 papers and 9 attempts unchanged). Students see none of it until F111 and F112. Reviewed three times by the reviewer agent (keys of 31 papers belong to
  other questions; found and kept back). The file is not in git; the copy is on the human's Drive.
  To tell the client: those 31 papers' keys need fixing in the file; may we use avijatra.com / sattacademy.com questions?
  For F111: never return `raw` (it calls unverified answers "verified"); clean `stem_html`; no `problems` only.
- Disk of the dev machine was full (2026-12-31): 8.6 GB of old compiled copies in the session's scratch folder removed.
  Docker lists 19.9 GB of unused images, left alone (other projects may use them).
- **The human's decision (2026-12-31):** questions that come only from the two web sites are for practice only, with the
  words "answer not verified yet", never in a mock's marks or in readiness. Campus365's own papers may become full mocks.
- Phase: **P1 full app** (P0 and D complete; P1 gate opened by the human on 2026-12-24).
- Features (2027-01-01): F109, F110, F111, F113 passing; next: F112 (practice from the bank in the app).
- Features (2026-12-28): F101-F108 "All papers in" added (D-083, Phase 1 of the publication resources plan; the human
  asked for Phase 1 only). F101-F108 passing (2026-12-29): Phase 1 done; nothing else is ready (F067 waits on F066, blocked). Dry run 2026-12-28 after F104: 85 of 126 sets pass. Earlier (2026-12-27): F090-F100 passing: Redesign 2.0 done. Earlier (2026-12-26): P0 7/7, D 37/37, P1 31/46 passing (with F090-F092 of Redesign 2.0); F090-F100 (Redesign 2.0, D-073) added 2026-12-26. Before: P1 28/35 passing (F050-F054, F059-F063, F065, F073-F089); F081-F087 (admin console) added 2026-12-25, F088-F089 (Import now, import log) 2026-12-26. The human answered the open questions (D-058);
  F078-F080 added; F055, F056, F057, F058, F064 deferred (blocked as "deferred", not built).
- Release APK: GitHub "latest" is rebuilt on every push to main (Admission Aid with the Campus365 icon since 92f3802).
- Known gaps: `verify.sh e2e` can't run here (the emulator crashes; the phone's tunnel can't carry `adb forward`);
  the phone doesn't reach course-service (port 8100 not in the tunnel). See "Known issues".

## Doing
- **Redesign 3.0 (F109): see Status.** Prototype: https://claude.ai/artifact/RGahfxroMHGczbeFzmXr8h (public; its source is
  in the artifact's own files, slug `c48840e6-6127-407a-a4bd-042fb5d111b2`, version `1798744064-1f54`; changing it needs the
  human's yes).
- **F108 all papers in: passing 2026-12-29.** Live (Dokploy, migration 0014): the sync on each deploy and nightly
  imports 121 of the catalogue's 126 published sets; the 5 refused are exactly the source bugs on the question bank
  team's list (DU_A_2016-17 `<frac>`, DU_A_2017-18 mis-nested `<mn>`, DU_A_2019-20_EN template code, JU_A_2024-25_S2
  `<code>`, JU_H_2018-19_S1 no Q44). Courses: JU-B-bn, JU-C-bn and a new JU-C-en, each with EN and BN titles from
  course_titles.json. Current releases hold 536 five-option, 12 several-key and 32 not-scored questions (10,282 in all). Found: the
  deploy image never copied content/figures, so F107's four figures didn't reach the live sync; infra/deploy/Dockerfile
  now copies it, with tests/test_deploy_image.py (fails without it; every content folder the importer names must be
  in the image), and a missing content/figures/manifest.json now refuses every set instead of silently dropping the
  figures. Pushed before F108 is verified, with the human's yes (2026-12-29), so the live sync gets the figures. device check: TMRV07P5G / Android 16 (BS88823AA14C0601334), under the shared phone lock: a check
  copy pointed at the live servers, the human signed in on the phone themselves (DU Unit C); the live DU C 2016-17
  paper shows ক খ গ ঘ ঙ on question 1, ঙ picked shows in answer-sheet cell 1; never handed in; no crash, no Flutter
  error; check copy removed (its unsubmitted exam and session with it), the human's own app untouched, font 1.0. That
  first pass saw five options only; the several-key review, a re-sorted paper and the not-scored notices are checked in
  the second pass below.
  After the fix's redeploy (import 2026-12-29 02:12 UTC): DU_A_2015-16_BN, DU_A_2016-17_BN and DU_A_2018-19_BN have
  figure releases (`-f…`), and their four figure questions are scored (held false, not_scored null).
  Rest of the phone check (2026-12-29, with the human's yes to hand in test attempts on their own account; a fresh live
  check copy, the human signed in themselves, under the shared phone lock): JU A 2017-18 Set-9 (JU_A_2017-18_S2) handed
  in with ক on Q63 → result 1 right, 6 not scored; review marks ক "Your answer, Correct answer" and খ, ঘ "Correct
  answer", গ unmarked, the question "Right". DU A 2015-16 Bangla handed in: Q7 shows the "Figure not available … not
  scored" notice in the exam, picked ক counts neither right nor wrong (Physics 0 right, 0 wrong; the result tile says 8 not scored), review
  shows the "Not scored" chip, "Your answer" and the note; Q59 shows its attached figure (ring, two CH3, butyl chain),
  no notice, ঘ counted right. JU B 2016-17 Set-4-Shift-2 (source page order …43, 58, 59, 61, 65, 44…): the exam runs
  43 → 44 (Canada) → 45 (Kilimanjaro), matched against the page; paper details list "Economics, 1 question" and "GK:
  Bangladesh Affairs"; Q62 খ handed in → Economics 1 right; Progress shows "Economics 100.0%, 1 right of 1 answer".
  No crash, no Flutter error. Check copy removed; the human's own app untouched; font 1.0, stay-awake 0, locale en-US;
  build.gradle.kts back to the real app id. The three attempts stay in the human's history (their choice). The BN
  subject label অর্থনীতি and the BN app screens were not checked on the phone in F108 (the phone stays in English; the
  question content shown was Bangla; F108's code change touches no app code; the BN strings are widget-tested).
- **F107 figures: passing 2026-12-28.** The importer takes .svg figures too (stored already clean: the cleaner must leave
  them unchanged), `scripts/check_figures.py` (+ tests, in verify.sh) checks every manifest entry and file. Four
  figures from the bank's own English twins, each rendered and read by eye against the stem, options and key:
  DU_A_2015-16_BN Q59 (structure → D), DU_A_2016-17_BN Q25 (circuit → R 15 Ω, A), DU_A_2018-19_BN Q13 (circuit → 1 A,
  C), Q17 (refraction → v3 > v1 > v2, A). Those sets build with `-f…` releases and the four are scored. The human chose
  "search the web anyway" for the other 16 scored figure questions: searches (Bangla and English, exact wording)
  found no matching source; only sattacademy.com question-bank pages are a possible lead (third-party, would mean
  downloading their images: asked the human, who chose "try sattacademy"). Browsed (Chrome, no download): its JU C
  2023-24 Set O page has no such question (its transcription differs) and no question images at all, only site
  graphics; nothing found to download, nothing downloaded. DU_A_2015-16_BN Q7's twin has the graphs as options, not
  a figure. Reviews: content reviewer FAIL (two F106 tests read the real content/figures: now isolated with an empty
  folder, plus a test of the committed figures); reviewer FAIL (same, a long line; should-fix: exactly one <svg>,
  byte-for-byte unchanged, stricter refusal tests, every committed figure through the importer, check_figures
  docstring and tests, Content_Pipeline line): all done. Remaining scored figure questions for the question bank team
  (they hold the original scans): DU_A_2015-16_BN Q7 (graphs), Q13 (circuit); DU_A_2017-18_BN Q16 (circuit), Q28 (logic
  circuit); JU_B_2017-18_S1 Q30 (angle), Q67 (triangles); JU_B_2017-18_S2 Q40 (angle), Q80 (triangles); JU_B_2017-18_S3
  Q40, Q80; JU_B_2019-20_S1 Q62 (parallelograms); JU_C_2023-24_S1 Q27 (triangles); JU_D_2017-18_S1 Q78 (structure);
  JU_D_2021-22_S3 Q77 and S4 Q77 (number figure); JU_H_2020-21_S1 Q52 (quadrilateral).
- **F106 shown but never scored: passing 2026-12-28.** `not_scored` on a bundle question: `figure_missing` (the bank's
  "figure in the original paper" note; only that `<small>` is unwrapped), `blank_option` (a lone "Blank" option E;
  replaces F105's temporary refusal and its tests), `display_broken` (content/catalog/not_scored.json, the reviewed
  list: JU_A_2017-18_S1 Q15). Graded as held everywhere (bundle → DB `held` + `question.not_scored`, migration 0014,
  CHECK `not_scored_is_held`; corrections compare it as held; app ExamQuestion.held + notScored); the exam shows the
  reason as a notice, the review a "Not scored" chip, the reason and a hidden explanation (EN/BN). content/figures/
  (README, manifest.json, empty) is read by the importer: a checked figure is attached below the note, the question
  scored, the release suffixed `-f<8 hex>` (RELEASE regex, schema, check_bundles). Sets that now build include
  JU_A_2017-18_S1, DU_IBA_2019-20, JU_D_2021-22_S2, DU_A_2015-16_BN. Reviews: content reviewer PASS (68 questions
  marked right, 10,282 others unchanged; ~30 figure-note questions answerable from text: the human chose to score
  them, 32 in `answerable_without_figure`, each read); reviewer FAIL (display_broken path untested; the bank's own
  figure must win; manifest `checked` and file content unchecked; admin view; "under review" labels; demo held
  count; old builds), all fixed: fixtures JU_A_2017-18_S1 and DU_A_2015-16_BN, tests for each, reports view held or
  not_scored, papersHeld now "N questions not scored", result tile `resultNotScoredTile`, D-083 bullets. Hint for
  F107: twin papers carry some figures (DU_A_2018-19 EN Q2/18/21/26/30 for the BN Q13/5/17/3/11; DU_A_2015-16 Q26 for
  DU_A_2015-16_BN Q7).
  device check: TMRV07P5G / Android 16 (BS88823AA14C0601334), under the shared phone lock: check copy installed (demo,
  DU Unit-A Bangla paper): the start sheet says "6 questions not scored" in English and "৬টি প্রশ্নের নম্বর গণনা হবে না"
  in Bangla; no crash, no Flutter error; check copy removed, font 1.0. No demo paper has a not-scored question: widget
  tests cover the exam notice (EN 1.0, BN 2.0), the review chip, note and hidden explanation (EN, BN); F108's phone
  check covers a real one after the sync.
- **F105 five options: passing 2026-12-28.** A question has A-D, or A-E (the human's answer), and a paper may mix both
  (JU_A_2021-22_S1: 78 + 2). Spec §2 and case 18, golden G20, check_grading (options and choices per question), both
  engines (`options` on the graded question; a choice outside it is refused; messages still say "A-D"/"A-E"), the
  importer (option keys A-D or A-E; the key among the question's own), bundle `options.E` only on a five-option
  question, schema and check_bundles; `question.option_count` and A-E checks (migration 0013: answer, accepted and
  attempt choice; `e_only_on_five_options`), the store, re-grade comparison, attempts API (`Choice` A-E; E on a
  four-option question is a 422 naming it), question reports (E listed only when present); contract and admin types
  regenerated. App: `ExamQuestion.options`; exam, review, drill and flash cards draw the question's own options; the
  answer sheet shows E when picked; letters `ক,খ,গ,ঘ,ঙ` / `A,B,C,D,E`; exam and drill controllers refuse an option the
  question lacks. Tests changed with the spec: "option E added must fail" became "A-F" and "E without D"; DB tests
  now expect `e_only_on_five_options` for E on a four-option row; the letters test pins 5. New fixtures DU_IBA_2019-20,
  JU_A_2021-22_S1, DU_C_2016-17. Reviews: content reviewer FAIL: the JU 2021-22 "fifth option" is the bank's "Blank"
  form artefact (7 questions, one scored: JU_A_2021-22_S1 Q75); the human chose "show it, don't score it" (F106), so
  until F106 a set with a lone "Blank" option E is refused (`_is_blank_artefact`, tests); DU C and DU IBA fifth options
  are real. Reviewer FAIL (no five-option tests on review, drill, flash cards, answer sheet; admin Reports table
  hard-coded A-D; reports service untested; stale "A-D" comments; long lines): all added or fixed, plus G21 (E picked
  wrong) and a note in migration 0013 that its downgrade fails once E is stored. Five-option sets that build now:
  DU_C_2015-16, DU_C_2016-17; JU_A_2021-22_S1/S3 and JU_D_2021-22_S2/S3 wait for F106 ("Blank" E), the DU IBA sets for
  F106 (figure notes).
  device check: TMRV07P5G / Android 16 (BS88823AA14C0601334), under the shared phone lock: check copy installed (demo,
  DU Unit-A Bangla paper, app in English): question 1 shows exactly ক খ গ ঘ (no fifth option), ঘ picked, the answer
  sheet shows ঘ in cell 1; no crash, no Flutter error; check copy removed, font 1.0. No demo paper has five options
  (bundles are never hand-edited): widget tests cover E/ঙ on exam, answer sheet, review, drill and flash cards at text
  scale 1.0 and 2.0; F108's phone check covers a real five-option paper after the sync.
- **F104 several right options: passing 2026-12-28.** A key like "A,B,D" (12 questions in 8 papers): any listed option is
  right, others wrong, blank 0 (the human's answer; the site itself marks every pick wrong there). Rule
  `multiple_keys: any_listed_is_right` in rules.json, golden cases G16-G18 (the Dart test pinned 15 cases, now 18),
  both engines (`accepted` on the graded question, refused unless two or more distinct A-D with the answer), the
  importer (`answer` = the first listed, `accepted` = all; absent from a one-key question so stored releases build the
  same), bundle schema and check_bundles, `question.accepted` (migration 0012, CHECK), the store, the re-grade
  comparison (a changed list is a correction), ranked bundles withhold it. App: ExamQuestion.accepted/isRight, review
  `correctOptions` (was `correct`; tests changed with it), drill and flash cards mark every accepted option. Known
  limit: an app installed before F104 ignores `accepted` and shows such a pick wrong on the phone until it syncs; the
  course-service result (the official one) is right. Reviews: content reviewer PASS (G16-G18 recomputed; all 12
  several-key questions genuine, mostly duplicate printed options); reviewer FAIL (the DB CHECK let `answer` null
  with `accepted` pass, `NULL = ANY` being NULL; now `answer IS NOT NULL` and no repeats, in the uncommitted 0012),
  fixed, plus G19 (held with accepted), a held/bonus review test, check_grading validates `accepted`, the
  comparison uses the sorted set. Dry run: 29 of 70 refused sets pass (85 of 126).
  device check: TMRV07P5G / Android 16 (BS88823AA14C0601334): check copy installed (demo, DU Unit-A English), a
  Physics drill in EN (a wrong pick: "Your answer", the one key "Correct answer", the explanation) and BN (a right
  pick: "আপনার উত্তর, সঠিক উত্তর"), no crash, no Flutter error; check copy removed. No demo paper has several keys
  (bundles are never hand-edited): F108's phone check covers a real one after the sync.
- **F103 older-format pages: passing 2026-12-28.** A page with no `held` flags and no `release_version` is read with the
  human's defaults (not held; no answer → bonus with the bilingual reason in content/catalog/old_format.json; release
  "v1 (<catalogue update date>)"), noted in the report; a page missing only one of them is still refused. Added on the
  human's answer: a field's formula whose only fault is elements left open before `</math>` is closed as browsers do
  (213 formulas in 4 sets; none of the 56 imported sets changes). Dry run of the 70 refused sets: 27 pass (83 of 126
  in all). Old-format sets now passing: DU_A_2023-24_EN, DU_A_2021-22, DU_A_2020-21_EN, DU_A_2018-19, DU_A_2015-16;
  still refused for source markup: DU_A_2016-17, DU_A_2017-18, JU_A_2024-25_S2 (D-083). New fixtures DU_A_2015-16,
  DU_A_2018-19. Reviews: reviewer FAIL (a mypy error from a reused name; tests for the deep copy, the bonus count,
  maths edge cases), content reviewer FAIL (the same mypy error; the bonus reason "no answer was published" was untrue:
  those 7 questions are incomplete in the bank's copy, so it now names the question bank). All fixed.
- **F102 questions in number order: passing 2026-12-28.** A page whose numbers are exactly 1..n but listed out of order is
  read in number order (`ExamSet` sorts; each question unchanged, id with its own num); a gap or repeat still refuses
  it (the "nums-out-of-order must fail" test case became "num-gap"/"num-zero", per the human's answer in D-083). The
  bundle report, the CLI and the admin import log say "note  questions sorted by number: …" (`notes` in the import
  report and `ImportSetResult`, contract and admin types regenerated). Backend only for students: nothing in the app.
  Also fixed (it turned `verify.sh check` red twice under load): the admin test "deleting a student's course data >
  needs the username typed exactly…" read the student list synchronously after the success message; the list renders
  just after, so it now waits for it (`findByText`, same assertion).
  Reviews: reviewer PASS (should-fix done: a CLI test of the printed note, the num-zero case replaced, the
  source_hash note in Content_Pipeline §4), content reviewer PASS (14 sets build because of the sort; each question's
  id, stem, options, answer and held/bonus unchanged; ids end in their own num; the site lists such pages grouped by
  subject tag, so the app's order differs from the site's but follows the paper's numbers).
- **F101 maths layout and subject names: passing 2026-12-28.** A dry run of all 126 published sets (2026-12-28): 56 pass, 70
  refused; the reasons per set are in D-083. F101: NBSP layout between MathML elements is ignored, a line break at
  either end of a formula is dropped (a break between parts still fails), every subject name of the 70 refused pages
  maps (seven new page fixtures in content/fixtures/publications, golden maths 19-22). Reviews: reviewer FAIL twice
  (decision unrecorded, aliases without fixtures, an unnamed refused set, a U+2212 in a docstring), content reviewer
  FAIL (the mid-formula break's only use, JU_A_2017-18_S1 Q15, is a broken matrix question: the human chose
  "import, Q15 not scored", built in F106; until then the break fails and the set stays refused). All fixed.
  device check: TMRV07P5G / Android 16 (BS88823AA14C0601334): check copy installed (demo, DU Unit-A English), Practice
  subjects from the new subjects.json in EN and BN, no crash, no Flutter error; check copy removed. The new subject
  labels (Economics, the JU C topics) appear only once those papers are imported (F108's phone check).
- **For the question bank team (2026-12-28, D-083):** JU_H_2018-19_S1 has no question 44 (79 questions);
  DU_A_2016-17 Q68 explanation writes `<frac>` for `<mfrac>`; DU_A_2017-18 Q58 stem closes a `<mn>` by `</mrow>` and Q76
  has a styled `<div>`; JU_A_2024-25_S2 has `<code>` in an explanation; DU_A_2019-20_EN Q29 explanation shows raw
  template code `{m('<mmultiscripts>…')}`; JU_A_2017-18_S1 Q15 is broken LaTeX ("inverse of matrix M", the stem
  shows `bmatrix4 & 2\\ -1 &`; it will come in unscored with F106). JU_A_2017-18_S2 Q63's stem is raw text `i8n^{-3}`
  (it should read i^(8n−3); options, key A,B,D and explanation are fine; seen on the phone 2026-12-29). The others
  stay refused until fixed.
- **F100 Redesign 2.0 done: passing 2026-12-27.** Every screen on the phone (check copy
  `app.campus365.admissionaid.check`, demo, then removed), the demo walk-through in order: onboarding (3 steps), sign
  in, target (DU → Unit A → Bangla version), Course home, Past papers, paper details, the rules sheet, the exam (maths
  and the SVG figures on light plates), an answer, a flag, a tap again to clear, the answer sheet (3 answered, 1
  flagged, Q3 blank), the app killed mid-exam and opened again (the demo isn't remembered across a restart, D-028,
  FR-1.2: Try the demo again → "Continue your exam", 41 min left, all 3 answers back), submit → result (1 right, 2
  wrong: 0.50 = 0.6% of 83 scored; 1 + 2 + 80 + 6 under review = 89), review (Right / Wrong / Your answer, the
  flag, the explanation with maths, Report), Practice hub, a Physics drill with instant feedback and its summary, flash
  cards (flip, Know it, end), Progress (streak, readiness 1, 4 answered = 3 + 1, Physics 50.0% = 2 of 4),
  Universities (Admission dates, DU with Overview / Admission / Travel / Living), in English light at 1.0; then
  Bangla dark: the university page, Course home, a second mock (rules, exam, answer sheet, submit: −0.25 shown as
  0.0%, clamped per spec §2), its review, Past papers ("Taken", "Best 0.6%"), Practice (Fix my mistakes 172 = 82 +
  90), Progress (average of the last 2 mocks 0.3%), Leave the demo, sign in. Profile, Settings, Downloads and About:
  the F099 check the same day (EN light 1.0, BN dark 2.0). No Flutter error in logcat. Not seen on the phone: the
  Study Room leaderboard and the weekly rank need a signed-in account and the check copy never signs in (widget tests
  cover them; the human's own signed-in app was not touched). Phone restored (font 1.0, night off, locale cleared).
- **F099 Redesign 2.0 profile, settings, downloads, about: passing 2026-12-27.**
  Built: Profile (Course home's avatar; username and target on the gradient card, mocks taken / weekly Study Room rank /
  day streak each only when known, "Sync and backup" from the phone's queue, Downloads / Change target / About rows,
  Sign out); Settings (language and theme as segments with "Same as the phone", "বাংলা" drawn and read in Bangla; the
  reminder and crash reports as switch rows under Preferences; target; Sign out and Delete my data; the version line);
  Downloads ("Saved for offline", the bar split "Your target" / "Other courses" with worded sizes, "Ready offline" per
  paper, "Not downloaded yet" with Download for the target's papers, never ranked-only ones); About (logo with a 300 ms
  spring, version · by Campus365, sources, disclaimer, licences). Shared NavRow; SegmentOption.locale (D-082).
  **Tests moved, not dropped (Rule G2, for human review):** review_diff counts "1 test case removed, net 3 assertions"
  in `settings_screen_test.dart`. About left Settings for its own screen, so the licences test (EN and BN: opens the
  LicensePage, "Admission Aid" in Latin letters) and the asserts on the disclaimer ("not affiliated with the University
  of Dhaka"), the sources (publications.campus365.pro), the Bangla disclaimer and the licences row's TalkBack node now
  live in `test/features/settings/about_screen_test.dart`, where each is checked on the About screen (plus the Bangla
  version digits, 2.0 in both themes, the logo under Reduce Motion). Settings' tests now also check the Preferences
  heading, the version line at the foot and that About and Downloads are no longer repeated there, and a new test
  reads the language and theme segments as TalkBack does (one checked in each group, each language in its own).
  Code review: FAIL ("Ready offline" on a ranked or damaged copy; the sync line's promise; an open drill counted as
  unsent; FR-9.1's text; the demo guard; download errors; dark / Reduce Motion tests; dead keys; shadowed helpers):
  all fixed, with tests (D-082). Review 2: PASS (a copy whose JSON has no question list now shows "Can't be read";
  another course's ranked paper downloaded again after hand-in is a known limit, D-082). Full suite 1535 pass.
  Phone (check copy `app.campus365.admissionaid.check`, demo DU Unit-A English, then removed): Profile, Settings
  (segments stack in one column at 1.0 too: "Same as the phone" doesn't fit three across), Downloads (card and empty
  notice), About and the licences page in EN light at 1.0 and in BN dark at 2.0; no Flutter errors in logcat. Not seen
  on the phone: the storage split and the Download button need stored papers of a signed-in account, and the check
  copy never signs in (widget tests cover both). Phone restored (font 1.0, night off, app locale cleared).
- **F098 Redesign 2.0 universities: passing 2026-12-26.** Built: "Admission dates" (the canvas's "Admission now"
  renamed: the content review found "now" misleads, most dates aren't open yet) / "All universities" as the segmented
  choice; rows with the guide's short name in a square (an icon when it has none), the facts line, the unit count and
  "Applications open now"; a university's page with the gradient header (square, both names, type and year chips on a
  dark shade, the website) and the profile's sources under it, then Overview / Admission / Travel / Living tabs
  (compact SegmentedChoice: the four fit one row at text size 1.0), section cards with their sources, "Not yet
  collected" where nothing is sourced; a 300 ms fade between tabs; each fact its own TalkBack node (D-081). Reviews:
  exam content FAIL (the tab name, a departments count under the wrong source, the header's facts without their
  source on the first tab), code FAIL (the same name and stale notes, then the circular's role, a Living heading, the
  square read twice, 600 ms tab rise, the BN Living label's 0.5 dp margin, weaker asserts): all fixed. Phone (check
  copy under its own id, live guide): the list, search, DU's page and its tabs in one row in English and Bangla at 1.0;
  Bangla at 2.0 with the Living heading; dark. Phone restored (font 1.0, language, light), copy removed.
- **F097 Redesign 2.0 progress and leaderboard: passing 2026-12-26.** Built: the course with the streak chip, readiness
  on a card (accent ring), "Questions answered" a day or a week for the last 7 (from each mock and drill's answers on
  the day it was handed in; total, chosen bar's count, rows at large text), accuracy by subject as name + percent, bar
  and counts; the leaderboard's period as the segmented choice over swipeable boards; SegmentedChoice stacks labels
  that would shrink below text size 1.0 (D-080). Phone (demo copy under its own id, DU Unit-A English): a 10-question
  quick quiz, then Progress with "1-day streak", 10 on today's bar, 7 weeks, the subject rows; Bangla at text size
  2.0 with the bars in rows and Bangla digits; dark mode. Phone restored (font 1.0, language, light mode), copy removed.
  Reviews: exam content PASS (follow-ups done: a direct test that each attempt's answers add up to the total, the
  chart note says which 7 days, the spec rule in its own §6a); code FAIL (bars under 48 dp, the leaderboard sliding
  under Reduce Motion), fixed: the chart is one target read by TalkBack as the chosen bar, labels never shrink (narrow
  day names or rows), 300 ms, a non-zero day never empty; re-review PASS. Phone again: Bangla at text size 1.0 keeps
  the full day and month names under the bars, a tap chooses the bar under the finger.
- **F096 Redesign 2.0 practice hub and flash cards: passing 2026-12-26.** Built: the hub (the two weakest subjects
  with their share right, a tap drills 10; Quick quiz, 10 from every subject; Flash cards through a sheet for subject and
  number; Mock exam to Past papers; Fix my mistakes with its count), the subject drill card; flash cards with the title,
  subject and known count, a 300 ms half turn, Question / Answer labels, the deck drawn behind, tinted Again / Know it
  (D-079). Reviews: exam content PASS; code FAIL then fixed (TalkBack taps on the new buttons, the sheet guard, honest
  counts, dark-mode icon colours). Phone (demo copy under its own id): the hub, then a 10-question physics drill (3
  right) giving "Physics 30.0%" recommended and "7 questions to fix"; flash cards through the sheet, Question then
  Answer, tinted Again / Know it; Bangla at text size 2.0 whole on the hub and a card; F095's status strip on a real
  result (gradient, then the page colour with dark icons). Phone restored, check copy removed.
- **F095 Redesign 2.0 result and review: passing 2026-12-26.** Built: the score ring on a full-width gradient, the
  counts and time on one card over its foot, subject rows with mark, bar and counts, Back home / Review answers side by
  side when they fit, "New personal best" and confetti only when the mark beats every earlier attempt of the paper; the
  review's cards with the subject, number and outcome on one line, tinted tags, the tinted explanation, Report centred
  (D-078). Reviews: exam content PASS, code PASS after fixes. Phone (demo copy under its own id, DU Unit-A English
  2025-26): a first attempt, then a higher one showing the pill, confetti and "+1.50"; the status bar white over the
  hero and dark over the page once scrolled (fixed on the phone: it stayed white and cards ran under the clock); the
  review's tags and explanation; Bangla at text size 2.0 whole on both screens, buttons stacked. Phone restored.
  Review 2 (after the commit): the status strip is read again when the page changes size without a scroll, its
  gradient keeps the hero's rounded foot, and the tests check what the system reads at the bar and what the strip
  draws (each mutation-checked). Its look on the phone goes with F096's check.
- **F094 Redesign 2.0 exam and answer sheet: passing 2026-12-26.** Built: the header (Leave, time pill, gradient
  Submit, the answered bar with "n / m"), subject chip + number + flag pill, option cards that lift when chosen, "Clear
  my answer" (new `ExamController.clear`), Previous / answer sheet / Next along the bottom; the sheet's time, three
  counts, subject tabs, grid with the current question ringed, legend, blank note and Submit exam (D-077). Review 1
  FAIL (white on indigo in dark at 2.98:1; white on the accent gradient; 3-digit numbers wrapped): onPrimary, the hero
  gradient, grid columns as wide as the widest number (mutation-checked); re-review PASS. Exam content review PASS
  (counts over the paper). Phone (a demo copy under a separate app id, so the real account was never touched; removed
  after): EN 1.0 header, flag pill, lifted card, Clear my answer, sheet counts 1/1/88 with the ring and dot; it found
  "Previo/us" split on 392 dp and tabs wrapping into three rows in BN 2.0, both fixed (dense pills + measured word,
  one scrolling row of tabs), tests added and mutation-checked, rebuilt and seen whole in BN 2.0. Phone restored.
- **F093 Redesign 2.0 Past papers and paper details: passing 2026-12-26.** Built: search (year, set, version, either
  language and digits), All / decade / Bookmarks chips, newest / oldest sort, "Showing n of m", In progress / Done
  badges, the year block; a row opens the new details (`/papers/:noteCode`): facts from the bundle, subjects with
  counts, best and last mock (last opens its result), a bookmark (drift preference, wiped at sign-out), Start timed
  exam (the start sheet) and Practise without a timer (the paper's drillable questions as a drill) (D-076). "Saved"
  is called Bookmark (D-076). Review 1 FAIL (search, chip and sort were lost when the list reloaded; a practice test
  checked the wrong button): fixed, mutation-checked against the old switch; re-review PASS. Phone (profile build, live
  server): EN list with search, chips, "Showing 3 of 3", sort and the year block; details of 2019-20 Set-E: 80
  questions, 60 min, 75 scored, -0.25, subjects 5 + 15 + 40 + 20 = 80; bookmark, SnackBar and the Bookmarks filter work
  (then removed). BN at text 2.0: list and details whole, no overflow. Practise and Start not tapped (real account).
  Phone restored. For the human: "Bookmarks" instead of "Saved", and "All" as the default chip (D-076): keep them?
- **F092 Redesign 2.0 Course home: passing 2026-12-26.** Built: the named greeting, "See why", the stat tiles
  (streak, answers, mocks handed in; laid out by the width their words need), today's mission (Q-48 ASSUMED), quick
  links (weakest subject, next admission date) (D-075). Review 1 FAIL (tests only passed on a UTC machine; tiles
  shrank words on a 360 dp phone; a mock without a result didn't count): fixed, course_home tests pass under UTC,
  Asia/Dhaka and America/New_York (86), mutation-checked; re-review PASS. Phone (profile build): EN shows the named
  greeting, mission 0 of 3, streak card and the dates link (no tiles yet: no activity in that course); BN at text 2.0
  shows the mission, streak, dates and shortcuts whole; no Flutter errors; phone restored.
  For the human: "Mocks taken" stands in for the canvas's "Saved" tile (no saved questions exist); keep it or drop it?
- **F091 Redesign 2.0 first screens: passing 2026-12-26.** A three-step introduction (`/welcome`: real past papers,
  timed mocks, progress and the guide; Skip, Next / Get started, dots TalkBack reads as "Step 2 of 3") shows once per
  phone, before the target: before sign-in on a fresh install, or before the picker when signed in without one. The
  `onboardingSeen` preference (`yes`, kept at sign-out) is saved by Skip and Get started, and also when a phone that
  already has a target opens this version, so an update never shows it at the next sign-out; an unreadable store counts
  as seen. Launch: the logo pops in with the spring, the words rise. Sign in: the canvas's privacy line under the
  button. Target: same three steps (D-074), 48 dp badges with a gradient on the current choice and a filled tick,
  a "change it any time in Settings" hint on first run only, the list built whole so every card scrolls into view at
  text 2.0. Left out (D-074): "Welcome back", "your progress follows you to every phone" (not true: progress is on
  this phone), and the "Forgot password?" / "Create an account" links until the Campus365 web URLs are known (Q-47,
  FR-1.6). The test harness and `integration_test/exam_flow_test.dart` start past the introduction.
  Review PASS; its suggestions applied: real-controller tests with a database that can't read or can't save, the
  stored answer checked after sign-out and a relaunch, more redirect cases, the hint on first run only, D-074 and
  Q-47 (mutation-checked: dropping the "has a target" save or the first-run guard fails the tests).
  Auth + onboarding 167 passed, full mobile suite 1230 passed (before the review fixes), analyze clean, `verify.sh
  check` OK. Phone (TMRV07P5G): a profile build (45 MB; the 190-232 MB debug APK timed out over the tunnel at 15 min)
  installed over the debug one. The phone already had a target, so it opened Course home without the introduction (as
  designed); the picker from Settings shows the gradient badge, the filled tick and no hint, whole in Bangla at font
  scale 2.0 on both steps; no Flutter error or overflow in the log; nothing changed (backed out), the human's real
  sign-in kept. Not seen on the phone: the introduction itself and the sign-in screen (it would need clearing the
  app's data or signing out of the human's account); both are covered by widget tests. Font scale and app language
  restored.
- **F090 Redesign 2.0 base: passing 2026-12-26.** The human approved the Redesign 2.0 canvas
  (https://claude.ai/artifact/JuqegH6P7uhPcXeuykmSSx, from `Campus365_Admission_Aid_UIUX.pdf`, D-073) and asked to
  add the features and start: F090-F100, one per screen group, F100 the whole app on the phone. F090: the bottom
  bar's bubble is a pill as tall as the tab holding the white bold icon and label (`BrandColors.navPill`, indigo to
  violet only, so white 11 sp keeps 4.5:1); they turn white only once the pill has settled (Threshold 0.8 of the
  spring) and grey as soon as it leaves. The fifth tab shows "Unis" in English as on the canvas
  (`navUniversitiesShort`; Bangla keeps বিশ্ববিদ্যালয়) and TalkBack reads "Universities"
  (`AppNavDestination.semanticLabel`). New shared `StatTile`, `SegmentedChoice` (a radio group to TalkBack),
  `SwitchRow` (one toggled node), each line whole and shrinking to fit; motion tokens `AppDurations.flip` / `ring`;
  `AppPalette.trackLight`; unused `BrandColors.navActiveLabel` removed. The client PDF is git-ignored.
  Tests changed by design: `nav_bar_test.dart`'s icon-in-bubble test checks the icon and label are whole inside the
  pill (it's no longer an icon-sized bubble); a five-tab group (EN/BN, 1.0/2.0, pill geometry, TalkBack "Tab 5 of 5",
  colour timing); `theme_test.dart` checks white on the pill and muted on the track instead of the removed
  colour; `app_smoke_test` and `universities_screen_test` tap the tab by "Unis". Review FAIL, then PASS: the first
  text-scale tests could never fail (now `expectOneLineWhole` / `expectWordsWhole`, mutation-checked), no five-tab
  coverage, no contrast tests for the new pairs, and I had edited the approved D-073 in place (restored).
  Full mobile suite 1205 passed, analyze clean. Phone (TMRV07P5G): the pill holds হোম and বিশ্ববিদ্যালয় whole in
  Bangla at font scale 2.0, "Unis" in English, no crash or overflow in the log; font scale and app language restored.
  The installed build had the earlier 0.45 colour threshold (timing only; 0.8 is covered by the widget test).
  `feature.py verify F090` failed once on `verify.sh check` (the output wasn't kept) and passed on the rerun with no
  change.
- **F089 import log: passing 2026-12-26.** A run's page has an **Importer log**: every set as the
  command line prints it (outcome, release, counts, course and twin, re-grades), its maths fallbacks, HTML removed,
  attempts not re-graded and ERROR/WHY/FIX, the withdrawals and a refused withdrawal's text, the summary line; a
  note-code search and Problems only. Each note code links to the paper's import history
  (`/content/papers/:noteCode`, `GET /api/v1/admin/papers/{note_code}/imports`), also linked from a course's papers.
  All of it from `import_run.report` (D-072, Q-46 ASSUMED); no migration. Existing tests changed by design:
  `test_content.py`'s two exact set dicts gained the new fields (`NO_DETAIL`, empty); `content.test.tsx`'s run test
  looks for OLD_1/OLD_2 within the "Hidden as withdrawn" line, because the log now names them too. Shared run words
  moved to `apps/admin/src/pages/content/runText.ts`. Not seen in a browser: the console sign-in needs the admin's
  own account.
  Review FAIL, fixed: Problems only (and an empty run) hid a refused withdrawal's ERROR/WHY/FIX, the run's only
  error; it now always shows and counts as a problem, and withdrawals no longer show under Problems only. Also: the
  "stored, file not written" line as the CLI prints it, `-` as the CLI, links only for codes the history route takes
  (a code of dots only is 422 now), the history pager keeps its place while a page loads and a page past the end
  says so, no live-region count re-announced on every poll, each course paper's link names its code, a privacy test
  that stores extra keys (an email, a student's uid) in a report and checks they never go out.
  Live 2026-12-26 (799f7fc): `GET /api/v1/admin/papers/DU_B_2025-26/imports` answers 401 without a token; the
  console bundle has the Importer log; on the live database the history query finds DU_B_2025-26 in all 10 stored
  runs and the newest run has detail lines (maths fallbacks or HTML removed) for 46 sets. Not yet opened in the
  console: that needs the admin's own sign-in.
- **F088 Import now: passing 2026-12-26.** `POST /api/v1/admin/import-runs` (console admins) starts
  the daily sync's `import --all` in a thread of course-service (`app/modules/admin/import_now.py`,
  `app/importer/now.py`) and answers 201 with the stored run; 409 `import_running` while another import runs, 503
  when the database doesn't answer. Every real import (CLI, sync, Import now) holds the PostgreSQL advisory lock
  7318462001 on its own connection; the one that gets it closes dead unfinished runs as `Interrupted`. Migration 0011
  adds `import_run.started_by`/`started_by_username`; `report.planned` and per-set progress are saved as it goes.
  Console: an Import now button on Content → Import runs (off while one runs), then the run's page with "n of m sets
  done" and a progress bar, re-read every 4 s until it finishes; the list shows "Import now · by <admin>".
  D-071, Q-45 ASSUMED. `tests/modules/admin/test_content.py`: the expectation that `/admin/import-runs` is GET only
  now says GET and POST (the new route, by design); its 405 loop skips that POST.
  `apps/admin/vite.config.ts` allows `packages/api-contract` in `server.fs.allow`: with vitest's module cache, a
  regenerated contract was refused ("Denied ID …openapi.json?raw") while the unchanged test files came from the cache.
  Review FAIL, fixed: a request that timed out could leave a stored run "running" under the admin's name (the job now
  checks `ready` inside the lock and closes such a run as `NotStarted`); the button follows the server's
  `import_running` (the lock in `pg_locks`) instead of guessing from the newest run's age; the lock is released
  explicitly; a missing `content/` gives its ERROR/WHY/FIX; Architecture.md and paths.py say the importer also runs
  as Import now; the failure log line is asserted; "daily sync" everywhere; the disabled button is described.
  Second review FAIL, fixed: the job could hand over its run id just as the request timed out, so the admin was told
  "no import was started" while it ran (the request now cancels the hand-over only if the job hasn't answered,
  else answers with the run; a test drives that timing and fails on the old code); `import_lock_held` counted the
  lock in other databases of the same server (filtered to this one); the run page and the list show "Running" only
  while the lock is held (an unfinished run otherwise "Didn't finish", not followed); releasing the lock no longer
  hides the run's own error. The F083 console test "tells a run that is still going from one that died unfinished"
  now gives the lock flag (it decided by age before); same expectations, plus a new test for no lock.
  F089 (import log) was added to feature_list.json in the same change (asked together with F088), not started.
  Live 2026-12-26 (9b01290): migration 0011 applied; `POST /api/v1/admin/import-runs` answers 401 without a token;
  the console bundle has Import now; the deploy's catalog-sync `import --all` took the lock and finished its run with
  `planned` 126. Not yet pressed in the console: that needs the admin's own sign-in.
- **F087 API docs: passing 2026-12-25.** The console's `/docs` page (`apps/admin/src/pages/ApiDocs.tsx` +
  `pages/docs/`), public, built from the committed contract (bundled at build time, loaded lazily): every operation
  grouped by tag, with its auth (public, student, staff, admin from the security and path), parameters with types
  and limits, the body's fields (nested objects open in place, self-references once), every status with its body,
  the description as text; search and the chosen operation kept in the address; Download openapi.json; a curl line
  for `https://api-studyroom.salmandev.io`. Try-it: GET only, public ones without a token, admin/staff ones with the
  session, never a write or a student route (D-070, Q-44 ASSUMED); answers shown as they came, cut at 20,000
  characters. `docs.test.tsx` fails if an operation of the contract is missing (read from the file directly). The
  `Placeholder` page went: every section is built. Review PASS; its points done: the sign-out routes say they accept
  any Campus365 bearer and the sign-in routes say they take the account in the body, `.`/`..` path values are refused
  and `'` is encoded (a copied curl line stays whole), a picked operation takes focus, the answer is announced (a
  status region always present), a 401 on an admin read says the session ended, `/docs/<anything>` opens the docs
  signed in too.
  Live 2026-12-25 at admissionaid.salmandev.io/docs (8d4a4c8): the page answers, its chunk loads, the download is
  the contract (41 operations).
- **F086 console university guide: passing 2026-12-25.** The console's University guide section
  (`apps/admin/src/pages/Guide.tsx` + `pages/guide/`) on the F077 routes: the list with search (code or name, EN or
  BN) and filters (public/private, type, division, sources not checked in 6 months or a year) kept in the address;
  the editor built from a description of `document.py` (`pages/guide/spec.ts`): EN/BN pairs, every section's
  sources with a hint of the document's source ids, sources with their check dates, units, helplines, rankings,
  routes, optional sections ticked on or off; save with the version (422 problems listed, 409 shows the edits as
  JSON and reloads), add a university, its history and recent changes. Vitest checks all 170 committed documents
  come out of the save unchanged. The list rows gained `category`, `division`, `unit_count`, `oldest_check`. The
  old `/admin/guide` page is kept with its tests (D-069): removing it would delete tests, so that is the human's call
  (Q-43). Review 1 FAIL fixed: the list is fetched again after a save (an added code appears), adding a code that exists
  says so and opens it, a half-typed date (the browser's `badInput`) refuses the save like a bad number, a problem
  scrolls into view and takes focus, no Refresh on an editor (it could replace what is typed), `new`/`changes`
  routes case-sensitive, the round-trip also runs the backend's TU and QZ fixtures (TU has the sections no content
  file has yet), `*.tsbuildinfo` ignored. Review 2 PASS; its wording note done ("isn't a number or a date").
  **For human review (Q-43):** should the old `/admin/guide` page go? Saying yes deletes `admin_page/`, its route and
  the tests that check it (`form_roundtrip.js`, the page-serving tests in `test_admin.py`, `reports_view.js`); the
  console tests (`apps/admin/src/pages/guide/spec.guide.test.ts`, `guide.test.tsx`, `reports.test.tsx`) already check
  the same promises.
  Live 2026-12-25 at admissionaid.salmandev.io (3550a48): the list route answers 401 without a token, the bundle has
  the guide section.
- **F085 console students: passing 2026-12-25.** Live (Dokploy deploy of 404fd44, migration 0010 ran: course-service healthy): the four
  routes give 401 without a token, and the served console has the Students page. `GET /api/v1/admin/students` (search by part of a username, any
  case, or a whole uid; staff left out as in the overview), `GET .../students/{uid}` (each course with exactly the
  progress the student's app shows, from the same `ProgressService`; the latest 20 attempts with re-marked ones
  flagged; reports and ranked mocks), `POST .../students/{uid}/deletion` and `GET /api/v1/admin/deletions`
  (`app/modules/admin/students.py`, queries in `students_repo.py`; console admins only). The deletion reuses the
  F060 statements under the learner row's lock, so it removes what DELETE /api/v1/me removes; `confirm` must be
  the username exactly (the uid when there is none); each one is recorded in `learner_deletion` (migration 0010)
  with the admin and the counts, the student kept only as a uid hash; the log has hashes and counts only. Console
  `apps/admin/src/pages/Students.tsx` + `pages/students/StudentView.tsx`: search (in the address), list, the
  student beside it, "Delete course data…" opening an inline confirm (typed username, no browser dialog), and
  "Deletions done". Checked by eye in headless Chrome at desktop and phone width with sample data. Review PASS;
  its should-fixes done: a real precondition (answers exist) in the deletion test, database-down tests on the read
  routes, counts in the right number, the list's mocks count graded ranked mocks too. The email-deletion runbook
  (`docs/release/play_console_checklist.md` §7) now uses the console, and the privacy policy (EN and BN) says a
  record of a deletion (date, counts, uid hash) is kept. BN to review: that new policy line.
- **F084 console question reports: passing 2026-12-25.** Live (Dokploy deploy of 825eeb8): `/api/v1/admin/reports/{id}`
  gives 401 without a token, and the served console has the Reports page. `GET /api/v1/admin/reports/{id}`
  (`app/modules/reports`, staff = guide admins with console admins, as the F061 routes): the report, the question
  exactly as imported in the release the student saw (the bundle's HTML fields and the key), the set's live release,
  and how that release's attempts answered it (picked A-D, blank, right, wrong); never who reported. Console
  `apps/admin/src/pages/Reports.tsx`: Open / Done / All queue (in the address), the report beside it with the stored
  HTML rendered (the importer's allow-list, and the console CSP blocks any inline script), maths as its LaTeX
  source, the key marked, a picks table, "Mark done" (POST .../done). Checked by eye in headless Chrome with a real
  imported question (DU_A_2025-26 Q1) at desktop and phone width (screenshots not kept in the repo).
  Review PASS; its should-fixes done: the stored question is checked against the bundle schema (a mismatch is a 500
  `reported_question_invalid`, never a guessed value), held wins over a bonus reason (shown as never scored), no
  grading number in the console, "How the attempts answered it", a new filter starts at its first report, a picked
  report scrolls into view on one-column screens; tests for every bundle field, a missing question, the database
  down, a 401 on mark done, a diagram, MathML and bonus.
- **F083 console courses & papers: passing 2026-12-25.** Live (Dokploy deploy of 7e4c41b): the five routes give 401
  without a token (an unknown admin path 404), and the served console has the new section. Read-only routes `GET /api/v1/admin/courses`,
  `/courses/{id}`, `/import-runs`, `/import-runs/{id}`, `/ranked` (`app/modules/admin/content.py`, queries in
  `repo.py`; a release's bundle is never loaded, so no question, option or answer reaches the console) and the
  console's Courses & papers section (`apps/admin/src/pages/Content.tsx` + `pages/content/`): courses with live and
  withdrawn papers and held questions, a course's papers with the current release, held question numbers and
  earlier releases, import runs a page at a time with each set's outcome and why, and the ranked list (it changes
  only in git, D-060). Tests check every write method on those paths gets 405. Screenshots with sample data checked
  at desktop and phone width.
  Review FAIL fixed: the importer's `withdrawn` is `[{note_code, status}]` (the console had read strings, so it
  always showed 0); tested with a run where the real importer withdraws a paper. Also: a listed ranked paper
  imported only in its other language shows as taken through its twin; ERROR/WHY/FIX lines stay lines; the runs
  page is in the URL (`?page=`), so a run links back to it; Refresh reloads the open course, run or page; the
  course page counts only its own course. Second review: one flaky test (two runs in one test transaction share
  `now()`), fixed by dating the first run; 25 runs in a row pass. Next: F084.
- **F082 console overview: passing 2026-12-25.** Live (Dokploy deploy of a2d5c74, containers healthy, so migration
  `0009` ran before uvicorn): `/api/v1/admin/overview` gives 401 `auth_required` without a token on both domains,
  `/overview` serves the console. `GET /api/v1/admin/overview` (`app/modules/admin/{repo,
  overview,schemas}.py`, counted from stored rows; `import_run` already records every importer run, so no migration)
  and the Overview page (stat tiles, attempts per Dhaka day with a kind filter, per-column tooltips and a table view,
  the question bank sync card). Console admins are left out of the student counts (they sign in, so they are learner
  rows). `CATALOG_SYNC_AT` moved into the deployed compose's shared environment so course-service shows the same
  time catalog-sync uses. Screenshots with sample data (headless Chrome, wide and phone width) checked by eye.
  After review: the importer records each failed set's `error_kind` (content / fetch / store / file / bug; a failed
  re-grade is its own `RegradeError`), so the overview says "N not imported: X refused by the checks, Y failed
  (fetch, storage, file or a bug)" (runs before that aren't split); an aborted run doesn't claim a published total; a refused mass
  withdrawal and an overdue sync (no `all` run finished 3 h after the sync time, unless one started since is still going and
  under 6 h) show as warnings; Escape closes a column's tooltip however it opened; the 14 days are a
  `submitted_at` range served by a new index (migration `0009`); the sync time comes from `importer.schedule.next_run`;
  guide editors are left out of the students too; a 403 tells the admin they're off the list. Second review PASS;
  its should-fixes done (kind tests for fetch/file/bug, a split test through the real importer). Next: F083.
- **F081 admin console foundation: passing 2026-12-25.** The human asked on 2026-12-25 for a full admin
  panel and API docs at https://admissionaid.salmandev.io, approved the design canvas
  https://claude.ai/artifact/8kVJYkETPMRQJxdkeNUjZu and chose React + Vite + TypeScript; F081-F087 added to
  feature_list.json with their approval (D-068). Built: `POST/DELETE /api/v1/admin/session`, `GET /api/v1/admin/me`
  (`app/modules/admin`, `ADMIN_UIDS`), `apps/admin` (sign-in, refused accounts see their uid, sidebar layout,
  health line, placeholder sections), `infra/deploy/admin.Dockerfile` + nginx config + an `admin` compose service,
  console steps in `verify.sh`, `init.sh` and CI. Checked locally: the deploy stack with the console (SPA, deep
  links, cached assets, `/api/` proxy, headers) and `scripts/smoke_admin.py` (21 checks against a stub
  course-service). After review: console admins are `ADMIN_UIDS` only (a guide editor doesn't get it), a saved
  session that can't be checked offers Try again / Sign out, nginx error log at `crit`, gzip.
  Live 2026-12-25 (Dokploy deploy of ebd8b37, all four containers healthy; watch paths now include `apps/admin/**`
  and `packages/api-contract/**`): https://admissionaid.salmandev.io has a Let's Encrypt certificate; `/healthz`,
  `/` and the deep link `/students` give 200 with the CSP, HSTS and X-Frame-Options headers; `/assets/nope.js` 404;
  `/api/v1/health/ready` gives `{"status":"ok","database":"ok"}` through the proxy; `/api/v1/admin/me` without a
  token gives 401 `auth_required`; Chrome renders the sign-in page with no console errors.
  2026-12-26: the human sent their Campus365 user id; it is in `ADMIN_UIDS` in the Dokploy environment (one admin;
  the id is kept out of git) and the stack was redeployed (course-service healthy). The human's own sign-in confirms it.
- **F066 Android release (blocked 2026-12-25: waits for the human), nothing more to build without them.** Needs from the human: the Play developer
  account (publisher), the upload signing key (kept outside git), who signs off the privacy policy, and how
  deletion requests are taken. Can be prepared without them: Gradle release signing from a key file outside git
  (debug signing stays for the CI "latest" APK), store listing texts EN+BN, privacy policy and data-deletion pages,
  Play Console checklist. The human paused the questions on 2026-12-25 and asked for a status report.
  Done 2026-12-25 (D-067): `apps/mobile/android/app/build.gradle.kts` signs release builds with an upload key from
  `android/key.properties` (gitignored) or the CI env vars ANDROID_KEYSTORE_PATH / _PASSWORD / ANDROID_KEY_ALIAS /
  ANDROID_KEY_PASSWORD (one source; empty = unset), else debug signing as before; configured but incomplete fails
  the build. Checked: no key gives the debug certificate (that APK is on the phone); a throwaway test key (outside the
  repo, deleted after) signed the release APK with its own certificate; a missing value or store file fails with
  the missing names.
  Drafted 2026-12-25 in `docs/release/`: `privacy_policy.md` (EN+BN), `store_listing.md` (EN+BN), `data_safety.md`
  (Play's data safety and deletion answers, checked against the code), `play_console_checklist.md`. Placeholders the
  human fills: `{{OPERATOR}}` (which Play account publishes), `{{CONTACT_EMAIL}}`, `{{POLICY_URL}}` (where the
  policy is published), `{{EFFECTIVE_DATE}}`. Waits for the human: those, the Play account, the upload key on their
  machine, the reviewers' test account, then the internal-track install (the manual check).

P1 (gate open 2026-12-24). Passing: F050-F054, F059-F063, F065, F073-F080. The human answered the open
questions on 2026-12-25 (D-058). Next: F066/F067 releases (manual: they need the human's Play Console and
Apple accounts). Deferred, not built: F055, F056, F057, F058, F064.
Mobile features: check on the phone. For the human: the Sentry DSN (F062), Q-01a/Q-04 (redacted Campus365 responses),
Q-26 to Q-29, Q-32 to Q-36, Q-38 to Q-42 (ASSUMED, to confirm; Q-41: a ranked hand-in is on time by the phone's word). Staff read question reports at /admin/guide
("Question reports") with a guide admin account.
Earlier (phase D, done):
0. Redesign (D-045), approved by the human on 2026-12-24 on the design canvas
   https://claude.ai/artifact/R9qZKu2BQcJdPoZx3ZKoFL (no side drawer; a floating bottom bar; Hind Siliguri for Bangla).
   Order: F047 design system + bar → F048 launch/sign in/target → F049 home/papers/start sheet → F068 exam + answer
   sheet → F069 result + review → F070 practice + drill → F071 progress/leaderboard/settings + states → F072 the
   human checks the redesigned app on the phone (manual).
   F047 passing (2026-12-24): tokens, theme, bundled fonts with OFL licences, AppMotion (Reduce Motion), GradientHero,
   AppCard, PillButton, StatusChip, AppNavBar (equal-height tabs, icon stays in the bubble at any text size, "Tab n
   of 4" for TalkBack). Reviewer: FAIL (bar alignment at large text; contrast of chips on the ground and text over
   the hero circles), fixed, then PASS. Light answer colours darkened (correct #136C35, held #9A4409). 752 mobile
   tests; checked on the phone (debug build: fonts, bar, dark, Bangla; 0 Flutter errors), phone restored.
   Departures from the canvas, for the human (D-045): the bar sits below the content, not over it, so it is not
   frosted; the hero's gradient does not drift. `scripts/review_diff.py` now skips its e-mail check for the font
   licence files only (the OFL's copyright line has the foundry's address).
   F048 passing (2026-12-24): BrandHeader (gradient, badge, "Campus365 · Study Room", title, tagline), Rise (one-shot entrance,
   none under Reduce Motion), PillButton now built on FilledButton/OutlinedButton, gradient launch screen, target
   choices as cards with icons and a step bar, a danger-coloured sign-out confirm. 768 mobile tests. Phone: sign-in
   EN light and BN dark, the picker; 0 Flutter errors; restored. The sign-out dialog can't be reached on the phone
   (a signed-in student stops at the picker without port 8100): widget tests only. Reviewer: PASS with should-fixes, all done: a ground strip
   behind the status bar once the form scrolls under it (dark icons in light, light in dark), side insets in
   landscape, Rise keeps TalkBack reading while it fades in and doesn't replay when scrolled back, its delay capped at
   400 ms, PillButton keeps one tree when disabled and no setState during a frame, the outlined button keeps its card
   colour when disabled; tests now type mid-rise and read the real ground colour. 772 mobile tests.
   For the human: on a 360 dp phone the two buttons sit below the fold (they fit on your 412 dp phone). Should the
   header get smaller on short screens? Not changed without your say.
   F049 passing (2026-12-24): Course home with a greeting (morning/afternoon/evening by the phone's clock), the avatar to Settings
   (the first letter of the Campus365 name, else a person), target + readiness ring on the gradient hero (the ring
   fills once, none under Reduce Motion), the next step as a card with a tinted icon, round gradient tiles (Papers,
   Practice, Progress, and Leaderboard when signed in, as on Progress; fewer per row at large text). Papers: cards
   with chips (best score, saved offline), an arrow, staggered rise; chip icons grow with the text. Start sheet:
   the paper on the hero, facts in a card with tinted icons, rules card, gradient Start. The phone check found the
   hero's words dark (styles read from outside the hero): fixed, with a test that every word on a hero is white.
   Reviewer: PASS with should-fixes, all done: Course home is named in the app bar while loading or failed, TalkBack
   says "Settings" for the avatar (not the letter), `screenTitle` in tests counts the title's words (no `.first`),
   Mobile_Guidelines/routes say avatar → Settings and Home tile → leaderboard, tokens for radius/spacing/text.
   The tiles' light gradient starts (sky #0EA5E9 ~2.8:1 under the white icon) are decorative: each tile has its
   words under it and the icon is hidden from TalkBack. 788 mobile tests; phone: demo, home, papers, start sheet,
   0 Flutter errors; demo left.
   F068 passing (2026-12-24): exam with a white header band (timer pill, Submit, a gradient bar of the share
   answered), option cards with a letter bubble (gradient and white once chosen; it pops in only at the moment it is
   chosen), Previous/Next pills. At normal text the subject pill and the flag (amber when flagged) sit above the
   question. At large text (> 1.5) the subject shares the number's line, the flag goes under the options, the bars
   are tighter, the answered bar is left out and Previous is a round arrow (tooltip and TalkBack say "Previous"):
   at 2.0 on 360x690 at least 100 px of the question is in view when it opens (BN 111 px). The timer pulses once at
   05:00 and once at each whole minute after (04:00, 03:00 ...), never endlessly, none under Reduce Motion. Answer
   sheet: a summary card with the legend, rounded cells (answered tinted, flagged amber with a flag, blank with the
   outline colour). Behaviour unchanged.
   Reviewer: FAIL (at 2.0 in Bangla the stem opened below the fold under the flag; a double pulse around 05:00),
   fixed, then PASS; its notes done (a no-pop test that can fail, a flag test at 2.0). 796 mobile tests; phone: exam
   at normal and largest font (font set back to 1.0), choose, flag, answer sheet, Submit, result; 0 Flutter
   errors; demo left.
   Exam-content reviewer: PASS. For F069: the student's flag is amber (AnswerColors.held) in the exam and on the
   answer sheet, the colour results/review use for "under review, not scored". Review must keep the two apart
   (a different colour or treatment for "you flagged this"), never amber with a flag for both.
   For F071: Settings has no licence page yet; add an "Open-source licences" row (showLicensePage) so the fonts' OFL
   texts (registered in main.dart) can be read in the app.
   F069 passing (2026-12-24): result with the mark on the gradient hero (counts up once from zero, exactly, ending on
   the reported text; a server mark is put in at once; none under Reduce Motion; TalkBack hears the whole mark),
   percent, counted, time, the comparison and "Updated paper" as pills, the status as a white pill; count tiles
   two to a row (one at large text); by-subject card with bars of right / counted that fill once. Review: filter
   pills (shared FilterPill, still ChoiceChips), cards with the outcome chip and the subject, letters in circles
   (filled red for your wrong answer, green for the correct one; ink chosen by contrast), the explanation in a tinted
   box. The student's flag is grey, held stays amber. Departures from the canvas in D-045 (review stays a list).
   Phone (font 1.0 and 2.0, light and dark): found and fixed a bold stem (it made maths bold) and letters too small
   at 2.0; 0 Flutter errors; font, theme and language restored, demo left.
   Reviewer and exam-content reviewer: both FAIL on the same blocker: when the server's mark arrived, the result
   (re-read through `resultProvider`, which Riverpod 3 marks loading-with-the-old-value) showed a spinner and then
   counted from 0.00 again; the tests' in-memory database answered too fast to show it. Fixed: the last result stays
   on screen while it is read again; a test with a slowed store checks every frame (no spinner, only 61.75 or 61.50,
   the same CountingMark). Also: the change pill's arrow now goes up, down or flat with the sign (it always rose),
   and "Back" is the main button when there is nothing to review (now tested). Not done (low priority): large-text
   checks use `textScaler.scale(1)` as the other screens do; a caption under the subject bars ("right answers").
   Both reviewers then PASS. 814 mobile tests. Final build on the phone: a demo mock to the result (−0.25 with a real
   minus) and review, 0 Flutter errors, demo left, font 1.0.
   F070 passing (2026-12-24): practice setup on a gradient hero, subject and count as filter pills in a card, a
   gradient Start pill (loading while it starts); drill with "Question n of m", a thin progress bar, the subject
   pill and the outcome chip (still a live region), option cards with the shared letter circles (outlined until
   answered, then red for yours if wrong and green for the correct one), the explanation box, pill Skip/Next;
   summary on the hero with the counts as cards. Shared parts moved to core/widgets/answer_parts.dart (the review
   uses them too). Phone at font 1.0 and 2.0: the subject pill vanished on the grey ground, given its own tint;
   0 Flutter errors; font set back to 1.0, demo left. Reviewer and exam-content reviewer: PASS; their notes done (a
   drill test for "no explanation"; the box's key renamed explanation-box). 824 mobile tests.
   F071 passing (2026-12-24): Progress with readiness on the gradient hero (the shared ring, now
   core/widgets/readiness_ring.dart) and its inputs, the weakest subject, accuracy by subject with bars that fill
   (shared core/widgets/fill_bar.dart, also the result's bars) and each paper as cards with chips; the leaderboard
   with pill tabs, your place on the hero, rank badges and your row marked with "You"; Settings in cards under their
   headings with a new "Open-source licences" row (the fonts' OFL); Notice rounder with a hairline border; the target
   picker's error state a pill button. Both reviewers PASS; their notes done (Try again tests check the pill button, an
   empty-state card test). On the phone (light, dark, font 2.0, licences page): uiautomator showed "Account" read as part
   of the Leave the demo button and the About text as part of the licences button; each made its own node, with a
   test, and checked again on the phone. 0 Flutter errors; demo left, theme Same as the phone, font 1.0. 848 mobile
   tests. For the human (D-045): the ring and bars fill in 600 ms, above Rules E6's 300 ms (since F047).
   For the human: the exam-content reviewer left a 2.7 GB scratch copy of apps/mobile at
   /tmp/claude-1000/s/108517934721/scratchpad/mob (outside the repo); neither of us may run `rm -rf`, so delete it
   when convenient (a reboot also clears it).
1. Phase D complete. F046 passing: the human walked through docs/Demo_Script.md on the phone (all fine, no issues)
   and approved it on 2026-12-24. Next (human): the client demo per docs/Demo_Script.md; if approved, the human opens
   the P1 gate and says "continue". Agents start no P1 feature before that.
   Prepared by the agent on 2026-12-24:
   - Cold start (NFR-P3), release build 1.0.0 on TMRV07P5G / Android 16, `am start -W` after `am force-stop`, 6 runs:
     TotalTime 313, 245, 252, 245, 230, 233 ms (median ~245 ms) to the first frame, which is the sign-in screen (the
     phone is signed out; a demo session is not kept between launches). Not yet measured: cold start straight to
     Course home for a signed-in student (needs course-service reachable from the phone), and on a 3 GB phone (this
     one has 7.6 GB).
   - The demo flow (Try the demo → target → paper → answer, flag, reopen → submit → result → review) passes on this
     phone as `integration_test/exam_flow_test.dart` (F045); 0 crashes.
   - For the human, from docs/Demo_Script.md: step 12 (leaderboard) and the signed-in path need course-service
     reachable from the phone (the tunnel lacks port 8100, and a release build allows HTTPS only: Q-12); step 14
     (airplane mode) changes the phone, so it was left to the human.
   - The CI APK (`latest` release) is signed with GitHub's runner debug key, not this machine's: it won't install
     over a locally built app (`INSTALL_FAILED_UPDATE_INCOMPATIBLE`); uninstalling first wipes the app's data on
     the phone. Not done without asking.
1. F045 passing (the L3 gate, D-044): `integration_test/exam_flow_test.dart`. Demo: Try the demo → DU Unit A English →
   Papers → 2025–26 paper → right, wrong, flag → a new app over the same database file → Continue your exam: same
   attempt, same end time, time left not increased, answers and flag kept → Submit → result counted from the bundle's
   key and rules.json (Mark 0.75, 1/1/84, 4 under review) → Review: Wrong (1) shows the chosen and the correct option.
   Signed in: fake Campus365 in the app, real course-service validating `e2e-token` against
   `apps/backend/tests/e2e/fake_campus365.py` (`infra/docker-compose.e2e.yml`) → targets and papers from course-service
   → a mock checked by the server (mark −0.25 from the server). `verify.sh e2e`: first emulator (a phone only via
   E2E_DEVICE: `flutter test` uninstalls the app), fails without docker, checks the stack serves DU-A-en, then deletes
   the synthetic attempts and restores the normal stack (also on Ctrl-C). Debug builds allow plain HTTP to
   10.0.2.2/localhost/127.0.0.1 only. The F037 kill check is opt-in (`F037_KILL_CHECK=true`). Code review: FAIL (no
   docker only skipped the signed-in flow; the end time unchecked) → fixed with the should-fixes; PASS. The old
   `settle` silently waited 20 s on the readiness ring (a determinate indicator): now only loading indicators count.
   Emulator: pixel_api36 (API 36, KVM), `verify.sh e2e` +6 ~1.
   device check: TMRV07P5G / Android 16 (BS88823AA14C0601334): exam_flow_test built as the app (tunnel, §9 step 4),
   All tests passed (+2 ~1: signed-in skipped, no port 8100), 0 errors, normal release app reinstalled; no UI change,
   so no EN/BN walk-through. An earlier `flutter test integration_test -d <phone>` (failed to connect) may have
   uninstalled and reinstalled the app, resetting its saved data on the phone (target, language, theme).
   CI: the Release APK run stopped at the artifact upload (Actions storage quota full); the default branch now skips
   the artifact and the upload elsewhere is best effort. `latest` release: `studyroom-course-273d418.apk` (D-043).
   Next: F046 is `manual:` (the human walks through docs/Demo_Script.md on the phone and records the cold-start time);
   then phase D is complete and the P1 gate waits for the client.
1. F044 passing (Settings, D-042): `/settings` from a gear on Course home; language and theme (Same as the phone /
   EN / বাংলা, Light / Dark) applied at once and kept as drift preferences (not cleared at sign-out); target + Change
   target (back to Settings); Sign out / Leave the demo; About (version in the language's digits, disclaimer,
   sources; Q-22 ASSUMED). Code review: FAIL (Latin digits in the Bangla version) → fixed with the should-fixes;
   PASS. 21 settings + 6 app tests, 703 app tests, 14/14 mutants. Phone: signed in and demo, EN/BN, dark, 2.0, sign
   out and leave the demo from Settings, Change target back to Settings; 0 Flutter errors; phone restored.
   F043 passing (Study Room leaderboard, D-041): `/leaderboard` from Progress (signed in only), Weekly / Monthly /
   All time, own row by `is_current_user` / `user_id`, documented shape only (Q-04) else "not available" (logged
   `c365_shape_error`), one refresh on a refused token only for the session the token was read in
   (`currentToken` / `renew` / `expireIf`). Code review: FAIL ×2 (a late refusal could store A's token beside B's
   uid or expire B; then the "during the refresh" tests never let the refresh start), fixed; PASS. 682 app tests.
   Phone: demo shows no card; signed in (test account, beta API) all three tabs load in the documented layout
   (Monthly 2 rows, the others empty, "not on this leaderboard yet" correct), BN at 2.0 fine, 0 Flutter errors,
   phone restored. The phone still can't reach course-service (port 8100 not carried by the tunnel), so the board
   was opened from a temporary entry with the target fixed (not committed).
   F042 passing (Progress screen, D-040): `/progress` from the
   phone's stored attempts (same source as Course home), readiness + inputs, weakest subject after 10 answers (Q-21)
   with Practise, accuracy by subject, per-paper best/last with See last result, first step for a new student.
   Reviews: code PASS, content PASS (numbers equal course-service's own code on the 4 demo papers; 400 random
   best/last cases); should-fixes done (tie order by note code, mark/percent string, no-answers line, "not answered"
   wording, stored end-to-end test, BN readiness digits). 32 progress tests, 644 app tests, 17/17 mutants. Phone:
   EN 1.0 numbers recounted from the phone's database (7 mocks, physics 2/12, best/last per paper), Practise →
   Physics preselected, See last result → that result; BN 2.0 fine; 0 Flutter errors; phone restored.
   F041 passing (subject drill, D-039): `/practice` setup, `/practice/drill`,
   drill sessions in `exam_sessions` (mode drill, status drilling), queued per set, order derived from stored attempts,
   bonus and held left out, a newer listed release fetched once (offline the stored copy), setup re-read on every
   bundle save (`AppDatabase.bundleSaved`, not a drift watch: those hang widget tests). Course home counts drills.
   Reviews: code FAIL → PASS (stale setup fixed; refetch cap and save-signal test added), content FAIL (hang) → PASS.
   43 practice tests, 610 app tests; mutants 20+5+1, all but 2 equivalent caught. Phone: EN 1.0 + BN 2.0 drill
   (wrong ক → ঘ 3 : 1 correct, explanation), 0 Flutter errors, phone restored to 1.0 / system language.
   F040 passing (review screen, D-038): `/review/:attemptId` from the result screen; same engine as the
   result; held/bonus badges, filters with counts, subject chips. Reviews: content PASS, code PASS (should-fixes done:
   GradingError without retry, unreadable explanation said so, held explanation hidden (Q-20), "Right", subject
   link, more tests); content re-check PASS. 24 review tests, 566 app tests; 14/14 mutants. Phone (TMRV07P5G):
   on-device tests 3/3 files pass; EN 1.0 demo mock → Result → Review: Wrong 2 / Not answered 81 / Flagged 1 as the
   result, held Q8 no key; BN 2.0: ৯০/১/৮৯/০ counts, letters ক-ঘ, diagrams, nothing cut; 0 errors. Phone restored. F039 passing (D-037): result screen `/result/:attemptId`, `sync_queue` (drift v5, one
   transaction with the hand-in, exact body resent, backoff 30 s→6 h, 409 read back and kept only if it is this attempt,
   401 stop, owner uid pinned and re-checked with the token before each send), `StoredActivity` (readiness and best
   score from stored mocks, coverage against the current release), hand-in notice on Course home, sign-out unsent
   warning. Review round 1: content PASS (5 should-fixes), code FAIL (wrong-account race, BN digits, untested HTTP);
   all fixed with tests. Phone: EN 1.0 + BN 2.0 demo mocks → result (fixed: BN digits, minus sign, cut title).
   Re-review: content PASS, code PASS (should-fixes done: token-pin test, sign-in clears an old token before the
   uid, 401 wording). Tests: whole app 542; 25 mutants, 23 caught (2 equivalent). Next: F040.
1. F037 passing (D-035). `lib/domain/timer.dart` (elapsed never goes down; on Android counted from the
   boot clock saved with every tick/tap, so clock changes running, asleep or killed change nothing; wall clock only
   after a restart or without a boot clock, Q-19), `core/platform/exam_clock.dart` + `MainActivity.kt` channel
   `studyroom/boot_clock`, `features/exam/domain/exam_paper.dart`, `core/db/exam_store.dart` + drift schema 4,
   `features/exam/data/exam_controller.dart`, `core/content/rules_asset.dart` (one rules loader). Sign-out wipes the
   exam tables. **Review round 1:** content review PASS (36 answer sheets × the server's grading: 0 differences) with
   2 should-fixes; code review FAIL: (1) no test proved drift is written before the state (two reorder mutants
   survived), (2) a clock set back while killed or asleep gave time back. Both fixed: failing-store tests + a
   state-snapshot test; the boot clock. Also: an exam that can't be graded/parsed on reopen is handed in ungraded
   (never left running, which blocked every new mock); a failed reopen submit is retried by the ticker; index declared
   on the table; store stream closed; logs in the phone test reduced to "phase n passed". Tests: timer 22, exam 89
   (controller + paper), db upgrades v1/v2/v3→4; all pass. 26 mutations: 25 caught, the survivor was an unreachable
   branch (removed); the code re-review's own run found 2 more survivors (submit without a boot reading; a forward
   change while killed), now tested. Code re-review PASS; content re-review PASS
   (36 sheets × course-service again: 0 differences; ungraded hand-ins keep every answer row). Last fix: a rules file
   that can't be read hands the exam in ungraded too (tested). Phone (TMRV07P5G / Android 16): upgrades 2→3 and 3→4 ran on the real app database (target
   picker, Papers in BN, Course home, leave demo: no errors); kill test phases 1-3 pass with the boot clock saved.
   Run: build `-t integration_test/exam_kill_test.dart --dart-define=F037_KILL_CHECK=true` (D-044), install, launch, `am force-stop`, relaunch within the
   minute, `am force-stop`, wait > 1 min, relaunch; `logcat -s flutter` shows `F037 phase <n> passed`. Normal build
   reinstalled, phone restored, screenshots deleted.
0. F036 passing (D-034): `features/papers/domain/paper_rows.dart` (`PaperRow`: best percent per paper,
   downloaded, updated = saved release ≠ listed release, exact negative marking), `presentation/papers_screen.dart`
   (`papersListProvider`; course title and count, per paper: year (+ set label), language version, questions ·
   minutes, held and bonus counts, negative marking or none, English/Bangla twin, best or "Not taken yet", saved or
   "Downloads when you open it", Updated badge + note, source line; offline banner, errors, target no longer served,
   empty, pull to refresh), `core/l10n/digits.dart`. 18 new strings. Tests: `test/features/papers/domain` (4) and
   `test/features/papers/presentation` (17, EN and BN, every state, text scale 2.0 both languages); all app tests
   pass. 8 mutations, all caught. Device check (TMRV07P5G / Android 16, demo build): EN with the real demo data (DU
   Unit-A 2025–26: Bangla version, 89 questions, 6 under review, −0.25, "Also available in English"; 2024–25: 90
   questions, no twin line (its English twin is not shipped); both saved), BN at
   font 2.0 in dark mode. **The phone showed the fact icons left at 20 dp beside doubled text** → they scale with the
   text now (a test checks 20 → 40); re-checked on the phone. Phone restored, screenshots deleted.
   Code review PASS. Should-fixes applied: the screen test's best mock is now in the middle (a "last mock" mutation
   survived the verify command before, caught now); no Updated badge on a stored list offline (it may be older than
   the saved paper; tested); the list's source line recorded as Q-18 ASSUMED; a no-op assertion removed; the domain
   test reuses `testMock`. Moving `CourseActivitySource`/`MockRecord` out of course_home → Noticed for F037.
   Content review PASS (every row of the 3 demo courses matched against the bundles, EN and BN). Should-fixes applied:
   `SetSummary` refuses a malformed negative mark (abc, -0.25, 0.333, "", 1e-1; tested); offline, a paper not on the
   phone says "Not on this phone yet. Connect to the internet to download it." (tested); the held line says
   "questions under review". Held-and-bonus counted as bonus in course-service → Noticed. 19 strings in all. 3 more
   mutations, all caught. Final build re-installed on the phone: the list shows "6 questions under review, not
   scored", no error in the log; phone restored.
0. F035 passing (D-033): `features/course_home/domain/home.dart` (`CourseActivity`, `RunningExam`,
   `MockRecord`, `nextStep`: running exam first, even from another course; else the newest paper without a mock; else
   the one whose latest mock is the oldest (Q-17 ASSUMED); `readinessWith` via the Dart engine), `data/
   course_home_data.dart` (`CourseActivitySource`, `NothingStoredYet` until F037/F039 store exams; rules from
   `assets/grading/rules.json`; `courseHomeProvider`), `presentation/course_home_screen.dart` (course name, ring "—"
   never 0 and always "estimate", first step "Take your first mock" / suggested paper / running exam with minutes
   left or time up, shortcuts, offline banner, errors, target no longer served → choose another). 24 new strings.
   `Routes.exam(id)` for F038. Tests: `test/features/course_home` (33: 10 domain on the real rules, 23 screen in EN and
   BN with Bangla digits, every state, text scale 2.0 on 360×690 both languages); all 303 app tests pass. 8
   mutations, all caught. Device check (TMRV07P5G / Android 16, demo build): EN, BN at font scale 2.0 and dark mode,
   shortcut opens Practice, no crash; the Practice shortcut icon changed to the bottom bar's after the check; phone
   restored (light, font 1.0, app locale reset, stay-awake off), screenshots deleted.
   Code review PASS and content review PASS (readiness matches Python on 8 cases; counts and minutes match the real
   bundles). Should-fixes applied: the "Open the exam" target tested; "time is up" says the saved answers will be
   submitted (Exam_Engine_Spec §1), not "open it to submit"; minutes left tick down on a Home left open (a 5 s timer
   while an exam runs) and round up from microseconds; mocks tied on time are ordered by attempt id like
   course-service; contracts for coverage rounding, minutes and the phone-wide running exam written down; text scale
   2.0 also for the running-exam card, the no-papers card and the error notice; unused `fetchedAt` removed. 33 tests;
   the 4 new mutations all caught (the tie-break test was rewritten once, after its mutation survived). The rest are
   logged under "Noticed" (F037/F039, F038, auth 401). Final build re-installed on the phone: Course home opens in
   the demo with the matching Practice icon, no error in the log.
0. F033 passing (D-032): `core/content/rich_field.dart` (`RichField` html + latex_ok), `core/widgets/
   rich_question.dart` (our renderer on `html`: p/br/b/strong/i/em/u/span/sub/sup, lists, tables (fixed columns, spans
   row by row), data-URI img, inline `<svg>`, `<tex>` inline via `texBreak` + baseline-keeping sideways scroll, display
   `<tex display>` scrolling, `<mathml>` linearised with real scripts + note + `onMathFallback` once per field),
   `core/content/svg_markers.dart` (flutter_svg draws no markers: placed as `<g>`; unplaceable → note). Packages
   flutter_math_fork 0.7.4, flutter_svg 2.6.0, html 0.15.8. Strings: mathFallbackNote, diagramZoom, close,
   diagramIncomplete, figureNotShown. Tests: `test/core/widgets/rich_question_test.dart` (52: all 1974 fields of the 4 bundles at EN
   1.0 / BN 2.0 on 360×690, fallback exactly on the 6 latex_ok-false fields, every MathML token shown, 534404 reaction
   order + Δ above the arrow, styles, scripts, lists, tables, images, long/unbreakable/display maths, all 37 golden
   `.tex`, maths size ×2 at scale 2, diagrams light backing/240 dp/zoom/heads drawn/incomplete note) and
   `test/core/content/svg_markers_test.dart` (8: the real Q534399 heads and transforms, all 20 demo references,
   polyline mid/start-reverse, fixed orient/userSpaceOnUse/viewBox, path C/Q/T/relative/closed, shape transform,
   unplaceable cases). 16 mutations: 15 caught after strengthening 3 tests; 1 equivalent (an arc returning no
   vertices is refused by the empty-vertices check too).
   device check: TMRV07P5G / Android 16: `integration_test/rich_question_test.dart` built as the app (tunnel, §9 step
   4): all 329 questions rendered on the phone at EN 1.0 and BN 2.0 with no error, "All tests passed!"; held screens
   screenshotted and looked at: 534404 fallback reaction readable (CH₃CONH₂ + Br₂ + 4KOH →^Δ …) with the note;
   534399 diagrams on white in light and dark. **The first run showed its arrowheads missing** (flutter_svg has no
   markers) → `svg_markers.dart`; re-run shows all 4 options' arrows. 534432 maths (roots, fractions, subscripts,
   inline wrap) clean; 611213 `\text{ও}` renders; BN at 2.0: **the first run showed inline maths 4× too big**
   (double text scaling) → fixed, re-run matches the words. No crash; normal demo build reinstalled, phone restored.
   Content review PASS (all 20 arrowheads match a browser's placement and pixels; 1968 fields linearised
   independently, 0 mismatches; every MathML token kept; answers untouched). Its should-fixes applied: mover/munder
   now stacked (the Δ centred above the arrow, on the text baseline via `IgnoreBaseline`), single-letter `mi` italic
   only for Latin/Greek (the Bangla ০ in 534480 stays upright); tests for both, 3 more mutations caught.
   Code review FAIL, all fixed: (1) the sideways scroll's drawing was untested and (2) gave no sign of hidden content
   (64 inline parts overflow at BN 2.0; 534432's options differ at the end) → `RenderFitOrScroll`: shrink to fit down
   to the 1.0 size, then clip + fade + chevron on the hidden side, tests on the paint calls (clip, offset transform,
   chevrons) and the shrink; (3) an image with whitespace in its base64 vanished → whitespace stripped, any figure that
   can't be drawn (img, unparseable SVG) says "A figure in this question can't be shown." (`figureNotShown`). Also: all
   14 demo SVGs asserted drawn (non-zero, no note), heads take the marker's paint and the line's inherited stroke
   width, blocks inside sub/sup keep reading order, tests for display-maths scale, the 240 dp cap, table columns,
   mspace. 16 more mutations (the reviewer's 8 survivors among them), all caught.
   Phone re-check after the fixes (2026-12-23): all 329 questions again with no error; the Δ sits just above the
   arrow (534404); 534432 options and 611226 at BN 2.0 wrap at operators and fit the width; normal demo build
   reinstalled, stay-awake off, app locale reset, screenshots deleted.
   Code re-review PASS (all 3 blockers fixed, each with a test that fails without it). Should-fixes applied: the fade
   mask tested (a `ShaderMaskLayer` only while something is hidden; clear exactly on the hidden sides), the shrink floor
   tested at scale 2.0 (scale 0.5, same on-screen width as at 1.0), a shrunk part's baseline, a latex_ok=false field
   with no `<mathml>` gets the note; the reviewer's 5 surviving mutations now all caught. Display maths and tables
   without the edge sign → Noticed (none in the demo).
0. F031 passing (D-031): `/target` picker (university → unit → version only when both exist), `TargetController` +
   drift `preferences` table (schema v2, migration from v1), router sends a session without a target to the picker,
   sign-out wipes the choice (PrivateData clears every part, then throws the first failure), `Notice` moved to
   `core/widgets`. 27 tests in `test/features/onboarding` (grouping/sort/empty courses dropped; controller: per
   session, signed out never reads, unreadable → none, save before show, wiped → next student has none; redirect
   table; screen EN+BN: first run → picker without bottom bar, DU → Unit A → English → Course home, one-version unit
   chosen directly, back button and system back step up, demo asks too with badge, Bangla digits, loading/offline
   with and without a stored list/general error/empty/save failure, text scale 2.0, change later with the current
   one marked, a change opened from another page returns there, one back button, a slow save writes once with the
   choices disabled, a demo choice is forgotten at a form sign-in) + wipe, forgetTarget and migration tests. 211 app
   tests (JSON reporter). 14 mutations, all caught (one after making the signed-out
   guard observable). Found while testing and fixed: at 2× text the offline notice squeezed the list (now one
   scrolling list); replacing a target re-routed and rebuilt the pushed picker (the router now refreshes only when a
   target appears/disappears/loads, and the picker navigates with the router taken before saving).
   device check: TMRV07P5G / Android 16 (BS88823AA14C0601334): installed, no integration_test change, EN+BN checked on
   the real demo assets (Try the demo → picker with Demo badge → DU → Unit A/B with counts → versions with course
   titles → system back steps up → Bangla version → Course home; force-stop + relaunch + Try the demo → straight to
   Course home (saved in drift); Leave the demo → choice wiped → picker again; Bangla: headings, A/B ইউনিট, ১টি/২টি
   digits, ইংরেজি ভার্সন → কোর্স হোম), no crash, app log clean. Not checkable on the phone: the signed-in picker
   (course-service isn't reachable through the tunnel; the offline/error states are widget-tested).
   Code review PASS; its should-fixes applied: one back button (app bar back steps up from step 2; its tooltip is
   Material's `backButtonTooltip`, the label `BackButtonIcon` announces, so the `back` key was dropped), subtitle in
   ARB (`targetChoiceSubtitle`), a sign-in from the form forgets a leftover target (D-031), Q-16 (university names,
   BN unit letters), tests for the return path and the slow save (the reviewer's 4 surviving mutations now caught;
   "router taken before saving" is defensive, as the narrower refresh already prevents the rebuild). Re-checked on
   the phone EN+BN: one back button ("Back" / "ফিরে যান") steps up, subtitles "Bangla version · 1 past paper" /
   "বাংলা ভার্সন · ১টি বিগত প্রশ্নপত্র", Bangla flow → কোর্স হোম, no crash; phone restored.
0. F032 passing (D-030): `lib/core/api/course_api.dart`, `lib/core/db/app_database.dart` (drift: `bundles`,
   `catalog_cache`), `lib/features/papers/data/` (catalog models, Remote and Demo repositories, provider by session),
   `scripts/sync_assets.py` now ships `content/catalog/demo_sets.json` as `assets/catalog/`. 44 tests in
   `test/core/db` + `test/features/papers/data` (client: bearer, paging to total, refusal past 20 pages, statuses,
   shapes, no token → nothing sent, unsafe ids/tags never sent, 304 without a tag; store: exact text, one row per set,
   restart on disk; remote: first download, ETag revalidation, new release replaces, offline/timeout/503 → stored copy,
   nothing stored → error, damaged copy re-downloaded, 401/404 no fallback, offline lists marked with fetched_at, 404
   course forgotten; demo: real assets → 3 courses, counts 89/6 and 90/0 etc., twin only when shipped, every set opens
   byte-identical, fail closed on two releases/bad name/bad negative marking; provider: guest → demo, signed in →
   remote). 173 app tests. 14 mutations, all caught.
   Code review PASS (demo catalogue = course-service field by field on the real DB, only `academic_year` text
   differs; ETag round trip 304 on all 4 sets). Its should-fixes applied: tests for an `en` set, bonus, set label and
   both sort orders against file order (its 5 surviving mutations now caught), captive portal (302 / HTML 200) falls
   back to the stored copy, negative marking must be a JSON number, shape errors instead of casts, the device test
   uses a temp file it deletes (the old leftover file removed from the phone), carry-overs to F036/F037 in D-030.
   47 F032 tests. Device test rerun on the phone: 2 passed; normal demo build reinstalled, no crash.
   device check: TMRV07P5G / Android 16 (BS88823AA14C0601334): integration_test 2 passed on the phone (drift on
   Android: stored bundle read back after closing the database; the 4 demo sets load from the APK), run as the app
   entry point because the VM service can't cross the tunnel (Testing_Standards §9 step 4); normal demo build
   reinstalled, starts, no crash. No screen uses the repository yet (the papers list is F036); EN/BN not applicable.
0. F030 passing (D-028, merged from branch `f030-signin-awaiting-q01a` after the real sign-in): Campus365 dio client, secure token store, `SessionController`, router redirects, sign-in
   screen, launch screen, `AppTopBar` with the Demo badge, sign out (confirm, logout best effort, wipe). 57 tests in
   `test/features/auth` (client: token fallbacks, status mapping, limits unsent, no secrets in errors; session: launch
   me → refresh once → sign in again, offline stays signed in, expiry keeps private data, sign in/out, demo only with
   DEMO_MODE; widgets EN+BN: validation, errors with icon, busy state, demo badge on every tab, launch screen,
   expired notice, sign-out confirm, autofill only on success, text scale 2.0). 10 mutations, all caught.
   device check: TMRV07P5G / Android 16 (BS88823AA14C0601334): installed, no integration_test yet, EN+BN checked
   (sign-in, validation, wrong login against the beta API with a made-up account, offline in airplane mode, demo +
   badge on all tabs, leave demo), no crash. Found on the phone and fixed: leaving the form offered to save a refused
   password (autofill). Not checkable then without a test account: a real successful sign-in and sign out (resolved 2026-12-23, below).
   Code review FAILED (resolved 2026-12-23, below): blocker = no real sign-in checked (Q-01a). Its should-fixes are
   applied (D-028 "After review"): generations against races, storage failures, no retry, wipe spy tests (sign out
   wipes, expiry doesn't), email trim, no log interceptor, server-busy message, sign-out busy/failing wipe, Android
   data extraction rules. 70 tests in `test/features/auth` (129 in the app); the reviewer's 5 surviving mutations now caught (retry removal is equivalent:
   the launch check can no longer throw).
   Real sign-in checked 2026-12-23 on the phone with a human-supplied Campus365 test account (not stored anywhere):
   sign in against the beta API → Course home without the Demo badge; force-stop + relaunch → Course home (launch
   check); sign out → confirm → sign-in screen; relaunch → sign-in screen. Google Password Manager offered to save on
   success (expected: autofill finishes only on success); dismissed with Back, nothing saved. No crash, no email,
   token or password in the app's log; logcat cleared afterwards. The token parser's default chain read the real
   login response, and that token was accepted by `/auth/me`, which returned a valid `uid` and `username` (sign-in
   calls `/auth/me` with no fallback, and autofill finishes only after it). Which of the three token fields matched,
   and the real `/auth/refresh` shape, are still for a human to write in Campus365_Integration §6.
   Re-review after the real sign-in: PASS. Merged tree (with F034) installed on the phone: cold start → sign-in
   screen, no crash, crash log empty.
0. F034 passing (D-029): `lib/domain/exact.dart`, `grading.dart`, `readiness.dart`. 40 tests in
   `test/domain/grading_test.dart` (all 12 grading + 4 readiness golden cases, subject order, outcomes and count
   identity, -0.00, held-only subject, every refusal the Python engine has on plain ASCII decimals, OTHER_RULES / OTHER_READINESS with the
   Python test's numbers, exact half-up where a double would fail, the 4 real demo bundles). Cross-check Python vs
   Dart on 10,000 random inputs: 0 differences. 12 mutations caught (1 control equivalent).
   device check: TMRV07P5G / Android 16 (BS88823AA14C0601334): main build installed and started, no crash; the engine
   has no screen yet (it runs on the phone from F037/F045's integration_test).
   Content review PASS (132 answer sheets on the 4 real papers, Dart = Python). Code review PASS (32,000-case parity
   with random rules, 0 differences outside the decimal-string class in D-029; 37/43 mutations caught). Its
   should-fixes applied: extra precedence entry, `format` guard, `grade([])`, the Python percent table, readiness
   0.5 → 1, refused strings `5.` `1E-1` `1_0` `১`; both surviving mutations now caught. Carry-over to F037 in D-029.
0. F021 built (`app/modules/progress/`, D-027, Q-15 ASSUMED): 12 tests through real POSTs on the imported DU_B paper
   (new student → null readiness; two mocks → counts, best/last, A, C, minutes, readiness = engine; last-3 rule;
   held/blank not answers; coverage once per question and across releases; practice not a mock, capped 180 min;
   exact 7-day boundary; only my attempts and this course; 503). 12 mutations: 10 caught, 2 equivalent on real data
   (question ids never repeat across sets; the engine already nulls readiness before a mock). Content review PASSED
   (real POSTs on all 4 demo sets = its own grading). Code review FAILED (other-learner coverage untested; Q-14/Q-15
   table rows). Fixed, plus: distinct (set, question) coverage, minutes not after now, cap only untimed modes, C
   precision written into §6/D-027, API example 70, `visible_sets` public; 16 tests. Re-review PASSED; verified.
   Carry-over to the Dart readiness work: add a readiness golden case with a non-whole C (e.g. 100·k/173) via the
   grading-rules skill; the app's label says "last 7 days".
0. F020 built (`app/modules/attempts/`, D-026): tests on the imported DU_B paper (expected marks from the engine on
   the committed bundle; 0.2 marking from the DB column; held never scored; time cap; practice/drill without marks;
   idempotent replay incl. timezone/key order; 409 on other payload or other learner; lost-race replay; 404/422 codes;
   my-attempts list/detail; cached learner without a row; DB outage 503; refused rules stop start-up). rules.json now
   synced into `app/domain/` for the image. 13 mutations: 12 caught, 1 equivalent. Content review PASSED (24 mocks
   on the 4 real papers = engine and reference). Code review PASSED. Their should-fixes, all applied (D-026): subject
   order, `client_percent` (migration 0003), hash normalisation, time bounds, 500/503 split, POST built from the
   committed row, decimal-place check at start-up, 7 more mutations caught. Re-review FAILED on one point: the first
   POST echoed the client's offset (+06:00) while replay/GET gave UTC; fixed (stored in UTC) with a test, plus the
   hash's note_code tested directly, "-0.00" = "0", no exception text in `grading_failed`. 76 tests. Image rebuilt
   with this code and smoke OK. Round 3 PASSED. **F020 done.**
   **Carry to the app:** F032 resends the queued payload unchanged and on 409 reads `GET /attempts/{id}`; F037 builds
   `submitted_at` from monotonic time (never before `started_at`); F040 shows "Bonus" from the bundle (review rows
   carry no held/bonus flag). **F021:** practice/drill time is uncapped (≤ 7 days); cap or trim it before it feeds
   "minutes studied" and readiness.
0. F019 built (`app/domain/grading.py`, `readiness.py`, D-025): 70 tests: all 12 grading + 4 readiness golden cases,
   exact percent/half-up ties, no "-0.00", refused input and rules, every demo bundle graded against its own key
   (100%), all blank (0) and all wrong (-0.25 each). 10 mutations, each caught (one only after adding a 0.125 tie
   test). **F020 must ship rules.json in the image** (the image has only `app/`; D-025). Content review PASSED
   (16,000 random sheets on the real bundles = reference). Code review PASSED. Their fixes, all applied: refuse a
   float-built `negative_marking` (Decimal(0.2) turned 12.3% into 12.2%; F020 must read the DB column), refuse unknown
   rule keys, rules with every value changed (10 surviving mutations now caught; 13/13 of the reviewer's), Q-14 interim
   note, attempts rows in API_Design relabelled F020. 83 tests. **F019 done.**
0. F018 built (`app/modules/courses/`, D-024): 42 tests (auth on every route, paging, hidden course/set → 404,
   set summaries from the current release incl. `year_label`, bundle equal to the stored release and the committed
   file, ETag/304 incl. `W/`, lists and `*`, a new release changes the tag); 4 mutations each caught; contract
   regenerated. Content review PASSED (4 sets vs DB and files). Code review PASSED with should-fixes, all applied:
   one visibility query for every route, counts scoped to current releases, served-only twins, no `.tuples()`, no 404
   on the list contract, ETag tie to D-021 documented, 6 more tests (48 in all; 5 more mutations caught). Re-review PASSED. **F018 done.** Not phone-checked: backend only, no app change (§9 applies
   to `apps/mobile` features; F032 is the first that calls these routes from the phone).
0. F017 built (`app/modules/auth/`, D-023): 26 tests (cache hit/expiry/TTL 0, upsert, 401 x8, 503 x8, logs hold a
   uid_hash only); contract regenerated. Review round 1 FAILED (DB down gave 500; no test caught a missing commit):
   fixed with mutation-checked tests, plus a pending-writes guard and the bearer scheme in the contract. Re-review
   PASSED. **F017 done.**
1. F016 built (`app/clients/campus365/`, D-022): 93 respx tests (200/401/403/timeout/network/5xx/408/429/unknown
   shape, no tokens in logs or exception chains). Review round 1 FAILED (guessed `xp`/`points` leaderboard names);
   fixed: only documented names. Re-review PASSED. **F016 done.** Shapes stay assumed until Q-01a/Q-04. For F017:
   reject a missing/empty bearer with `auth_required` before calling the client.
2. F015 built (`run.py`, `store.py`, `demo.py`, `import` subcommand, migration `0002`, D-021); 26 tests. Real run:
   4/4 demo sets imported into the dev DB and written to `content/bundles/` (synced to the app); a re-run is
   `unchanged` with byte-identical bundles. Content review PASSED (329/329 questions vs source and DB). Code review
   FAILED (errors mis-reported as "no database"; university row rewritten on every run; importer change could
   overwrite a stored release's file); all fixed with tests, plus atomic writes, insert-or-ignore, downgrade guard,
   schema-revision check before a run. Re-review PASSED. **F015 done** (bundles committed). Dev DB `course` is at 0002
   with the 4 sets. The reviewer left an empty scratch DB `course_review_scratch` (safe to drop). F014 done
   (4f995e7). Carry-overs:
   - **F033 (device):** Bangla *words* in formulas now fail safe (DU_A_2025-26 611208, 611222 explanations show the
     fallback). Single letters (`ও`, 611213/611242) stay `\text{ও}`: confirm they render on the phone. Possible
     improvement (needs a device check): split a formula at a top-level Bangla word into `<tex>` + text + `<tex>`.
     `Math.tex` needs an inherited text style with fontSize and color. Add a Dart test rendering
     `content/fixtures/mathml/*.tex` (the renderer check so far ran only in a scratch project).
   - **F033 (fallback, from F015 content review):** Mobile_Guidelines §6 says a `latex_ok: false` field shows "raw
     text with maths removed": that would hide the formula a question depends on (DU_A_2024-25 Q534404 stem is "name
     this reaction" + the formula; 534409, 534480 lose the ion/reaction/angle). The fallback must show the `<mathml>`
     content (render it, or linearise it to readable text), never drop it. Also: DU_A_2024-25's twin
     (DU_A_2024-25_EN) is not a demo set, so the app must handle a twin it doesn't have.
   - **F033 (app):** rich HTML holds inline `<svg>` diagrams (render with flutter_svg; their colours are fixed dark
     `#0F172A`, so give diagrams a light backing in dark mode), `<u>` underlines, `<mathml>` (fallback: hide, show the
     note) and `explanation: null`; `answer: null` on held/bonus questions (D-020).
   - **Null answers (D-018):** held questions (all of them) and some bonus questions have `answer: null`. F014 must
     allow it in `bundle.schema.json` (done in F014), migration 0002 (done in F015),
     F019/F034 need a golden case for a held null answer; the null-answer *bonus* case waits for **Q-14** (OPEN: how
     it is counted; no demo set has one).
   - F015: `build_bundle` needs the raw EXAM JSON (`extract_exam_json`) for `source_hash`, which `ExamSet` doesn't keep.
   - F014/F015: scoring uses each set's EXAM `negative_marking` (Rule A3); the university default is only a fallback.
   - F015: sync ships **every** `content/bundles/<code>@*.json`, so `--write-bundles` must remove the previous
     release's file (old answer keys must never ship); the old release stays in the DB only.
   - F015: `demo_sets.json` says `"unit_code": "A"` while the catalogue says `"Unit_A"` (`bundle.unit_code()` maps it);
     `Catalog.get()` also returns UPCOMING notes, so check `is_published` (§4 step 1).
2. Phase D continues after the importer chain: `feature.py next` picks the order.

## Blocked
- F066 Android release (2026-12-25): waits for the human: the Play developer account, the privacy contact and policy
  URL, the upload key on their machine, the reviewers' test account, then the internal-track install
  (`docs/release/play_console_checklist.md`).
- Deferred by the human on 2026-12-25 (D-058), blocked as "deferred", nothing built: F055 XP sync (Q-02), F064 social
  sign-in (Q-05), F058 pricing (Q-03, free for now), F056 doubts (Q-08), F057 CampusMate (Q-09).
- (F075, F050, F061, F062 were unblocked on 2026-12-25 after the human's answers; F030 on 2026-12-23.)

## Open questions that will matter soon
- Q-01a (Campus365 login response shape): a real sign-in works with the client's default token chain (2026-12-23,
  phone). Still open: which field holds the token, and refresh/expiry details: a human pastes a redacted response
  into `docs/Campus365_Integration.md` §6.
- Q-04 (study-room leaderboard timeframes and shape) before F043.

## Noticed (out of scope for the active feature)
- 2027-01-02 (phone look of F126): a university's page opens on "Admission" also when that part is empty (82 universities now have an
  introduction, many without admission facts); it could open on "Overview" then. Told to the human; not built.
- 2026-12-28 (F104 reviews): the admin view of a reported question shows only `answer` (reports/service.py:86), so
  for an "A,B,D" question staff see A as the key; show `accepted` there. Several explanations in the JU sets start
  with the bank's internal review notes ("J2 held review:", "Settled 19 Dec:"), which students will read: only the
  source can change them. JU_A_2017-18_S2 Q63's stem shows "i8n^{-3}" as plain text (no maths markup in the page).
- 2026-12-28 (F103 review): an older-format set's release is named from the catalogue's `updated_at`, so if the bank
  bumps that date on an unchanged page, the next sync makes a second release with the same `source_hash` and makes it
  current (safe: the old one stays for its attempts; only noise). If bulk date bumps turn out to be common, skip a new
  release whose `source_hash` equals the current one.
- 2026-12-26 (F096 content review): while a timed mock is running, the student can leave it and open Practice; the
  subject drill, flash cards, the quick quiz and the recommended drills draw from every downloaded paper, the running
  one included, so its answers and explanations can be seen before it is handed in (spec §7 guards this only for one
  paper practised, F093). Not new in F096. Follow-up: leave the running mock's paper out of the practice pool.
- (2026-12-26, F092 review) This machine and CI run the tests in UTC, where a date rule comparing UTC dates instead
  of the phone's local dates passes too. Consider a `TZ=Asia/Dhaka flutter test test/features/course_home
  test/features/reminders` step in `scripts/verify.sh` (F092 checked it by hand: 86 passed in UTC, Dhaka, New York).
- 2026-12-26 (F090 review): `StatTile` and `SegmentedChoice` shrink their words to fit; at text scale 2.0 in a
  narrow slot that can draw them smaller than at 1.0. The screens using them (home and result tiles F092/F095, the
  university tabs F098) must give them more room at a large text scale (stack, wrap or scroll), checked in BN at 2.0.
- 2026-12-26 (F088 review): a run doesn't check its lock connection while it goes. If that one connection drops
  mid-run, Postgres frees the lock and a second import could start, close the live run as Interrupted and overlap
  it. Unlikely (same host); a guard would be a `SELECT 1` on the lock connection in `run._progress`.
- 2026-12-26 (F088 deploy): the first deploy with the lock swaps a catalog-sync without it; deployed outside the
  21:00 UTC sync window, so no old run could be going.
- 2026-12-26: the flaky students test below failed `verify.sh check` once more during F088 (passed on the rerun).
- 2026-12-25 (F087 review): `apps/admin/src/pages/students.test.tsx` "needs the username typed exactly…" is flaky
  (about 1 in 6 full `npm run verify` runs, 0 in 10 alone, at HEAD too): it checks with a plain `getByText` right
  after an async navigation (lines ~325-327). Could turn `verify.sh check` or CI red at random; a `findBy` fixes it.
- 2026-12-25 (F085 review): `mypy --strict` over the tests fails in `tests/importer/test_import_cli.py:635`
  (attr-defined `app.importer.run.fetch_exam_page`); `verify.sh` runs mypy on `app` only, so it isn't caught.
- 2026-12-25 (F082 review): `app/importer/run.py`: a `CancelledError`/`KeyboardInterrupt` during the re-grade, after
  `store_set` set the outcome to `imported`, rolls the set back but leaves `outcome` imported and `error` None (it
  counts in `sets_ok`); an error from `withdraw_sets` that isn't a `DBAPIError` leaves the run's row unfinished (the
  console then shows it running, and Late after 6 h).
- 2026-12-25 (F082): migration `0009` builds `ix_attempt_submitted_at` with a plain `CREATE INDEX`, which blocks writes
  to `attempt` while it builds: fine at today's size; use `CREATE INDEX CONCURRENTLY` for later indexes on big tables.
- F066 (2026-12-25): NFR-S5 "rate-limit attempt submits per user (P1)" has no feature and is not built (no limiter in
  course-service). Needed before a public release; listed in `docs/release/play_console_checklist.md` §6.
- Deployed course-service (D-066): the Postgres volume on the VPS has no backups. Needed before real students use it.
- Logs' `uid_hash` (auth/service.py:66) is an unsalted sha256 cut to 16 hex characters: if Campus365 uids can be
  listed, the hash can be reversed by trying them. The privacy draft says "a shortened hash"; salting it (a secret
  outside git) is a separate change.
- Deployed course-service: Docker log rotation is not set in `infra/deploy/docker-compose.yml`, so logs grow until a
  redeploy; the privacy policy's `{{LOG_DAYS}}` needs a rotation to match (checklist §0).
- F079 review (2026-12-25): POST /attempts accepts any stored release, visible or not (attempts/service.py), so a
  learner who knows a withdrawn set's note code and release name could post a junk attempt and then fetch its full
  bundle through the F079 fallback. Ranked-only sets stay protected (409 `ranked_only`) and the content was public
  before. A fix would refuse uploads on a hidden set unless started before it was hidden (needs a decision: an
  offline attempt on a set withdrawn meanwhile should still count, D-026).
- F061 review (2026-12-25), left as is: the report's retry on a learner row lost to DELETE /me is tested with a mocked
  failure, not a real one (a real foreign-key failure would roll back the test's own transaction); the note's
  code-point limit drops a keyboard's composing region at exactly the limit (only a Bangla phonetic keyboard typing
  past 500 could notice). The phone couldn't send a real report: course-service isn't reachable from it (port 8100).
- For the human: the local check's database `course_admin_check` on the compose Postgres can be dropped (test data only).
- Guide data (F075 review, 2026-12-25): BUP's circular says one application fee (1200 taka) covers all three faculties
  (FST, FET, FMS), but the guide shows 1200 on each unit, which reads as 3600. `Unit` has no fee note; an admin
  should add a note (eligibility or a new field) or the schema a `fee_note`. SAUST and Sunamganj SSTU both have the
  short name "SSTU" (both sourced).
- iOS app icons are still Flutter's default (F073 did Android first): make the AppIcon set from the brand kit's
  1024 px app tile when iOS work starts.
- Guide data gaps (F075, 2026-12-25): admission facts for CU, JU, KU, CoU, SUST, BUET, KUET, CUET, the GST and
  agricultural clusters, the medical (MBBS) test and IUT (Q-37: sites behind bot checks, browser-only or not answering;
  IUT also needs an ownership the schema lacks); seats for every unit; department lists; transport routes and costs;
  living costs; hall capacities; private universities' locations (no coordinates collected). Shariatpur Agricultural
  University has no source yet.
- F059 (reviewer, 2026-12-25): a tap on the switch in the few ms before the saved time
  has loaded would show Off over a saved reminder (harmless: turning on again schedules the same).
- F063 (reviewer, 2026-12-24): readiness (`stored_activity.dart` `_scoredIn`) counts every right answer of an older
  release when the current release's bundle isn't on the phone, including questions held in the newer release.
  Old fallback ("not on the phone yet"), but deleting a download now reaches it easily. Coverage only (capped at
  the scorable count; no mark changes). Better: read the held list from the course listing, or skip those answers.
- F060 (reviewer, 2026-12-24): a submit that loses the race to Delete my course data's learner-row lock fails its
  foreign key inside `attempts/service.py`, which treats constraint errors as a 500 whose logged traceback includes
  the uid in the SQL parameters. The data stays right (the phone retries; `ensure_learner` re-creates the row), but
  the 500 and the uid in that traceback are old behaviour worth fixing (map to 503, log the error type only).
- F060 (2026-12-24): the signed-in delete row and dialog weren't checked on the phone: port 8100 isn't in the
  tunnel (Testing_Standards §9.2: `-L 8100:localhost:8100`). Covered by widget tests, as for F052.
- F054 (reviewer, 2026-12-24): Practice's start guard refuses, without a message, while a drill or a deck is open
  (it covers the push transition). Every way off those screens clears or finishes the state today; a future redirect
  that removes `/practice/drill` or `/practice/flashcards` some other way would leave the three start buttons dead
  until the next session change.
- F053 (reviewer, 2026-12-24): `mistakesToFixProvider` and `DrillController.start` both parse every stored attempt's
  bundle (`pastAttempts`) on the UI isolate each time the sync revision, a running mock or the papers change; this
  grows with history. If Practice gets slow for heavy users, cache parsed papers by attempt id or move it to an isolate.
  Also `pastAttempts`/`mistakesPerSession` make practice ↔ mistakes import each other; a shared module would be tidier.
  Not covered by a test: the count refreshing after a mock is handed in while Practice stays open (the watch of
  `runningExamOf`, same pattern as progress_data); driving the exam controller in a widget test hung twice.
- F052 (reviewer, 2026-12-24): stem/option html is compared exactly, so an importer converter or cleaner change between
  two releases would make every answered mock "an answered question was reworded" and keep the old key's mark. Watch
  the "not re-graded" lines after the first real corrected release; if common, compare normalised text. Also
  `regrade_set` now runs for every set on every run: attempts that can never move are re-locked and re-reported
  nightly (fine at today's scale; a skip marker would stop it growing). No 503 tests on the corrections routes.
- (F051, content reviewer) DU_A_2026-27_BN is imported with a 90-minute duration; every other DU Unit-A year
  (2019-20 to 2025-26) is 45 minutes. The page itself says `duration_min: 90`, so it comes from the source; worth asking
  the question bank team (it now sits in the demo course DU-A-bn). DU_A_2025-26's 89 questions also come from the source.
- (F051, live dry run 2026-12-24) `import --all --dry-run` against the real catalogue: 52 of 88 published sets pass;
  36 are refused by the existing page/cleaner checks (correctly: nothing partial is imported). By reason:
  8 pages lack `held` and `release_version` (older page format: DU_A_2023-24_EN, DU_A_2021-22, DU_A_2020-21_EN,
  DU_A_2018-19, DU_A_2017-18, DU_A_2016-17, DU_A_2015-16, …); 14 have options other than A-D or answers outside A-D
  (5-option papers: DU_C_2016-17, DU_C_2015-16, DU_IBA_2015-16 to 2019-20, JU_A_2017-18_S2, JU_D_2021-22_S5, …);
  10 have `<small>` in a stem (the cleaner would lose it: DU_A_20xx_BN, JU_A_2021-22_S4, JU_D_2016-17_S1, …);
  4 have MathML the converter doesn't handle (`mfenced open`, `mspace linebreak`, `mmultiscripts`: DU_A_2022-23,
  DU_A_2020-21, DU_A_2019-20_EN, JU_A_2017-18_S1). Each needs the question bank team (pages) or an importer change
  with a fixture (cleaner/converter); 5-option papers also need a product decision (the exam engine is A-D only).
- (F069 phone) In the demo's DU Unit-A English paper, question 3 (multiplying the binary numbers 1110.11 and 101.10)
  is tagged Physics; it reads like ICT. The tag comes from the question bank through the importer, so it can only be
  fixed there (docs/Content_Pipeline.md). Worth a look by whoever checks the content.
- (D-043) The Android manifest allows no cleartext HTTP (no `usesCleartextTraffic` / network security config), so
  any build pointed at `http://…:8100` can't reach course-service (Android 9+ blocks it); the phone checks so far used
  demo mode. A demo against the local stack needs either an `https` course-service (Q-12) or a debug-only network
  security config allowing `localhost`.
- (F044 phone) A signed-in student whose course list can't load (course-service unreachable, nothing stored) is stuck
  on "Choose your target": that screen has no Sign out and no Settings, so the only way out is to clear the app's
  data. Add Sign out to the picker's first step (or its error state).
- (F044) `analysis_options.yaml` has no `strict-inference` / `strict-raw-types`: `for (final c in list ?? const [])`
  made `c` dynamic and `Text(c.title)` (a `Label`) compiled; caught by hand. Turning them on may flag existing code.
- (F042 review) A stored result with a negative `percent` makes the readiness engine throw (`readiness()` refuses
  percents outside 0–100), so Course home and Progress fail to load ("can't load your course"). Both engines clamp at
  `percent_floor` 0, so only a damaged row can do it; `AttemptResult.fromJson` should refuse a percent outside 0–100.
  Progress paper cards already show such a percent as 0.
- (F042 review) "Practise <subject>" on Progress opens Practice with that subject only when a downloaded paper has
  questions in it; otherwise Practice silently selects its first subject (the weakest can come from a paper no longer
  listed or not downloaded). Hide or relabel the button then.
- (F042) `SectionPlaceholder` and the `sectionComingSoon` key are no longer used (Progress was the last placeholder);
  remove them.
- F040 content review: `RichQuestion.onMathFallback` (the `math_fallback{question_id}` event) is passed by no screen
  (exam or review) and the app has no analytics yet; wire it when analytics lands.
- F040 content re-check: when a paper parses but this build's engine refuses to grade it (a rules change in an app
  update), the result still shows "Review answers", which opens "This paper can't be shown on this phone." Honest,
  but a dead end; hide the button then (the result data would need to try grading).
- F040 → P1 FR-16: the review re-grades stored answers; when corrections re-grade old attempts it must read the stored
  per-question outcomes so it matches a server result (D-038).
- F039 result screen (seen in F040): the held count uses an hourglass icon; Mobile_Guidelines says held = amber + info
  icon. The review uses the info icon. Align the result screen in a later touch.
- F039 → L3/demo (code re-review): sending attempts to course-service has not run on the phone; the phone checks
  used demo mode (nothing is sent). Check it once a course-service the phone can reach is up (staging, or the dev
  machine through the tunnel), with a real sign-in: hand in → "Checked by the server."
- App-wide (from the F039 phone check): `AppTopBar` titles are cut with an ellipsis at text scale 2.0 on 360 dp,
  worst beside the Demo badge (e.g. "Start a mock", "Answer sheet", "Course home" in Bangla). The result screen moved
  its title into the page; the other screens need the same (or a two-line app bar) with a test per screen.
- Dev phones only (from the F038 content review): `ExamPaper.parse` now requires `source`. A running exam saved
  before F038 from a paper without `source` fails to parse on reopen and is handed in ungraded (F037 path). Every
  shipped and imported bundle has `source`, so no student phone can hit this.
- F035 (left from the F037/F039 item): a running exam from another course shows no paper name on Course home: carry
  the year label in `RunningExam`.
- F018/F032 (from the F036 content review): a question both held and bonus is counted in `bonus_count`
  (course-service `courses/repo.py:85` and the demo repository): the list would say "1 under review" and "1 bonus
  question" for it, while held always wins (golden case 12) and D-018 says bonus excludes held. Count bonus as
  `bonus and not held` in both, with tests. No demo set has such a question.
- F037 (from the F036 review): `CourseActivitySource`/`MockRecord` are shared by Course home and Past papers; move
  them out of `features/course_home` (e.g. `lib/domain/` + `core/`) when F037/F039 put drift behind them.
- Auth (from the F035 code review; predates F035): nothing handles `CourseApiUnauthorized` (a course-service 401).
  Campus365_Integration §5 / Rule I4: refresh once, retry, else sign out with "Please sign in again". Course home now
  shows the general error with Try again (sign out stays in the app bar). Needs a feature of its own (F030 area).
- F037 (from F033 review): the formula sideways-drag will compete with a horizontal question pager; the question-level
  `svg` field (always null in the demo) is not drawn by RichQuestion, so F037 owns it; RichQuestion must not sit in
  IntrinsicWidth/IntrinsicHeight (AlertDialog content). Hit-testing inside a scrolled formula isn't tested (nothing
  in a formula is tappable).
- Display maths and wide tables (F033 code re-review): they scroll in a plain `SingleChildScrollView`, without the
  fade and chevron inline maths has (`RenderFitOrScroll`). The demo sets have 0 display `<tex>` and 0 tables, but the
  importer emits `<tex display>` for `display="block"`: give them the same edge sign before such content ships (P1).
- MathML fallback (F033 content review; none occur in the demo sets): `mathvariant="bold"` is ignored (vector
  notation), `mfenced` uses only its first separator, `menclose` shows only its content (a strike would be lost),
  accents (x̄, v⃗ as `mover`) stack but aren't drawn as accents. DU_A_2024-25 Q534409's formula has a baseline `2`
  after `(NH₄)` (`<mo>)</mo><mn>2</mn>`), as published: report upstream (Q-13).
- DU_A_2025-26 Q611208's stem starts with "।" (danda) where the source seems to mean the length symbol `l`
  ("। দৈর্ঘ্য ও A প্রস্থচ্ছেদের…"); kept as published (Rule A1); report upstream (Q-13).
- Screen readers: flutter_math_fork draws formulas without a spoken label; F037/F040 (exam, review) should give each
  question a readable label (e.g. the formula source or a spoken form). F033 wires `onMathFallback`; no analytics
  module exists yet to record `math_fallback{question_id}` (the exam screen passes the id when it does).
- F035 Course home must handle a saved target that is no longer in the course list (a withdrawn course, or a demo
  target after the real catalogue changes): today it counts as chosen, with no tick in the picker (F031 review).
- Progress tests (F021) import the attempts tests' fixtures under a file-level `noqa: F401, F811`; moving the shared
  fixtures to `tests/modules/conftest.py` would end the coupling. No test covers a mock longer than 180 minutes (all
  demo papers are 45): add one if a longer paper is imported.
- Courses routes (F018): a DB outage on a read is a 500, not the advertised 503, and `page` has no upper bound (a huge
  page overflows the offset: 500). The attempts routes handle both (F020). `.claude/hooks/protect_files.py` guards
  the mobile copies but not `apps/backend/app/domain/rules.json` (the sync check still catches a drift); the
  `verify.sh` step label "mobile assets == sources" now covers that copy too. Human: decide whether to extend the hook.
- Grading (F019 review): `scripts/check_grading.py`'s reference hard-codes blank = 0 and percent floor = 0 instead of
  reading `blank_mark`/`percent_floor`; correct for today's rules.json, but it would not catch a change to those two
  values. Fix through the grading-rules skill. F021 needs readiness inputs A and C separately (the engine returns the
  final number only).
- Auth (F017 review): a cache hit doesn't check the learner row still exists; P1 `DELETE /api/v1/me` must also drop
  that learner's cache entries. Failed tokens are never cached, so random bearer tokens each cost one Campus365 call:
  a rate-limit item for P1.
- Rule I4 and the `campus365-call` skill (step 5) say "401 → refresh once → retry once" with no app/backend split.
  D-022 keeps that flow in the app only (course-service must not refresh the app's token). Human: please clarify I4
  and the skill (protected files) so a later agent doesn't "fix" the backend.
- MathML (F013 follow-up): DU_A_2024-25 Q534404/534409 use `<math class="wrs_chemistry">` (5 formulas, all fall back to
  `<mathml>` only because `class` is not allowed on `<math>`). Their single-letter symbols already carry
  `mathvariant="normal"` (content review), so allowing and ignoring that class would convert them unchanged: add a
  golden case, re-import, re-review.
- html_clean (F014 review nit): adversarial `<scr<script>ipt>…` is escaped to text with no lossy flag, while a browser
  would show only part of it. Not in any real source; revisit if the importer ever takes untrusted authors.
- html_clean depends on html.parser edge behaviour that has changed across CPython patch releases; the lossy rule and
  the visible-text backstop make a change fail an import, never alter content. `<figure>` may leave an empty `<p></p>`.
- Starlette's TestClient warns that `httpx` is deprecated for it and asks for `httpx2` (not in Technical_Requirements §2;
  needs the human's OK per G6 before switching).
- `verify.sh check` now needs Postgres on 5433 (backend tests use the real DB, Testing_Standards §1), so
  `bash init.sh --no-infra` ends NOT READY unless the DB already runs; the `--no-infra` help doesn't say so. init.sh
  also runs `compose up --wait` without `--build` (stale course-service image after code changes). Seen in F003 review.
- `content/fixtures/publications/dashboard_data.sample.json` says "refresh with scripts/refresh_fixtures.py (F011)",
  but no feature builds that script and recorded fixtures are frozen. Either add it as a feature or drop the line when
  the fixture is next re-recorded.
- Android launcher label is hardcoded `android:label="StudyRoom Course"` (AndroidManifest.xml), English only and not
  `appTitle`; settle with Q-10 (app name), add `values-bn/strings.xml` then.
- Fresh clone: `lib/l10n/generated/` is gitignored, so `flutter analyze` (verify.sh static) fails until
  `flutter pub get` has run; init.sh or verify.sh could run it first.
- `scripts/verify.sh static` runs `dart format` on `lib test` only, not `integration_test/` (clean today, F045).
- CI's release APK is signed with each runner's debug key (D-043), so it can't update a locally built app, and
  maybe not one from another run's runner either. A fixed demo signing key as a repository secret would fix it (human).


## BN to review (Bangla drafted by an agent)
- Subjects (F101): "অর্থনীতি" (Economics).
- Labels (F106): "{count}টি প্রশ্নের নম্বর গণনা হবে না" (papersHeld, was "…পর্যালোচনাধীন, নম্বর গণনা হবে না"), "নম্বর গণনা হয়নি"
  (result tile).
- Not scored (F106): "নম্বর গোনা হয় না", "চিত্র নেই: চিত্রটি শুধু মূল প্রশ্নপত্রে আছে, তাই এই প্রশ্নের নম্বর গোনা হয় না।",
  "এই প্রশ্নটি ঠিকভাবে না-ও দেখাতে পারে, তাই এর নম্বর গোনা হয় না।", "এখানে ঙ (\"Blank\") উত্তরপত্রের ছাপার অংশ, আসল বিকল্প নয়, …",
  "যে প্রশ্নের নম্বর গোনা হয় না, তার ব্যাখ্যা দেখানো হয় না।".
- Older-format bonus reason (F103, content/catalog/old_format.json): "প্রশ্নব্যাংকে এই প্রশ্নের কোনো উত্তর দেওয়া নেই, তাই সবাই নম্বর পায়".
- Profile, Settings, Downloads, About (F099): "প্রোফাইল", "ডেমো চলছে, সাইন ইন করা নেই", "এই সপ্তাহে স্টাডি রুম র‍্যাঙ্ক", "সিঙ্ক ও
  ব্যাকআপ", "সব মক আপনার অ্যাকাউন্টে জমা আছে", "…টি মক পাঠানোর অপেক্ষায়। ইন্টারনেট পেলে চলে যাবে।", "পছন্দ" (Preferences),
  "অফলাইনের জন্য রাখা", "আপনার লক্ষ্য …" / "অন্য কোর্স …", "অফলাইনে চলবে", "এখনো ডাউনলোড হয়নি", "Campus365-এর তৈরি", the
  About tagline, "বাংলাদেশের শিক্ষার্থীদের জন্য তৈরি".
- Universities (F098): "ভর্তির তারিখ" (the tab), "পাতার অংশ", "এক নজরে", "যাতায়াত", "আবাসন", "পরিচিতি", "ধরন",
  "প্রতিষ্ঠাকাল", "ভর্তি পরীক্ষা".
- Progress (F097): "উত্তর দেওয়া প্রশ্ন", "৭ দিন" / "৭ সপ্তাহ", "গত ৭ দিনে" / "গত ৭ সপ্তাহে", "এই সময়ে এখনো কোনো প্রশ্নের উত্তর
  দেওয়া হয়নি।", "৭ দিন মানে আজ ও তার আগের ৬ দিন; প্রতি সপ্তাহ ৭ দিনের, সর্বশেষটি আজ শেষ। প্রতিটি মক বা অনুশীলন জমা দেওয়ার দিনে গোনা হয়। …",
  "{first} থেকে {last}: {count}টি প্রশ্নের উত্তর দেওয়া হয়েছে", "চার্টের সময়কাল", "{answered}টি উত্তরের মধ্যে {right}টি সঠিক".
- Practice hub and flash cards (F096): "আপনার জন্য সুপারিশ", "মক ও অনুশীলনে আপনার উত্তর অনুযায়ী সবচেয়ে দুর্বল বিষয়গুলো",
  "{subject}: {percent}% সঠিক। {count}টি প্রশ্ন অনুশীলন করুন", "দ্রুত কুইজ", "সব বিষয় মিলিয়ে সর্বোচ্চ {count}টি প্রশ্ন", "সামনে প্রশ্ন,
  পেছনে উত্তর", "মক পরীক্ষা", "সময় ধরে পুরো একটি প্রশ্নপত্র", "কার্ডের সংখ্যা", "ফ্ল্যাশ কার্ড শুরু করুন", "প্রশ্ন", "উত্তর".
- Result (F095): "নতুন ব্যক্তিগত সেরা", "সময় লেগেছে" (the time tile), "{right}টি সঠিক, {wrong}টি ভুল, {blank}টির উত্তর দেওয়া হয়নি".
- Exam and answer sheet (F094): "আমার উত্তর মুছুন", "প্রশ্নে ফিরে যান", "এই প্রশ্ন", "{what}: {count}",
  "{count}টি প্রশ্নের উত্তর এখনও দেওয়া হয়নি। উত্তর না দিলে কোনো নম্বর কাটা যায় না।", "পরীক্ষা জমা দিন".
- Past papers and details (F093): "প্রশ্নপত্র খুঁজুন", "খোঁজা মুছুন", "সব", "{decade}-এর দশক", "বুকমার্ক", "নতুন আগে" /
  "পুরোনো আগে", "প্রশ্নপত্র সাজান", "{total}টির মধ্যে {shown}টি দেখানো হচ্ছে", "কোনো প্রশ্নপত্র মেলেনি। অন্যভাবে খুঁজুন বা
  অন্য ফিল্টার বেছে নিন।", "এখনো কোনো বুকমার্ক নেই। …", "সব প্রশ্নপত্র দেখুন", "চলছে", "দেওয়া হয়েছে", "প্রশ্নপত্রের
  বিবরণ", "প্রশ্নপত্রটি বুকমার্ক করুন" / "বুকমার্ক সরান", "বুকমার্ক করা হয়েছে। …", "প্রশ্ন", "মিনিট", "নম্বরে গণ্য",
  "প্রতি ভুলে", "এই প্রশ্নপত্রের বিষয়", "আপনার সেরা", "শেষবার", "{count}টি মক জমা", "ফল দেখুন", "সময় ধরে পরীক্ষা শুরু
  করুন", "সময় ছাড়া অনুশীলন করুন".
- Course home (F092): "শুভ সকাল/শুভ অপরাহ্ন/শুভ সন্ধ্যা, {name}", "কেন, দেখুন", "টানা দিন" (the streak tile; short so it fits whole at text 2.0), "উত্তর দেওয়া",
  "দেওয়া মক", "আজকের মিশন", "{total}টির মধ্যে {done}টি শেষ", "একটি প্রশ্নের উত্তর দিন", "সময় ধরে একটি মক দিন",
  "একটি বিষয়ে ড্রিল করুন", "{item}: শেষ" / "{item}: এখনো বাকি", "আজকের সব শেষ। দারুণ!", "দুর্বল জায়গা ঠিক করুন",
  "ভর্তির তারিখ", "সব বিশ্ববিদ্যালয়ের আবেদন ও পরীক্ষার তারিখ".
- Introduction, sign in, target (F091): "এড়িয়ে যান", "পরবর্তী", "শুরু করুন", the three steps ("আসল বিগত প্রশ্ন, ঠিক
  যেভাবে পরীক্ষায় এসেছিল", "পরীক্ষার হলের মতো সময় ধরে মক টেস্ট", "কোথায় আছেন আর কোন দিকে যাবেন, দেখুন" and their
  sentences), "ধাপ ১ / ৩", "আপনার পাসওয়ার্ড শুধু Campus365-এ যায়। Admission Aid এটি কখনো সংরক্ষণ করে না।",
  "সেটিংস থেকে যেকোনো সময় বদলাতে পারবেন।".
- Release texts (F066): the Bangla halves of `docs/release/privacy_policy.md` and `docs/release/store_listing.md`
  (formal আপনি, like the app).
- Crash reports (F062): "অ্যাপের ক্র্যাশ ঠিক করতে সাহায্য করবেন?", the card's body, "রিপোর্ট পাঠান", "না, ধন্যবাদ",
  "ক্র্যাশ রিপোর্ট", "ক্র্যাশ রিপোর্ট পাঠান" and its help line, "পছন্দটি সংরক্ষণ করা যায়নি। আবার চেষ্টা করুন।".
- Ranked mocks (F050): the `papersRanked*`, `startRanked*`, `resultRanked*` and `reviewRankedWithheld` strings
  ("র‍্যাঙ্কড মক", "আপনি এই র‍্যাঙ্কড মক আগেই দিয়েছেন বা শুরু করেছেন (বাংলা বা ইংরেজিতে)।" …).
- Universities tab (F076): the tab "বিশ্ববিদ্যালয়", "ভর্তির রুটিন", "সব বিশ্ববিদ্যালয়", kinds ("আবেদন শুরু", "আবেদনের শেষ
  দিন", "পরীক্ষা"), "{n} দিন পর", "আগামীকাল", ownership ("সরকারি"/"বেসরকারি"), types ("বিজ্ঞান ও প্রযুক্তি",
  "বিশেষায়িত" …), admission tests ("জিএসটি গুচ্ছ পরীক্ষা", "কৃষি গুচ্ছ পরীক্ষা" …), sections ("কীভাবে যাবেন", "হল ও
  থাকা-খাওয়া", "লিংক ও হেল্পলাইন"), travel modes ("লঞ্চ", "মেট্রোরেল", "স্থানীয় যানবাহন"), "সূত্র: … · যাচাই …",
  "এখনো সংগ্রহ করা হয়নি।", the offline and failure lines, "ম্যাপে খুলুন", "{n}টি সূত্র: সব দেখুন", "এই ফোনে ম্যাপ অ্যাপ খোলা গেল না। ঠিকানাটি কপি করা
  হয়েছে।".
- Question reports (F061): "প্রশ্নটি রিপোর্ট করুন", "{num} নম্বর প্রশ্নে কী সমস্যা?", the reasons ("উত্তর ভুল দেওয়া আছে",
  "প্রশ্নটিই ভুল", "টাইপ বা বানান ভুল", "ছবি বা সূত্র ঠিকমতো দেখা যাচ্ছে না", "অন্য কিছু"), "আরও জানান (ঐচ্ছিক)", the hint, the thanks and
  the failure lines.
- F073: `brandEyebrow` "Campus365 · বিশ্ববিদ্যালয় ভর্তি প্রস্তুতি"; `settingsDisclaimer` now starts "Admission Aid তৈরি করেছে Campus365।".
- University guide (F075): exam times ("সকাল ১১টা থেকে দুপুর ১২টা ৩০ মিনিট" …), helpline labels ("ভর্তি হেল্পলাইন",
  "ভর্তি ই-মেইল"), DU and MBSTU halls notes, RU/JnU eligibility and unit names ("ইউনিট A"), RUET group names and exam
  notes, BUP faculty names (my translations) and exam notes, address qualifiers ("(অস্থায়ী ক্যাম্পাস)"). DU unit names
  are the portal's own. 109 universities (all private, and RMU) show the English name in Bangla, 50 short names are
  English in Bangla, 41 Bangla addresses give only the district: `check_universities.py` counts them.
- `apps/mobile/lib/l10n/app_bn.arb` (F059): `settingsReminder` "রিমাইন্ডার", `reminderDaily`, `reminderOff` "বন্ধ",
  `reminderEvery`, `reminderTime` "সময়", `reminderSet`, `reminderDenied`, `reminderFailed`, `reminderTitle`
  "পড়ার সময় হয়েছে", `reminderBody`, `reminderChannel`, `reminderChannelDescription`, `streakDays`
  "{count} দিনের ধারাবাহিকতা" (is "ধারাবাহিকতা" right for "streak"?), `streakDone`, `streakKeep`, `streakStart`,
  `streakNone`, `reminderBlocked`.
- `apps/mobile/lib/l10n/app_bn.arb` (F063): `settingsStorage` "স্টোরেজ", `settingsDownloads` "ডাউনলোড করা প্রশ্নপত্র",
  `downloadsTitle` "ডাউনলোড", `downloadsSummary`, `downloadsNote`, `downloadsSizeKb` "কেবি", `downloadsSizeMb` "এমবি",
  `downloadsEmpty`, `downloadsLoading`, `downloadsError`, `downloadsDelete`, `downloadsDeleteTitle`,
  `downloadsDeleteBody`, `downloadsDeleteConfirm`, `downloadsDeleted`, `downloadsDeleteFailed`, `downloadsUnknownPaper`.
- `apps/mobile/lib/l10n/app_bn.arb` (F060): `settingsDeleteData` "আমার কোর্সের তথ্য মুছুন", `deleteDataTitle`,
  `deleteDataBody`, `deleteDataConfirm` "মুছুন", `deleteDataWorking`, `deleteDataDone`, `deleteDataOffline`,
  `deleteDataSignedOut`, `deleteDataPhoneFailed`, `deleteDataRefused`, `deleteDataNoCampus365`.
- `apps/mobile/lib/l10n/app_bn.arb` (F054): `flashStart` "ফ্ল্যাশ কার্ড", `flashKnown` "{total}টির মধ্যে {known}টি জানা",
  `flashShowAnswer` "উত্তর দেখুন", `flashKnowIt` "জানি", `flashAgain` "আবার", `flashSwipeHint`,
  `flashDoneTitle` "কার্ড শেষ", `flashFirstTime`, `flashSeenAgain`, `flashNotSaved`,
  `flashEndTitle`, `flashEndBody`, `flashKeepGoing` "চালিয়ে যান", `flashEnd`, `flashGone`.
- `apps/mobile/lib/l10n/app_bn.arb` (F053): `mistakesTitle` "ভুলগুলো ঠিক করুন", `mistakesIntro`, `mistakesCount`
  "{count}টি প্রশ্ন ঠিক করার বাকি", `mistakesNone`, `mistakesAtATime` "একবারে সর্বোচ্চ {count}টি, পুরোনোগুলো আগে।",
  `mistakesStart` "ভুল প্রশ্নগুলো অনুশীলন করুন" (wording from the content reviewer).
- `apps/mobile/lib/l10n/app_bn.arb` (F052): `homeCorrectionNotice` "{paper}: উত্তরমালা সংশোধন করা হয়েছে। আপনার নম্বর
  {oldMark} থেকে {newMark} হয়েছে।", `homeCorrectionNoticeUnnamed` "আপনার দেওয়া একটি মক টেস্টের উত্তরমালা সংশোধন করা
  হয়েছে। …", `homeCorrectionDismiss` "বন্ধ করুন".
- `content/catalog/course_titles.json` (F051, Q-24): titles of courses for new targets, bn
  `"{university_bn}, {unit} ইউনিট ({language} ভার্সন)"` with `বাংলা` / `ইংরেজি` (EN `"JU Unit-A, Bangla version"`).
- `apps/mobile/lib/l10n/app_bn.arb` (F071): `settingsLicences` "ওপেন-সোর্স লাইসেন্স" (EN "Open-source licences").
- `apps/mobile/lib/l10n/app_bn.arb` (F049): Course home greetings `homeGreetingMorning` "শুভ সকাল",
  `homeGreetingAfternoon` "শুভ অপরাহ্ন" (or "শুভ বিকেল"?), `homeGreetingEvening` "শুভ সন্ধ্যা", and `homeYourTarget`
  "আপনার লক্ষ্য" (EN "YOUR TARGET").
- `apps/mobile/lib/l10n/app_bn.arb` (F048): the brand header, `brandEyebrow` "Campus365 · স্টাডি রুম" and
  `signInTagline` "আসল বিগত প্রশ্ন, পরীক্ষার মতোই সময় ধরে।" (EN "Real past papers, timed like the exam.").
  Spelling: the eyebrow says "Study Room" (as the Campus365 web does) but the app title says "StudyRoom". Which one?
- `apps/mobile/lib/l10n/app_bn.arb` (F044): Settings (19 strings, keys `settingsTitle` … `settingsSaveFailed`),
  especially the disclaimer and sources (`settingsDisclaimer`, `settingsSources`) and "অ্যাপ সম্পর্কে" (About).
- `apps/mobile/lib/l10n/app_bn.arb` (F043): leaderboard (20 strings, keys `leaderboardTitle` … `leaderboardOpenBody`).
  Check especially "সর্বকালের" (All time), "আপনার অবস্থান" and "{rank} নম্বর" in the screen-reader label.
- `apps/mobile/lib/l10n/app_bn.arb` (F042): Progress screen (20 strings, keys `progressLoading` … `progressEmptyBody`).
  Check especially "বিষয়ভিত্তিক সঠিকতা", "এরপর অনুশীলন করুন", "সবচেয়ে দুর্বল বিষয়" and the estimate note.
- `apps/mobile/lib/l10n/app_bn.arb` (F041): practice setup and drill (31 strings, keys `practiceLoading` …
  `drillGone`). Check especially "বিষয়ভিত্তিক অনুশীলন", "বাদ দিন" (Skip) and the intro sentence. Also
  `practiceOnlyAvailable` (awkward as one plural, reword freely) and `signOutUnsentPractice`; `practiceDrillIntro` now
  ends "টাইমার নেই, মক পরীক্ষাও নয়।".
- `apps/mobile/lib/l10n/app_bn.arb` (F040): review screen (27 strings, keys `reviewTitle` … `reviewOptionLabel`,
  `reviewHeldExplanation`, `reviewExplanationUnreadable`).
  Check especially "উত্তর পর্যালোচনা", the filter names and "এই প্রশ্নের কোনো ব্যাখ্যা নেই".
- `apps/mobile/lib/l10n/app_bn.arb` (F039): result screen, hand-in notice, sign-out warning (28 strings, keys
  `resultTitle` … `resultNotMarkedDemo`, `homeSeeResult`, `signOutUnsent`, `resultWaitingSignIn`, `resultRefused`,
  `homeHandedInUnreadable`). Check especially "পর্যালোচনাধীন, নম্বর
  গণনা হয়নি", "সার্ভারে যাচাই করা হয়েছে", "হালনাগাদ প্রশ্নপত্র" and the unsent warning.
- `apps/mobile/lib/l10n/app_bn.arb` (F005): app title, tab labels, screen titles, placeholder line.
- `content/catalog/subjects.json` labels and `content/catalog/demo_sets.json` course titles (drafted 2026-12-23).
- `apps/mobile/lib/l10n/app_bn.arb` (F030): sign-in screen, validation and error messages, Try the demo, Demo badge,
  sign out confirmation (27 strings, keys `launchChecking` … `cancel`, `signInServerBusy`, `signOutIncomplete`).
- `apps/mobile/lib/l10n/app_bn.arb` (F033): `mathFallbackNote` "সূত্রটি সরল আকারে দেখানো হয়েছে", `diagramZoom`
  "চিত্র। বড় করে দেখতে ট্যাপ করুন।", `close` "বন্ধ করুন", `diagramIncomplete` "এই চিত্রের কিছু অংশ হয়তো দেখানো যাচ্ছে না।", `figureNotShown` "এই প্রশ্নের একটি চিত্র দেখানো যাচ্ছে না।".
- `apps/mobile/lib/l10n/app_bn.arb` (F036): Past papers (19 strings, keys `papersHeld` … `papersNone`). Check especially
  "পর্যালোচনাধীন, নম্বর গণনা হবে না", "নেগেটিভ মার্কিং" and "হালনাগাদ".
- `apps/mobile/lib/l10n/app_bn.arb` (F035): Course home (24 strings, keys `homeReadinessLabel` … `homeChooseTarget`,
  `homePaperName` "{year} ভর্তি পরীক্ষা", `homePaperWithSet`). Check especially "মক টেস্ট", "প্রস্তুতি (আনুমানিক)" and
  "যেখানে যাবেন" (the shortcuts heading).
- `apps/mobile/lib/l10n/app_bn.arb` (F031): target picker (18 strings, keys `targetTitle` … `targetSaveFailed`,
  `tryAgain`, `targetChoiceSubtitle`). Check especially "{code} ইউনিট" with a Latin letter (A ইউনিট) vs ক/খ ইউনিট, and "ভার্সন".

- `apps/mobile/lib/l10n/app_bn.arb` (F038): start sheet, exam screen, answer sheet, dialogs (51 strings, keys
  `startTitle` … `omrStateBlank`, `homeStartPaper`, `examSubmitFailed`, `examOpenFailed`, `examOptionChosen`,
  `examTitle` "মক পরীক্ষা"). Check especially
  "মক পরীক্ষা শুরু", "পরে দেখার জন্য চিহ্নিত করুন", "উত্তরপত্র" and "প্রশ্ন {number}/{total}".

## Known issues
- Dev machine (2026-12-25): Node is in `~/development/node/bin`, not on the default PATH. Without it
  `verify.sh check` skips the admin console steps and can still say OK. Run it with
  `PATH=$HOME/development/node/bin:$PATH` (CI installs Node and never skips them).
- Physical phone (2026-12-23): TMRV07P5G, Android 16 (API 36), arm64, id `BS88823AA14C0601334`. It is plugged into the
  human's computer and reached through an SSH tunnel to its adb server: `export ANDROID_ADB_SERVER_PORT=5038`
  before `adb`/`flutter`. Tunnel closed → port 5038 doesn't answer → ask the human to reopen it.
  `flutter test integration_test` on the phone can't run through this tunnel either: its VM-service `adb forward`
  opens on the human's computer (2026-12-24). The local emulator (pixel_api36) crashed twice mid-run the same day,
  and twice more later (exit 132, also with `-gpu guest -memory 4096`). It boots, survives `adb uninstall` and runs
  the normal debug app, but dies within seconds of any `flutter test integration_test` file starting (even one with
  no stack). Same emulator 37.3.10 and boot as the 04:08 pass (F045); cause unknown, logs and crash store empty.
  2026-12-25 (F080): the emulator died twice more right after launching the app (normal debug build), and the APK
  it had installed was left damaged ("Invalid kernel binary") until reinstalled.
  Port 8100 (course-service) is not carried (2026-12-24: `adb reverse` + phone `curl` → empty reply, nothing reaches
  the build machine), so a signed-in student stops at "Choose your target" on the phone. Needs `-L 8100:localhost:8100`
  in the human's tunnel (and nothing else on 8100 on their computer).
- Dev machine (2026-12-23): `python`, `uv`, `docker` installed mid-session. Until the next login, `uv` is only in
  `~/.local/bin` (not on PATH) and the docker group is not active (`permission denied` on the socket).

## Log
- 2026-12-25 (outside the feature list, at the human's request): course-service deployed with Dokploy on the human's
  VPS, https://api-studyroom.salmandev.io (D-066, infra/README.md). Dokploy project `admission-aid`, compose service
  `course-service-api` (repo `main`, `infra/deploy/docker-compose.yml`, auto-deploy on pushes touching
  `apps/backend/`, `content/`, `infra/deploy/`). The database password is only in Dokploy's environment. The release
  APK workflow now defaults `COURSE_API_BASE` to that URL. Checked locally first: migrations, readiness, guide (170
  universities) and `import --all` (56 of 126 sets; the other 70 fail the importer's own checks, unchanged).
  Phone: a release build with that `COURSE_API_BASE` installed over the app; the phone reaches the server directly
  (no tunnel needed for course-service any more), and the signed-in student's "Choose your target" lists DU/JU and
  DU's units with their paper counts from the server. Target left unchosen; nothing on the phone changed.
### 2026-12-25 — F065 (load test) passing, approved by the human
- Approved by salman (manual verification). `apps/backend/tools/load_test.py` (D-065): 50
  concurrent learners, no think time, 20 mocks each over the 11 papers of DU-B-bn, 30 s reads + 30 s uploads, log
  level INFO, local Postgres, synthetic Campus365 (instant, so its latency is not included). Each endpoint's p95 in ms
  (target: reads < 300, upload < 800; 0 failed requests in both runs):

  | endpoint | 4 workers (image now) | 1 worker (image before) |
  |---|---|---|
  | GET /courses | 190 | 461 |
  | GET /courses/{id} | 194 | 452 |
  | GET /me/progress | 257 | 480 |
  | GET /attempts | 206 | 477 |
  | GET /attempts/{id} | 221 | 474 |
  | GET /me/corrections | 182 | 479 |
  | GET /sets/{code}/bundle | 182 | 449 |
  | GET /universities | 167 | 446 |
  | GET /universities/{id} | 159 | 465 |
  | GET /guide | 182 | 444 |
  | POST /attempts | 429 | 1,571 |

  One worker is CPU-bound, so the Dockerfile sets `WEB_CONCURRENCY=4`; the admin panel now checks tokens with
  Campus365 on every request (the identity cache is per worker). Not measured: ranked submit (no ranked-only paper
  yet). Reviewer round 1 FAIL (F065 was never started with feature.py; the read mix lacked attempts, corrections and
  the guide), fixed, with its should-fixes; round 2 PASS (worst read p95 246 ms in its own run). Awaits the
  human's approval (manual verification: the FIX line of feature.py's verify output names the command).
### 2026-12-25 — F080 (application id) passing
- Built (D-064, Q-10): `app.campus365.admissionaid` for the Android applicationId and namespace, the Kotlin package
  (MainActivity moved), the iOS bundle ids, and the channels `admissionaid/boot_clock` / `admissionaid/links` in
  Kotlin, Swift and Dart; the release APK is `admission-aid-<sha>.apk`. Brand tests check all sides agree.
- Reviewer round 1 FAIL (iOS still registered `studyroom/links`; the test skipped Swift), fixed; round 2 PASS.
- Phone: the release build installs as `app.campus365.admissionaid` ("Admission Aid"); a demo mock's timer runs on the
  renamed boot-clock channel; no errors; phone restored. The old `app.campus365.studyroom.course` is still installed
  (its data is separate); uninstalled with adb at the human's request on 2026-12-25. The links channel is checked by tests only (the guide needs port
  8100 in the tunnel; the emulator crashed on app launch twice).
### 2026-12-25 — F079 (withdrawn sets hidden) passing
- Built (D-063, Q-25): `import --all` and so the daily sync end by giving each stored PUBLISHED set that the catalogue
  no longer publishes its catalogue status, or `WITHDRAWN` when gone (`app/importer/withdraw.py`). Reads already
  show only PUBLISHED sets, so it leaves lists, details, the current bundle and practice; nothing is deleted, and a
  republished set is visible again. The bundle route still serves `?release=` of it to a learner with an attempt on
  it (ranked answers still withheld until the hand-in).
- Guards: invalid entries (and any unkeyed one) and failed pages withdraw nothing; more than half and more than 5 in
  one run is refused, exit 1, unless `--allow-mass-withdrawal` (never from the sync); a DB error is reported, the run
  completes. Reviewer round 1 PASS; its should-fixes done, each guard now has a test that fails without it.
- Checks: importer + courses tests, `verify.sh check` OK. Backend only (the phone reviews from its stored copy).
### 2026-12-25 — F078 (bonus-only questions) passing
- Built (D-062, Q-14): rules `bonus_without_key: bonus_only`; Python, Dart and the reference give a bonus question with
  no key the outcome `bonus` (+1 for everyone, never right/wrong/blank); golden G13-G15. Coverage, practice and drill
  leave them out (server query; phone via the new listing field `bonus_only_count`); review filters exclude them.
  A correction re-grade now rewrites every outcome row that changed.
- Tests changed because the rule changed: review filter counts (Wrong 2 → 1), the phone coverage fixture (3 scorable
  per set, not 4). Exam-content review round 1 FAIL (the phone still counted a question the current release made
  bonus only), fixed with a test that fails without it; round 2 PASS.
- Checks: `verify.sh check` OK, check_grading 15 cases, mobile 1172+ tests. Phone (release build): a demo mock graded on
  the new engine (1 wrong + 85 blank + 4 held = 90, −0.25), review filters agree, no errors; phone restored. No demo
  paper has a bonus question, so the Bonus label is checked by tests only. Stored attempts are not re-graded.
### 2026-12-25 — F062 (crash reports) passing
- Built (D-061): `sentry_flutter` 10.10.0, crash reports only, no analytics. A consent card on Course home from the
  first launch until answered; Settings → Crash reports. Every report rebuilt by `core/analytics/crash_scrub.dart`
  (no user, breadcrumbs, tags, device, request; emails, tokens, passwords, cookies, URL queries, long ids and phone
  numbers scrubbed from messages). The native Android SDK forwards only; its own collectors are off in options and
  AndroidManifest.xml. DSN = build define `SENTRY_DSN`; the release workflow reads the repository secret `SENTRY_DSN`.
- Reviewer round 1 FAIL: with the native SDK off, a phone delivered nothing. Fixed, together with a start/stop race and
  scrub gaps. Round 2 PASS; its small leftovers (quoted values, `sid`, the shake-feedback key, a D-061 note) done.
- Delivery check on the local emulator (the phone's tunnel can't reach this machine): `tool/crash_probe.dart` sending
  to `scripts/crash_probe_listener.py`. PASS: 3 scrubbed `event` envelopes after a yes, none before it or after a no,
  none of the planted email, name, uid, tag, token, phone or breadcrumb.
- Phone (release arm64, never-resolving placeholder DSN, command line only): card, yes, Settings switch both ways,
  Bangla at text size 2.0 (first build). Reinstalled after the fix: on → native SDK started, relaunch with consent on,
  off. No Flutter errors, crash buffer empty. The reinstalled build lacked only the shake-feedback manifest key, which
  states the SDK default (off). Phone restored.
- Tests: 42 in `test/core/analytics`, 1163+ mobile in all; `verify.sh check` OK.
- For the human: a Sentry project with "Prevent storing of IP addresses" on, and its DSN as the secret `SENTRY_DSN`;
  Q-42 (card rather than pop-up; Android-code crashes not reported).

### 2026-12-25 — F050 (ranked mocks) passing
- Built (D-060): ranked-only list `content/ranked/ranked_sets.json` (empty by the human's choice; a paper and its
  language twin are one ranked mock; list a paper before its first import), `/api/v1/ranked/{nc}/start` and `/submit`,
  migration 0008 (`ranked_attempt`, attempt mode `ranked`), answers withheld from bundles until hand-in, server-only
  grading, on time = handed in by the end (+1 min) and uploaded within 24 h. App: ranked chip, start sheet, timer on
  the server's clock, hand-in queued to the ranked route, result and review once marked, drift schema 7.
- Reviewer round 1 FAIL (twins leaked answers; a result graded on a corrected release stuck on the phone), fixed;
  round 2 PASS. Backend 1122 passed (40 ranked); flutter test all passed; `verify.sh check` OK; contract OK.
- Phone: installed over the old app with the release arm64 APK (27 MB; the debug APK times out in the tunnel), data
  kept: the drift upgrade 6 → 7 kept the earlier demo mock (shown as "Last time"); a demo mock started and submitted
  to its result, no Flutter errors. The ranked flow itself can't run on the phone (list empty; port 8100 not tunnelled).
  Phone restored.
- New ASSUMED questions: Q-40 (deleting your data allows a retake), Q-41 (on time trusts the phone's hand-in time).

### 2026-12-25 — F075 (guide data) passing: merged into main after the human's answer to Q-37
- Q-37 answered (D-058): ship what is sourced. Branch `f075-guide-data` merged: 170 university files, the schema with
  `short_name` and `profile.admission_test` optional, `scripts/check_universities.py` (in `verify.sh check`), the
  review_diff guide-email rule. Conflicts in DECISIONS, PROGRESS, Content_Pipeline and Open_Questions only (both
  sides kept; the answered questions kept as answered).
- Admin panel (F077) follows the schema: short name and admission test are optional in the form; the form test now
  round-trips all 170 real documents and the two fixtures: none changed. 85 guide tests pass; `verify.sh check` OK.
- The tests whose official sites couldn't be read show "not yet collected" until an admin fills them in the panel.
- Reviewer PASS (merge clean; schema agrees across API, app, form; DU, RU, JnU, RUET, BUP, HSTU facts match their
  official pages; 159 Wikipedia articles exist). Should-fix done: DU's sports unit (খেলোয়াড় ইউনিট, applications
  15-30 Dec 2026, for national-level athletes) added from the DU portal; RMU's short name from the cited list; the
  form test checks the admission test can be set back to "(not known)" (mutation caught) and a new university sends
  no short name; review_diff's institution email rule no longer allows a name after the role. BUP's one-fee note
  and SSTU are under "Noticed".
### 2026-12-25 — F077 (the guide's admin panel) passing
- `/admin/guide` (D-057): sign in with a Campus365 account on the `GUIDE_ADMIN_UIDS` list, the universities with
  search and "last change", "Add university", an editor for every section (EN and BN side by side, units with dates,
  fees, seats, circular; links, helplines, halls, departments, rankings, routes, living costs, sources; optional
  sections ticked in or out), the problems listed when a save is refused, a conflict message with the edits as JSON,
  each university's changes and the recent changes (who and when). Routes under `/api/v1/admin/guide`.
- Migration `0006`: `guide_change` and `guide_university.edited_by`/`edited_at`. The file importer keeps panel edits
  unless `--replace-panel-edits`. `GUIDE_ADMIN_UIDS` in `.env.example` and Technical_Requirements §4.
- Tests: 41 in tests/modules/universities/test_admin.py (the page and its headers, sign-in for admins, others, wrong
  passwords and Campus365 down, who may call each route, list and read, add, edit, stale version, add over an
  existing one, unchanged saves, 7 kinds of invalid documents, history, the importer keeping and replacing edits, no
  email, password, token or uid in the logs). All 1036 backend tests pass (after review round 1); contract regenerated (only additions).
- Checked in headless Chrome against a local course-service and a stand-in Campus365 (test values only): the sign-in
  form, the list, the editor, a save (the public page showed the new seats), a refused save (window reversed: the
  problem listed), the history. Two layout fixes from it (a stray "null", the section checkboxes). The sign-in itself
  wasn't driven there: the repo's hook blocks any sign-in from the shell, so the page was opened with a test token in
  its session storage; the sign-in route is covered by the API tests. The local check's database
  `course_admin_check` was left on the compose Postgres (the hook blocks dropping it); it holds only test fixtures.
- Reviewer FAIL: the service ran its own queries (Rule D1). Fixed: they are in `repo.py` (`get_for_update`,
  `insert_university`, `update_university`, `add_change`, `list_changes`), the admin check in `deps.py`. Should-fix
  done: required choices start empty; unreadable numbers and dates refuse the save; logout when `me` fails after
  login; sign-out evicts the cached identity; 500s are no-store; `[hidden]` hides the signed-in bar; Q-38 (no
  throttle, ASSUMED); the admin uid kept after `DELETE /me` recorded (D-057, Data_Model). Tests: 51 (the create race,
  the row lock, the database down on save, an integrity error, no-store on 401/403/404/409/422/503/500, replace with
  the files' own document, the exact CSP, the page's form run in node over the fixtures: no document changed, unknown
  keys kept, nothing chosen for a new university); the reviewer's 7 surviving mutations now caught (2 re-checked).
- Re-review PASS (29 of 30 mutations caught). Should-fix done: the unreadable-field check is its own function,
  skips fields in an unticked section, and is tested in node (2 mutations caught). When F075 merges, add its
  documents to the form round-trip test.
### 2026-12-25 — F076 (Universities section in the app) passing
- A fifth tab "Universities" (Q-33): the admission routine (application openings, last days and exam dates from today
  on, by date, grouped by month, with days to go) and every university with search (EN/BN name, short name, code) and
  filters (public/private, type, division). A university's page: overview, units (session, seats, fee, window with
  "open now"/"closed", exam date and note, eligibility, circular), location with "Open in Maps" (geo:, Q-35), how to get
  there with approximate costs, halls and living, departments (8, then all), rankings, links and helplines; every
  section with its sources and checked dates (more than two collapse), "Not yet collected" where nothing is sourced.
- `GET /api/v1/guide` without the token (public), stored in `catalog_cache` (`guide`, `guide:etag`), revalidated with
  If-None-Match; offline or a portal's page → the stored copy with its download date (D-056). Defensive parsing:
  unknown fields ignored, a broken section left out, `short_name`/`admission_test` optional (F075's schema).
- Links through an own `studyroom/links` channel (MainActivity.kt, AppDelegate.swift), no package (Rule G6);
  nothing can open it → a message and the link copied.
- Tests: 52 in test/features/universities (parsing, filters, routine, repository with a fake HTTP adapter, the
  channel, both screens in EN and BN, offline/empty/error, text scale 2.0 on 360x690); smoke tests now expect five
  tabs; 17 mutations caught. `verify.sh check` OK. Screens rendered with the bundled fonts and the 170 documents from
  branch `f075-guide-data` and looked at (routine, list, DU page in EN and BN).
- Not yet on a device: the emulator crashed on launching the debug app (exit 132, then 139 with software graphics),
  and the phone tunnel is down. The phone also needs course-service's port carried (`-L 8100`) to download the guide.
- Reviewer FAIL: the tests didn't pin each section's own source, living, eligibility, the exam note, the circular and
  Wikipedia links (all sections cited one source); no phone check. Fixed: each section has its own source in the
  fixture and its line is checked once; living, eligibility, exam note, circular and Wikipedia tested; the guards
  (empty halls, reversed ranges, 0 seats, years out of range, blank text, unsafe ETags, the 304's date) tested.
  Should-fix: the channel catches any exception (false, never a crash); TalkBack hears the helpline's number and
  address; "Open in Maps" with no maps app copies the address and pin; a non-network failure isn't blamed on the
  internet; the date badge grows for a long Bangla month; the large-text test scrolls in small steps; Bangla shows the
  division without the English district. 58 tests; 21 more mutations caught.
- Not built: the iOS side of the link channel (AppDelegate.swift; no Xcode here). The guide reloads on pull to
  refresh or the next launch, not by itself, so an offline note stays until then.
- Reviewer second round: PASS (code and tests). Should-fix done: "Open in Maps" with no maps app now says the address
  was copied (`uniAddressCopied`), not the link.
- Phone check (TMRV07P5G, debug build, demo mode): the fifth tab "Universities, Tab 5 of 5" for TalkBack; without
  course-service on the phone (port 8100 not carried) the tab shows "can't load the guide without internet" and Try
  again, as designed. Bangla at text size 2.0: the five-tab bar fits ("বিশ্ববিদ্যালয়" scaled down, readable), the
  message wraps, no overflow. The channel's intents resolve on the phone: https → Chrome, geo: → Google Maps,
  tel: → the dialer (dial only), mailto: → Gmail compose. Not seen on the phone: the routine, list and university
  page with real data (needs `-L 8100:localhost:8100` in the tunnel); they were checked in rendered images and tests.
  Phone restored (font 1.0, app language = phone, stay-awake off, captures deleted).
### 2026-12-25 — F073 (Admission Aid name and Campus365 logo) passing
- Name "Admission Aid" in both languages (Q-34, D-055): Android label, iOS display name, title, sign in, launch, About;
  the line with it: "Campus365 · University admission prep" / "Campus365 · বিশ্ববিদ্যালয় ভর্তি প্রস্তুতি".
- Logo from the official kit: adaptive launcher icon (vector foreground inside the safe zone, Cosmic tile background,
  monochrome layer), PNG fallback in 5 densities from the kit's app tile, the badge on launch and sign in (kit SVG).
- Tests: 12 in test/features/brand (manifest, adaptive layers, brand paths and colours, safe zone, PNG sizes, iOS name,
  asset, sign in and launch in EN and BN, badge semantics); older auth and settings tests updated; mutations caught.
  `verify.sh check` OK.
- Phone (debug build): label "Admission Aid" in the APK (aapt2), adaptive icon with three layers; sign in shows the logo,
  the name and the line; Bangla at text scale 2.0 wraps without overflow. Phone restored (font 1.0, app language =
  phone). The launcher icon seen on the emulator's app drawer (not the human's home screen).
- Reviewer FAIL: the launcher logo was too large for the kit's clearspace (scale 0.345, 73% of the visible circle),
  and the PNG test only checked sizes (Flutter's default icons passed). Fixed: scale 0.27; the PNGs are now the kit's
  rounded app tile rendered from its SVG; the tests read the safe zone and clearspace from each drawable and check
  pixels in every PNG (transparent corner, Cosmic ground, the arc's blue). Should-fix: background colours and all ten
  logo colours asserted, iOS bundle name, the badge's invisible border removed, launch at text scale 2.0 in EN and
  BN, the window title. 16 tests; 8 mutations caught (old scale, shifted monochrome, moved node, red background, a
  wrong colour, old bundle name, Flutter's default PNG, the full-bleed store icon). (Earlier "mutations caught" above
  meant 2: the badge swapped for an icon and the launch line removed.)
- Re-review FAIL: the reminder's small icon was the launcher mipmap (a blob with the new icon; F059's Noticed had
  predicted it), and the launcher icon was never looked at on the phone (the human reported the old icon: the phone
  had an earlier build, and the GitHub release APK is built only from pushed commits). Fixed: `ic_stat_reminder`
  (one colour, 24dp, kept in release by `raw/keep.xml`); the tests now compare every shape, gradient line and stop
  with the kit SVG, the background's line, and the small icon. 19 tests; 8 more mutations caught. Release APK
  rebuilt: label Admission Aid, adaptive icon, `drawable/ic_stat_reminder` kept (aapt2).
- Third review PASS on code and tests (one more test: the small icon is centred). The new launcher icon has been seen
  only in the APKs (aapt2) and on the local emulator's app drawer, **not yet on the human's phone**: the tunnel dropped
  during the install. F073 blocked on the phone check; the work is on branch `f073-brand` until then.
- Phone check done (2026-12-25, TMRV07P5G): the f073 build installed, the phone's app drawer showed "Admission Aid" with
  the new adaptive icon (Cosmic tile, the C arc, orbs and spark). Branch merged into main after F076 (DECISIONS and
  PROGRESS conflicts only, both sides kept); all 1074 mobile tests pass; the merged build installed on the phone:
  sign in shows the logo, "Admission Aid" and the line, no Flutter errors. Phone returned to its home screen.
### 2026-12-25 — F061 question reports: passing
- course-service: `question_report` (migration 0007), POST /api/v1/reports (one open report per learner and question;
  201 new, 200 replaced), staff list and "Mark done" under /api/v1/admin/reports for the guide admins (Q-39), on the
  admin page as "Question reports" (heading now "Admission Aid admin"). App: "Report this question" under each
  reviewed question, a sheet with five reasons and an optional note (≤ 500 code points), signed in only. D-059.
- Reviewer round 1 FAIL (the note limit counted differently by Flutter and the server: Bangla notes refused), fixed
  with the should-fixes (retry on a lost learner row, composite FK to the set's release, `updated_at`, "Reported"
  reset per session, the staff view driven in a node test); round 2 PASS, one more fix (retry only on the learner FK).
  Backend 43 report tests; mobile 15 report tests + 2 client tests. Local headless-Chrome check of the staff view
  (a note with HTML shown as text, Mark done, Done tab), throwaway service stopped.
- Phone check (TMRV07P5G, debug demo build, sha256 matched): review shows "Report this question" under the question;
  in the demo it says "Sign in with your Campus365 account to report a question."; Bangla at text size 2.0 fits
  ("প্রশ্নটি রিপোর্ট করুন"); no Flutter errors. The sheet itself needs a signed-in student and course-service, which the
  phone can't reach (port 8100): covered by widget tests at text size 2.0 in EN and BN. Phone restored (font 1.0,
  app language = phone, stay-awake off, screenshots deleted).
- The human asked why the icon hadn't changed: the phone's "Admission Aid" has the new icon (installed APK = local
  build); the two "campus365" icons with the Flutter logo are another app (`com.example.campus365`, installed
  2026-12-21), not this project's.
### 2026-12-25 — F075 (guide data) built, reviewer FAIL, blocked on Q-37 (work on branch `f075-guide-data`)
- Reviewer FAIL: 3 private Bangla names matched no source (now every private university shows its English name until
  a Bangla one is sourced); most of the main tests had no admission facts. Added from official pages and circulars:
  RU, JnU, RUET (window, fees, exam), BUP (window, fees, exam per faculty, helplines), HSTU helplines; DU units renamed
  as on the portal, exam times for every unit. Should-fix done: untranslated short names and less-detailed Bangla
  addresses counted, ঢাবি dropped (no source), the schema check runs by default, review_diff accepts only role
  addresses on an "email" line, a test for an unreadable file, D-054 wording (GST list unconfirmed, CKRUET).
  The remaining tests' sites can't be read automatically: **Q-37** (OPEN) asks the human; F075 blocked.
- content/universities/: 62 public universities (every one on the UGC list except Shariatpur Agricultural University,
  which no source describes) and 108 private ones, 170 files, all valid. Sources (D-054): each university's Wikipedia
  article, the Wikipedia list of universities, the Bangla Wikipedia GST (23 members, 2026-27) and agricultural cluster
  (9 members) pages, the list of admission tests (14 with their own test), the DU admission portal (2026-27 units,
  window, exam dates, helplines). Coordinates for 51 public universities; hall counts only where the article states them
  without contradiction; DU, BUET rankings.
- `short_name` and `admission_test` are now optional (absent when unsourced); contract regenerated.
- `scripts/check_universities.py` (coverage, admission tests, no portal sources, stale and untranslated warnings) +
  10 tests, every rule mutation-caught; a `verify.sh check` step. review_diff allows institutional helpline emails in
  content/universities/ only (3 tests).
### 2026-12-25 — F074 passing (guide backend): reviewer FAIL fixed, re-review PASS
- University admission guide in course-service (FR-21, D-053): `guide_university` (migration 0005), one validated
  document per university (`app/modules/universities/document.py`: profile, location, units, halls, departments, rankings,
  transport, living, sources; every section cites sources with the date checked), loaded all or nothing from
  `content/universities/` by `python -m app.importer guide [--check]` (also a `verify.sh check` step). Public routes:
  `GET /guide` (ETag/304), `GET /universities` (filters, pages), `GET /universities/{id}`.
- Reviewer FAIL: the verification path (`tests/modules/universities`) didn't match where the tests were; module and
  tests renamed to `universities`. Should-fix done: a citation check per section kind, `checked` required and not in
  the future, `_` escaping, code and Bangla short-name search, lat/lng bounds, a commit test, an empty load refused
  unless `--allow-empty`, CLI errors as ERROR/WHY/FIX, one read policy (validated on write, served as stored),
  explicit nulls refused, blank text, helplines without contact, halls without facts, exam before the window closes,
  `university_not_found` in the error table, the ETag helper moved to `app/core/http_cache.py`.
- Tests: 32 in tests/modules/universities with fictional fixtures (TU, QZ); every mutation caught (the reviewer's
  nine survivors and the new rules included).
  Contract regenerated. content/universities/ is still empty: F075 fills it.
### 2026-12-25 — F059 passing
- Daily study reminder (FR-9.2, D-052): Settings → Reminder, off by default; turning it on asks Android for the
  notification permission (a no keeps it off with a message), then 8 PM, changeable with the time picker; one local
  notification (flutter_local_notifications 23.2.0 + timezone + flutter_timezone, approved by the human, Q-30),
  inexact, rescheduled in the app's language at every launch and language change. On but notifications since
  turned off in the phone's settings: a line under the switch says so (checked on open, after turning on, on resume).
- Streak (FR-17, Q-30 ASSUMED): consecutive local days with an answered question (mocks and drills; demo exams only
  in the demo), on Course home under the next-step card; it reads again after every answer (taps during a read share
  one read).
- Tests: 47 in test/features/reminders; mutations caught (permission ignored, off without cancel, failed save,
  no resync, blanks or demo counted, events removed, demo ignored, blocked line hidden or shown when off, no recheck
  on resume, Course home gate, closed-stream guard, keepOnlyOwner event). `verify.sh check` OK. Reviewer: PASS twice
  (should-fix items done: blocked notifications, guest test, gate, closed guard, keepOnlyOwner, coalescing).
- Phone (debug, then the release build): streak 0 → 1 after one answer; permission prompt, "Don't allow" message,
  Allow → alarm at 20:00; set 3 minutes ahead, the notification posted on time in both builds ("Time to study", channel
  study_reminder; the release build proves R8 keeps the plugin's stored schedule) and moved to the next day; the
  blocked line with notifications revoked, gone after granting and coming back; Bangla at 2.0 fits (Settings group,
  blocked line, streak card); off cancels the alarm. Phone restored (font 1.0, app language = phone, permission
  revoked, no alarm). Not checked on the phone: blocking only the reminder channel (no adb command; covered by tests).
### 2026-12-24 — F063 passing
- Downloads (FR-3.5, D-051): Settings → Storage → "Downloaded papers" (with the total) opens `/settings/downloads`:
  each stored paper, newest first, with university, unit, version and size (UTF-8 bytes, decimal KB/MB), and Delete
  (asks first). Deleting fires `bundlesChanged`: Practice, Fix my mistakes and Past papers' "Saved on this phone"
  follow; exams keep their own copy (D-030), so results and reviews stay. A damaged copy is listed by its code.
  17 new EN/BN keys.
- Reviewer: FAIL (Past papers kept saying "Saved on this phone" for a deleted paper: its tab stays alive under
  Settings), fixed with a test (`bundleRevisionProvider` moved to `core/db`, watched by Past papers); should-fixes
  taken (no missed update during the first read, with a test; a review opens after its paper is deleted), then PASS.
- Phone (debug build, 2026-12-24): demo → Settings → Storage shows "0 papers · 0 KB on this phone"; Downloads shows
  the summary and the empty notice, in English and in Bangla at font 2.0 (fits); 0 Flutter errors. Phone restored
  (font 1.0, language "Same as the phone", demo left, stay-awake off). Listing and deleting real downloads needs a
  signed-in student (port 8100 isn't tunnelled): covered by widget tests.
### 2026-12-24 — F060 passing
- Delete my course data (FR-9.3, D-050): `DELETE /api/v1/me` (new `privacy` module) deletes the learner's attempts
  (answers and corrections by cascade) and learner row in one transaction, the row locked first; 204 also when there
  is nothing; DB down or a racing write → 503, nothing deleted. App: Settings → Account → "Delete my course data"
  (signed in only), danger-coloured confirm; the server first, then the phone (`ExamStore.clear`), inside
  `AttemptSync.hold` so nothing queued is sent in between. Rule I4 refresh on a refused token; offline / refused /
  signed out / phone failed each say what happened.
- Reviewer: FAIL (no test that the delete uses the hold; the phone-failure path untested; plus should-fixes: the row
  lock, IntegrityError, the guarded rollback, Rule I4, a "refused" message, the known gap in D-050). All fixed, each
  with a test and a mutation that the test catches.
- Phone (debug build, 2026-12-24): demo → Settings → Account shows only "Leave the demo" (no delete row); 0 Flutter
  errors; demo left; font 1.0, stay-awake off. The signed-in path can't be reached on the phone (port 8100 isn't
  tunnelled), so it is covered by widget and backend tests only.
### 2026-12-24 — F054 passing
- Flash cards (FR-6.3, D-049, Q-29 ASSUMED): "Flash cards" under "Start practice" (same subject and count, drill
  order). Front: question and options; "Show answer" or a tap turns the card (Y-axis flip, none with Reduce Motion) to
  the correct option (colour, icon, words) and the explanation; then Know it / Again by button or swipe (right / left).
  Again → back of the deck. Summary: known first time, seen again, "not saved". Nothing stored or sent. The start
  guard now also refuses while a drill or deck is open (taps reach Practice during the push transition).
- Reviewer: FAIL (flip never animated: the card was rebuilt under a new Dismissible; swipe ignored Reduce Motion and
  left a 300 ms window), FAIL (the scroll key kept a returning card's offset), each fixed with a test, then PASS.
  Content reviewer: PASS; its notes taken (unused string, wipe closes a deck, BN wording, held/figure tests).
- Phone (debug build, 2026-12-24): demo DU Unit-A BN → Practice → "Flash cards": 10 cards, maths options and source
  line; "Show answer" marks the correct option; swipe right → 1 known; swipe left (from mid-screen) → Again; "Know it"
  → 2 known; close → "End flash cards?" → Practice. A swipe from the screen's right edge is Android's back gesture: the
  leave dialog, as it should. 0 Flutter errors; demo left; font 1.0, stay-awake off; dump and screenshots deleted.
### 2026-12-24 — F053 passing
- Fix my mistakes (FR-6.2, D-048, Q-28 ASSUMED): a card on Practice with the count of questions whose latest showing
  in any mode was wrong or blank (mock = whole paper, drill = questions asked; held/bonus/keyless never), graded on
  each attempt's own paper by the shared engine. "Practise my mistakes" runs up to 20, oldest first, as a drill (saved
  and sent like one), so a right answer takes a question off the list. One start at a time from Practice (shared
  guard, released before the drill screen opens so a sign-out redirect can't leave it stuck).
- Reviewer: FAIL (a weakened practice test), then FAIL (the first guard stuck after a sign-out mid-drill, found with
  a probe), fixed, then PASS. Content reviewer: PASS; its Bangla wording taken. 893 mobile tests.
- Phone (debug build, 2026-12-24): demo DU Unit-A BN → Practice shows "Nothing to fix yet"; a drill with 2 skipped
  → "2 questions to fix"; "Practise my mistakes" asked those 2 (summary titled "Fix my mistakes"), one answered right
  → "1 question to fix". 0 Flutter errors; demo left; font 1.0, stay-awake off; dump file deleted.
### 2026-12-24 — F052 passing
- Corrections (D-047, Q-26 ASSUMED, Q-27 ASSUMED). Backend: the importer re-grades each set's attempts on other
  releases in the set's transaction on every run (comparable releases only: same ids and negative marking, corrected
  questions' stem/options/figure unchanged, no answered question reworded); `attempt_correction` (migration 0004);
  `GET /me/corrections`, `POST /me/corrections/{id}/seen`; a late submit on an old release is re-graded at submit;
  `GET /sets/{code}/bundle?release=` serves a stored release. App: `CorrectionSync` after the queue (launch, sign-in,
  resume, hand-in) takes the re-graded result and its release's paper; Course home shows a mock's mark change until
  dismissed (drift schema 6, `correction_notices`).
- Reviewers: both FAIL first (figure not compared; a phone stuck forever when a later release corrected nothing, since
  it only asked for the current bundle). Fixed with `?release=`, svg, negative-marking and answered-reworded rules,
  every-run re-grade, per-set failure; tests and mutation checks for each. Re-review: both PASS.
- Phone: installed over the old build; its real database upgraded 5 → 6 (new table, data kept), demo Course home opens,
  0 Flutter errors; phone left on the sign-in screen, settings unchanged. The signed-in correction path can't be shown
  on the phone (port 8100 not tunnelled); covered by the app flow test (`result_flow_test.dart`).
### 2026-12-24 — F051 passing
- `import --all` (every PUBLISHED set; course `<university>-<unit>-<language>`, demo courses kept; twins from the
  catalogue `edition_version`) and `sync` (daily at `CATALOG_SYNC_AT`, 21:00 UTC; compose service `catalog-sync`,
  profile `sync`, off by default). D-046; Q-24 ASSUMED (titles in `content/catalog/course_titles.json`), Q-25 OPEN.
- Live: 52 of 88 sets import (36 refused by existing checks, see "Noticed"); the local dev DB now holds them in
  9 courses (6 new: DU-C/D/FA-bn, JU-A/D/H-bn). A re-run is all `unchanged`. 4 local test releases with wrong twins
  (my own runs, no attempts) were deleted and re-imported.
- Reviewers: exam-content PASS on content (FAIL on review_diff, fixed; twins rebuilt from the catalogue); code FAIL
  (invalid PUBLISHED entries skipped silently, fixed with 10 more items), then PASS. 38 tests in test_import_all.py,
  key rules mutation-checked.
### 2026-12-24 — F042 passing
Progress screen (D-040) from stored attempts, as course-service counts. Reviews PASS; phone checked EN 1.0 / BN 2.0
and restored right after the 2.0 check.

### 2026-12-23 — F041 passing
Subject drill (D-039). Pool from downloaded sets (not held, not bonus, with a key), order never → wrong → right,
instant explanation, one attempt per set queued like mocks (demo never), time split across sets, Course home counts
drills (180 min cap, Q-15). Reviews PASS after fixes. Phone checked EN and BN 2.0; human asked why the phone's text was
big: it was the 2.0 font-scale check, restored right away (restore the phone immediately after each check).

### 2026-12-23 — F040 passing
Review screen (D-038): every question with your answer, the correct answer (never for held or bonus) and the
explanation (hidden for held, Q-20); filters all/wrong/not answered/flagged with counts and subject chips; same
engine as the result. Reviews: content PASS ×2, code PASS; should-fixes done. Phone: EN 1.0 + BN 2.0, on-device tests
pass. 566 app tests; 14 mutants, 14 caught.
### 2026-12-23 — F039 passing
Result screen and the attempts sync queue (D-037): exactly-once send with the body unchanged, backoff, 409 read back
only if it is this attempt, the owner and token checked before each send, the server's result replacing the phone's;
readiness and best score from stored mocks. Reviews: content PASS ×2; code FAIL (wrong-account race, BN digits,
untested HTTP) → PASS. Phone: EN 1.0 + BN 2.0 demo mocks; found and fixed Latin digits, a hyphen for minus and a cut
title. 542 app tests; 25 mutants, 23 caught.
### 2026-12-23 — F038 passing
- Start sheet (`/papers/:noteCode/start`): the bundle's own duration, count, negative marking, held count and source
  line; refuses a paper the exam or the marking can't run. Exam screen (`/exam/:attemptId`): timer + Submit fixed
  (never shrunk), question number/subject/answered count scroll with the question, the paper's letters (ক-ঘ / A-D),
  tap again clears, flag, source line, leave dialog. Answer sheet (`/exam/:attemptId/omr`): cells, legend, subject
  filter, jump. Submit dialog with the blank count; hand-in → Course home with a message (result screen is F039).
- Review: content FAIL (no source line) and code FAIL (timer squeezed in the app bar) → fixed → both PASS; their
  should-fixes done (checkGradable on the sheet, no retry for a broken paper, question area ≥ 380 px at 2.0).
  Mutations: all killed but the Start guard (covered by the store's own check) and two unreachable guards.
- Phone (TMRV07P5G): EN and BN at system font 1.0 and 2.0; kill and relaunch kept answers, flag and time; 0 errors.
### 2026-12-23 — F013 passing
- `app/importer/mathml.py`: own strict MathML → LaTeX converter (D-019), no dependency. `<tex>`/`<tex display>`, or
  `<mathml>original</mathml>` + `latex_ok: false` on any failure. Per-element attribute allow-list, strict mathvariant,
  token children fail, double-script and lone-`\` checks, leftover-MathML check, Bangla words fail (renderer can't
  shape them). 18 golden cases in `content/fixtures/mathml/` (17 `.tex`, 1 `.fail`), 148 tests.
- Review: code review FAIL ×2 (4 blockers: silent drops in tokens, `\sqrt[` brackets, trailing `\`, unmatched
  MathML; then `voffset` faking a script) → fixed → PASS. Content review FAIL (Bangla words garbled; double scripts
  accepted) → fixed → PASS. A false "confirmed on the device" comment of mine was caught and removed.
- Evidence: 804/806 formulas of DU_A_2025-26_EN (fixture), DU_A_2025-26 and DU_A_2024-25_EN (live) convert; the 2 are
  Bangla-word explanations (611208, 611222). Scratch flutter_math_fork 0.7.4 parses/renders all outputs (983 strings).
### 2026-12-23 — F007 passing (P0 complete)
- `scripts/sync_assets.py` (`sync`/`check`) replaces the bash copy/drift code in verify.sh: fails closed on a broken
  `demo_sets.json` (nothing deleted), syncs every `content/grading/*.json`, removes/flags any copy without a source
  (stale release, stray file). 10 stdlib tests in `scripts/tests/`, run by `verify.sh static`. Copies committed in
  `apps/mobile/assets/`, declared in pubspec; `test/assets_test.dart` checks both directions.
- `review_diff.py`: a synced copy is compared with its source; `<code>@<release>.json` names are not e-mail.
- Reviewer: FAIL (bash sync deleted every demo copy and exited 0 on a broken demo_sets.json) → rewritten → PASS.
- device check: TMRV07P5G / Android 16 (BS88823AA14C0601334): installed (DEMO_MODE=true, grading assets in the APK),
  integration_test n/a, EN+BN launch checked, no crash.

### 2026-12-23 — F005 passing
- Flutter 3.50.3 skeleton (D-017): go_router shell with 4 tabs, theme tokens light+dark, EN/BN gen-l10n, Riverpod.
- Found on the phone: back on a non-Home tab closed the app → shell `PopScope` returns to Home first. Reviewer found
  an unsupported device language fell back to **Bangla** (gen-l10n sorts `bn` first) → `resolveAppLocale` falls back to
  English. 14 widget tests.
- device check: TMRV07P5G / Android 16 (BS88823AA14C0601334): installed (DEMO_MODE=true), integration_test n/a (none
  yet), EN+BN checked (4 tabs, dark mode, back, app language hi→EN / none→system EN / bn→BN), no crash.

### 2026-12-23 — F012 passing
- `app/importer/exam_html.py`: `const EXAM` read with `raw_decode` (no eval); typed `ExamSet`/`ExamQuestion`; every
  check fatal for the set and reported together (count, bonus count, nums, ids, options A-D in order, answers);
  null answer only on held/bonus (D-018); unknown question keys rejected; `fetch_exam` URL-encodes and refuses
  non-PUBLISHED notes. 58 tests. Two live pages fetched once to check (DU_A_2025-26, DU_A_2024-25_EN).
- Content review: parser output = source on 4 pages (0 mismatches). Code review: FAIL (D-018 overstated "grading never
  reads a bonus answer") → reworded, Q-14 opened (counting of a no-key bonus; not in any demo set) → re-review PASS.
- Slip: the F012 commit carried a half-updated PROGRESS.md (a scripted edit failed after the first change); fixed in
  the next commit.

### 2026-12-23 — F011 passing
- `app/importer/catalog.py` (typed `Catalog`/`CatalogNote`/`University`; one bad note or university is skipped and
  reported, a broken top level or duplicate code fails; relative-path-only URLs; Decimal marking/QA score),
  `fetch.py` (polite `Fetcher`: UA, 1 s delay, backoff on 5xx only), `python -m app.importer catalog [--file]`.
- httpx moved to runtime deps (approved for the importer), respx added for tests. 47 tests, no network.
- Live run: 88 published of 91, 0 skipped, all 4 demo sets listed. Reviewer: PASS; should-fix items applied
  (real sort-order tests, duplicate university fatal, URL check, bad university skips only its notes, no bool counts).

### 2026-12-23 — F010 passing
- `app/importer/subjects.py`: `lookup_key` (NFC, spaces collapsed, casefold; keys only, content untouched),
  `SubjectMap.load()` validates `subjects.json` (ERROR/WHY/FIX), aliases = `en` + `aliases` (ids are not aliases),
  `UnknownSubjectError` shows code points and the NFC form to paste. `paths.content_dir()` resolves lazily.
- 21 tests: every catalogue and exam-fixture subject string maps. Live catalogue (91 notes) all map; 6 JU_D sets say
  "Other" at set level (not demo sets) → their question subjects decide (F012+); note updated in `subjects.json`.
- Reviewer: PASS; should-fix items applied (NFC paste hint, lazy paths, validated load, real casefold tests).

### 2026-12-23 — harness: review_diff asset names
- `scripts/review_diff.py` flagged iOS asset names (`Icon-App-20x20@2x.png`) as e-mail addresses; image scale suffixes
  are now skipped (real addresses are still flagged). Found while F005's files sat uncommitted.
- Slip: that commit (827eb24) also swept in F010's staged files before its review and `feature.py verify`. F010 stays
  active until verified; any review fixes land in the F010 commit (no history rewrite). Lesson: commit by path.

### 2026-12-23 — F006 passing
- `app/export_openapi.py` (deterministic: sorted keys, fixed settings) → `packages/api-contract/openapi.json`;
  drift checked by `verify.sh contract` and by `tests/test_export_openapi.py` (so `verify.sh check` catches it too).
- CI: push on every branch + PR, with a concurrency group. Before this, CI failed at "Verify contract" since F002, so its
  "Verify check" step had never run. Evidence: `feature.py verify F006` → OK (60 backend tests).

### 2026-12-23 — F005 built, blocked on the phone
- Flutter 3.50.3 skeleton (D-017: Material from `package:material_ui`), APK installed and running on the phone; the
  on-screen check is waiting for the phone to be unlocked.

### 2026-12-23 — F004 passing
- Models for all 9 Data_Model §1 tables, Alembic async env, migration `0001`, `db_session` per-test rollback fixture,
  migration round trip + drift tests (incl. CHECK constraints, which Alembic ignores). Decisions: D-016.
- Reviewer failed it once (PK column order, char(1)); fixed by regenerating the uncommitted 0001, then PASS.
  Evidence: `feature.py verify F004` → OK (56 backend tests); `alembic check` clean on the dev DB.
- The repo hook blocks destructive SQL and full-schema Alembic downgrades from the shell: tests never drop databases;
  a local DB reset is a human step (`docker compose -f infra/docker-compose.yml down -v`).

### 2026-12-23 — F003 passing
- `infra/docker-compose.yml` (postgres:16.16 on 127.0.0.1:5433, course-service on 127.0.0.1:8100, healthchecks),
  `apps/backend/Dockerfile` (non-root, `uv sync --locked`), `GET /api/v1/health/ready` (200 / 503 `db_unavailable`).
- Evidence: `verify.sh smoke` PASS; manual: postgres stopped → 503, `/health` 200, restart → 200; 27 backend tests.
  Reviewer: PASS; its should-fixes applied (readiness worst case < 5 s + hang test, `pg_isready -h`, pinned tags).

### 2026-12-23 — F002 passing
- course-service skeleton in `apps/backend`: app factory (`uvicorn --factory app.main:create_app`), pydantic-settings,
  structlog with PII redaction for structlog *and* stdlib/uvicorn loggers, one error envelope, `GET /api/v1/health`.
- Reviewer sub-agent failed it twice on log leaks (exception messages, uvicorn's own traceback, pydantic loc keys);
  all fixed and covered by tests (22). Evidence: `feature.py verify F002` → RESULT OK; reviewer's real-uvicorn probes → 0 leaks.

### 2026-12-23 — F001 passing
- Harness self-checks green; `bash init.sh --no-infra` → READY (Flutter 3.50.3 present on this machine).

### 2026-12-23 — harness created
- Built from the "Harness Engineering" workshop structure: CLAUDE.md (router) + AGENTS.md, docs/ (one topic per file),
  .claude/ (settings, 5 hooks, 8 skills, 2 sub-agents), feature_list.json with a human-only demo gate, PROGRESS.md,
  DECISIONS.md, init.sh, scripts/ (verify.sh, feature.py, review_diff.py, check_grading.py, check_bundles.py, check_l10n.py).
- Facts gathered: Campus365 beta OpenAPI snapshot (804 paths, Bearer auth, many `any` responses); question bank catalogue
  (91 sets, 88 published) and two exam pages saved as fixtures; subject strings need NFC normalisation; DU Unit-A 2025-26
  is a 45-minute paper.
- Evidence: `python scripts/check_grading.py` → OK (12 grading + 4 readiness cases, all matching hand-computed values);
  `python scripts/feature.py validate` → OK (54 features); `bash scripts/verify.sh check` → OK (app sections SKIP).
