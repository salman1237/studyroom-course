# Admission Aid: Play Console "Data safety" answers (draft, F066)

Answers for Play Console → App content → Data safety, checked against the code on 2026-12-25 (Data_Model.md,
API_Design.md, D-061, the release manifest). They must match `privacy_policy.md`. Change both when what the app
collects changes.

Permissions in the release APK (`aapt2 dump badging`): `INTERNET`, `POST_NOTIFICATIONS` (daily reminder, F059),
`RECEIVE_BOOT_COMPLETED` (re-creates the reminder after a restart), `VIBRATE`. No location, contacts, camera,
microphone, storage or phone-state permission.

## Overview

| Question | Answer |
|---|---|
| Does your app collect or share any of the required user data types? | Yes |
| Is all of the user data collected by your app encrypted in transit? | Yes (HTTPS only: course-service, Campus365, Sentry) |
| Do you provide a way for users to request that their data is deleted? | Yes: in the app (Settings → Delete my course data, F060) and by email (`privacy_policy.md`) |

## Data types

"Collected" = sent off the phone. Nothing is **shared** (transferred to a third party for its own use): Campus365
is the account provider the user signs in with, and Sentry is a service provider processing on our behalf, which
Play does not count as sharing.

| Data type | Collected | Shared | Optional? | Purposes | What exactly |
|---|---|---|---|---|---|
| Personal info → Email address | Yes | No | Required | Account management | typed at sign-in and sent only to Campus365 (with the password) to sign in; course-service never receives or stores it |
| Personal info → User IDs | Yes | No | Required | App functionality, Account management | Campus365 user id and username on course-service's learner record; each attempt and report carries the user id |
| App activity → Other actions | Yes | No | Required | App functionality | mocks and drills: paper, chosen answers, start/hand-in times, marks (a ranked mock's start is recorded when it starts); question reports (question and reason) |
| App activity → Other user-generated content | Yes | No | Optional | App functionality | the free-text note of a question report |
| App info and performance → Crash logs | Yes | No | Optional (asked first, off until yes) | App functionality (stability) | Sentry crash report, rebuilt without any personal data (D-061) |
| App info and performance → Diagnostics | Yes | No | Optional (same answer) | App functionality | app version and Android version inside the crash report (no device model or id) |

Not collected: location, financial info, health, messages, photos and videos, audio, files and docs, calendar,
contacts, web browsing, device or other ids (no advertising id), name, phone number. Play counts what the app sends
off the phone to anyone, so the sign-in email to Campus365 is declared above even though course-service never sees it.

Is the data processed ephemerally? No (attempts are stored).

## Account deletion (Play Console → App content → Data deletion)

- The app lets users create an account? No: it signs in with an existing Campus365 account. Whether Play Console
  then requires the deletion link is for the human to confirm against the Console's own wording; give it anyway (it
  costs nothing): the "Delete your data" part of the published policy, `{{POLICY_URL}}#delete-your-data`.
- What is deleted: every attempt with its answers and corrections, ranked attempts, question reports and the learner
  row (`DELETE /api/v1/me`, one transaction; reports and ranked attempts go by cascade), and on the phone the mocks,
  results and progress. Kept for a limited time: server logs (attempt ids and a hashed user id, `{{LOG_DAYS}}` days)
  and crash reports at Sentry (`{{SENTRY_DAYS}}` days), neither holding answers or names. The Campus365 account itself
  is Campus365's.
