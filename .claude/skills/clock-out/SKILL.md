---
name: clock-out
description: End-of-session routine. Use before ending a session, when a feature looks done, or when the stop-gate hook blocks you.
---

# Clock out (clean-exit checklist)

1. **Self-review the diff:** `python scripts/review_diff.py`. Fix every ERROR. Then read the diff yourself:
   - Do the packages/APIs I used really exist for the locked versions? Are the Campus365 paths in the spec snapshot?
   - Does it change only what the feature needs?
   - Were any tests weakened, skipped or deleted?
   - Are errors, empty states, offline, Campus365 down, BN locale and text scale handled?
2. **Independent check:** run the `reviewer` sub-agent on the diff, and `exam-content-reviewer` if importer output,
   bundles, grading or exam/result/review screens changed. Address every FAIL item.
3. **Physical device** (features that change `apps/mobile`): install the debug APK on the connected phone, run
   `integration_test` there and check the feature by hand in EN + BN, per `docs/Testing_Standards.md` §9. Keep the
   evidence line for PROGRESS.md. No phone connected → `feature.py block <ID> "no physical device connected"`.
4. **Verify:** `python scripts/feature.py verify <ID>` (runs the feature's command + `verify.sh check`).
   If it fails, the feature stays active. Never edit states by hand.
5. **Update PROGRESS.md:**
   - Last session: date, feature, what was done, evidence (the verify output summary, and the device check line for
     mobile features).
   - Next steps: the exact next action for a fresh session.
   - Blocked / Noticed / BN to review / Known issues as needed.
6. **DECISIONS.md:** append an entry for any choice a future session must not re-litigate (package chosen, version
   pinned, a shape confirmed, a trade-off).
7. **Commit and push** only verified work:
   `git add -A && git commit -m "F0xx: <behavior>" && git push`.
   If the push is rejected (the remote moved), `git pull --rebase`, then push again. Never force-push.
   Then continue with the next feature (autonomous mode, see CLAUDE.md), unless phase D is complete: then stop and report.
8. No debug code, stray files, skipped tests or commented-out blocks left behind. The standard startup
   (`bash init.sh`, `bash scripts/verify.sh check`) still works.
