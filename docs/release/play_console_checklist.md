# Admission Aid: Play Console checklist (F066)

F066 passes when a release build installed **from the Play internal testing track** runs on the test phone
(verification: manual). Steps marked **human** need the Play developer account or a decision only the human can make;
an agent never signs in to Play Console or handles the key's passwords.

## 0. Decisions (human)
- [ ] Which Play developer account publishes the app (Campus365's organisation account, or another). This sets
      `{{OPERATOR}}` in `privacy_policy.md`. A **personal** account created after 13 Nov 2023 must run a closed test with
      at least 12 testers for 14 days before production access; internal testing is not limited.
- [ ] The privacy contact `{{CONTACT_EMAIL}}` (read by someone; it receives deletion requests) and `{{EFFECTIVE_DATE}}`.
- [ ] Where the privacy policy is published (`{{POLICY_URL}}`): a public HTTPS page, reachable without signing in,
      not a PDF. For example a page on the Campus365 site.
- [ ] `{{LOG_DAYS}}`: how long server logs are kept. Today Docker keeps the containers' logs until a redeploy replaces
      the container (no rotation set in `infra/deploy/docker-compose.yml`); set a rotation that matches the number.
- [ ] `{{SENTRY_DAYS}}`: the Sentry project's data retention (its plan), and in the project's settings turn on
      "Prevent storing of IP addresses" (the app already sends no personal data, D-061).
- [x] Q-01: store builds use the main Campus365 API (`api.campus365.app`, F128).
- [ ] The Admission Aid StudyRoom's invite code and id, with a comma, as the GitHub variable `C365_ROOM_ID` (or `--dart-define`), before the build that goes to Play.

## 1. Upload key (human, once)
- [ ] Create the upload key on the human's own computer, kept outside the repo and backed up:
      `keytool -genkeypair -v -keystore ~/keys/admission-aid-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload`
- [ ] Write `apps/mobile/android/key.properties` (gitignored; `storeFile` an absolute path), see
      Mobile_Guidelines §8. Never commit it, paste it in chat or put the passwords in a shell command.
- [ ] Turn on **Play App Signing** when creating the app (Google keeps the app signing key; the upload key can be
      reset by Google support if lost).

## 2. Build (human or agent, with the key on that machine)
- The GitHub "latest" release holds this same build as `admission-aid-<sha>.aab` (D-094), but signed with the debug key:
  good for a look, refused by Play. Build it here with the key. Its version code is the workflow's run number.
- [ ] Increase the build number for every upload (Play refuses a versionCode it has seen): `--build-number=<n>`.
- [ ] `cd apps/mobile && flutter build appbundle --release --build-number=<n> --dart-define=C365_API_BASE=https://api.campus365.app --dart-define=C365_ROOM_ID=<invite code>,<id> --dart-define=COURSE_API_BASE=https://api-studyroom.salmandev.io`
      (no `DEMO_MODE`: the store build has no demo entry). Play takes the `.aab`, not the APK.
- [ ] Check the signer is the upload key: `apksigner verify --print-certs` on an APK of the same build, or
      `jarsigner -verify -verbose -certs build/app/outputs/bundle/release/app-release.aab`.
- [ ] Optional `--dart-define=SENTRY_DSN=...` (F062): only with the Sentry project the human created; keep it out of git.

## 3. Create the app (human)
- [ ] App name "Admission Aid", default language English (United States) with Bangla (bn-BD) added, app, free.
- [ ] Store listing from `store_listing.md` (both languages), icon, feature graphic, screenshots.
- [ ] Category Education; contact email.

## 4. App content (human, answers drafted here)
- [ ] Privacy policy URL.
- [ ] App access: "All or some functionality is restricted" → give Google's reviewers a **test** Campus365 account
      (made for the review, never a real student's) with instructions: sign in, choose DU Unit A. Entered only in
      Play Console, never in git.
- [ ] Ads: no ads.
- [ ] Content rating questionnaire: category "Reference, News, or Educational"; no violence, sexuality, language,
      drugs, gambling; no chat and no content shared between users, but the app shows the Campus365 Study Room
      leaderboard, which lists other students' entries (F043; its exact fields are Campus365's, Q-04): answer the "users can see each other"
      questions with that in mind; no location sharing; no digital purchases. Expected: Everyone / PEGI 3.
- [ ] Target audience: 13–15, 16–17, 18+ (not under 13; not designed for children, so not in Families).
- [ ] Data safety: from `data_safety.md`.
- [ ] Data deletion: `https://admissionaid.salmandev.io/delete-account` (F118). Before that, confirm who at Campus365 deletes
      an account and how fast (Q-51), and fill in {{ACCOUNT_DAYS}} in the policy.
- [ ] Government app: no. Financial features: none. Health: none. News app: no.

## 5. Internal testing (human, then the check)
- [ ] Testing → Internal testing → create a release, upload the `.aab`, release notes EN+BN.
- [ ] Testers: an email list with the test phone's Google account; open the opt-in link on the phone.
- [ ] Uninstall the side-loaded build first (its debug signature differs from Play's, so Play can't update it; the
      phone's local data of that build is lost).
- [ ] Install from Play on the phone, sign in, take a demo-free mock, check the result reaches course-service.
- [ ] Then `python scripts/feature.py verify F066` refuses (manual) and the human approves F066.

## 6. Before production (P1 release, NFR-S4, NFR-S5)
- [ ] Dependency scan: `pip-audit` (backend) and `flutter pub outdated` (mobile); `pip-audit` is not installed yet
      (a new tool: ask first, Rule G6).
- [ ] NFR-S5 rate-limit attempt submits per user: not built yet (PROGRESS.md "Noticed").
- [ ] Database backups for the deployed course-service (D-066): none set up yet.

## 7a. Runbook: a request to delete an account (staff, F118)
Students ask in the app or on the public page; the course data is deleted at once. Look at the console's Overview: it says
when someone waits.
1. Console → Students → "Account deletion requests": the oldest first, with the username, the uid and how long they have waited.
2. Ask Campus365 to delete the account with that username and uid. Wait for their yes.
3. "Campus365 has deleted it…", type the username, "Close the request". Course data made since is deleted too, and the
   username and uid are removed from our side. If the student took it back: "Student took it back…".

## 7. Runbook: a deletion request by email (staff)
The policy promises: check the account with Campus365, delete within 30 days, reply. course-service stores no email,
so the request is matched by its Campus365 username, and Campus365 confirms the email belongs to that account.
1. Reply that it is received. Ask Campus365 (their support or admin) to confirm that the sender's email is the email
   of the Campus365 account with the username given. No confirmation: delete nothing, say why.
2. In the admin console (admissionaid.salmandev.io → Students), search the username. Open the student: exactly the
   right account (Campus365 confirmed it in step 1), or stop and ask Campus365 for the uid (paste it in the search).
3. "Delete course data…", type the username exactly, "Delete permanently". It deletes in one transaction exactly
   what `DELETE /api/v1/me` deletes (attempts with their answers and corrections, ranked mocks, reports and the
   learner row) and records it under "Deletions done": who, when, the counts and the uid's hash only (F085).
   The console unavailable: the same delete by hand on the VPS, in the compose project's Postgres container:
   `BEGIN; SELECT uid FROM learner WHERE uid = '<uid>' FOR UPDATE; DELETE FROM attempt WHERE uid = '<uid>'; DELETE FROM learner WHERE uid = '<uid>'; COMMIT;`
   (no record is written then: note the date and the uid's hash yourself).
4. Reply that it is done. The console keeps the record (date, counts, the uid's hash; no email, no username).
Never paste the email, username or uid into chat, git or a commit. An agent does not do this runbook; staff do.

