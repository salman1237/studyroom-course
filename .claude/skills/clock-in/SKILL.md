---
name: clock-in
description: Start-of-session routine for this repo. Use at the beginning of every work session, or when the user says "continue", "pick up where we left off", or "what's next".
---

# Clock in

0. `git pull --rebase` so you start from the latest pushed state.
1. Read `PROGRESS.md` fully, then the latest 3 entries of `DECISIONS.md`.
2. `python scripts/feature.py status`
   - If a feature is **active**, continue it. Do not start another (WIP = 1).
   - If none is active: `python scripts/feature.py next`, then `python scripts/feature.py start <ID>`.
   - If `next` says "nothing ready" and the status shows **gate P1: LOCKED** with phase D complete: **stop**. Tell the
     human the demo is ready, point to `docs/Demo_Script.md`, and wait. Never try to open the gate.
   - If the next feature needs an OPEN answer (`docs/Open_Questions.md`), block it:
     `python scripts/feature.py block <ID> "Q-nn"` and take the next ready one.
3. `bash scripts/verify.sh check`. If red, fixing it **is** the task. Note it in PROGRESS.md.
4. Read the feature's FR in `docs/Functional_Requirements.md` and only the topic docs it needs (table in `CLAUDE.md`).
5. Write or find the feature's verification test first and confirm it **fails** for the right reason.
6. State in one line what "done" means for this feature, then build.

On a machine without Flutter, mobile features can't be verified: say so and work on backend/importer features, or ask
the human to switch to the build VM.
