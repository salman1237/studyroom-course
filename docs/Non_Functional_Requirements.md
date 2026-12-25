# Non-Functional Requirements

**Read when:** performance, security, offline, accessibility or scale matters to the task.
Each line is measurable. "Evidence, not vibes": report numbers, not impressions.

## Performance
| Id | Requirement | How it's checked |
|---|---|---|
| NFR-P1 | course-service p95 under 300 ms for list/detail endpoints and under 800 ms for attempt submit (local, 50 concurrent users) | `apps/backend/tools/load_test.py` (F065, D-065: 4 workers, every list/detail read the app makes, 20 mocks per learner, each endpoint judged), numbers in PROGRESS.md |
| NFR-P2 | Bundle endpoint returns `304` on a matching ETag | backend test |
| NFR-P3 | App cold start to Course home under 3 s on a 3 GB Android phone (release build) | manual, measured, D demo gate |
| NFR-P4 | Scrolling the OMR grid and the review list at 60 fps on a mid-range phone; no web view in lists | Flutter DevTools, demo gate |
| NFR-P5 | A 180-question set opens in under 1 s after download | widget/integration test timing |

## Reliability and offline
| Id | Requirement |
|---|---|
| NFR-R1 | A downloaded set can be taken, submitted and reviewed in airplane mode. |
| NFR-R2 | Killing the app during an exam loses no answers and doesn't change the end time. |
| NFR-R3 | Attempts submitted offline sync later exactly once (idempotent `attempt_id`). |
| NFR-R4 | Campus365 downtime doesn't block exams; only sign-in and leaderboard show an error. |

## Security and privacy
| Id | Requirement |
|---|---|
| NFR-S1 | No passwords stored by course-service or the app; only the Campus365 access token, in secure storage. |
| NFR-S2 | Every course-service endpoint except health requires a valid Campus365 bearer token (401 otherwise). |
| NFR-S3 | No email, name, phone, token or answers in logs, analytics or crash reports (`review_diff.py` enforces in code). |
| NFR-S4 | Dependencies scanned (`pip-audit`, `flutter pub outdated`) before the P1 release. |
| NFR-S5 | Rate-limit attempt submits per user (P1). |

## Accessibility and language
| Id | Requirement |
|---|---|
| NFR-A1 | All UI strings in English and Bangla; switching language needs no restart. |
| NFR-A2 | Layout works at text scale 1.3 on a 360 dp wide screen; key screens tested at 2.0. |
| NFR-A3 | Contrast meets WCAG AA (4.5:1 for text). |
| NFR-A4 | Screen-reader labels on all controls; the OMR grid announces "Question 12, answered, flagged". |
| NFR-A5 | Correct/wrong never shown by colour alone. |

## Maintainability
| Id | Requirement |
|---|---|
| NFR-M1 | `verify.sh check` passes on every commit; CI runs it on every push. |
| NFR-M2 | The course-service OpenAPI (`packages/api-contract/openapi.json`) is regenerated and committed with any API change. |
| NFR-M3 | Grading has one rule file and one golden-case file used by both languages. |
| NFR-M4 | Secrets only in environment variables / secret store, never in git. |

## Scale (P1 targets)
| Id | Requirement |
|---|---|
| NFR-SC1 | 10,000 daily active students, 2,000 concurrent during exam season. |
| NFR-SC2 | 100 sets × up to 180 questions stored; bundle sizes under 1 MB each (gzip). |
