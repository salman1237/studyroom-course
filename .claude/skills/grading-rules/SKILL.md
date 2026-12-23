---
name: grading-rules
description: Change how attempts are marked or how readiness is computed - rules.json, golden cases, Python and Dart engines together. Use for any change to marking, negative marking handling, held/bonus logic, rounding or readiness.
---

# Grading rules change

Read first: `docs/Exam_Engine_Spec.md`. Marks are student-facing: a silent change is a bug.

1. **Spec first:** update `docs/Exam_Engine_Spec.md` with the new rule and why. If the change comes from the client or a
   university notice, record the source in DECISIONS.md.
2. **Rules:** edit `content/grading/rules.json` (decimal values as strings).
3. **Golden cases:** add or update cases in `content/grading/golden_cases.json` that fail under the old rule and pass under
   the new one. Keep every existing case unless the spec change makes it wrong (say which in PROGRESS.md).
4. `python scripts/check_grading.py` must pass (its reference implementation must agree with your expected values; if
   the reference itself needs the new rule, update it in the same change).
5. **Both engines:** `apps/backend/app/domain/grading.py` and `apps/mobile/lib/domain/grading.dart`. Decimal arithmetic
   only, half-up rounding, held first.
6. `bash scripts/verify.sh sync` (copies the files into the app), then run both golden tests:
   `cd apps/backend && uv run pytest tests/domain/test_grading.py -q` and
   `cd apps/mobile && flutter test test/domain/grading_test.dart`.
7. Run the `exam-content-reviewer` sub-agent.
8. P1 only: stored attempts graded under the old rule may need re-grading; ask the human before touching stored marks.
