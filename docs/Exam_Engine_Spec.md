# Exam Engine Spec

**Read when:** touching the timer, OMR, grading, held/bonus questions, results or readiness.
Numbers live in `content/grading/rules.json`; test vectors in `content/grading/golden_cases.json`.
Both engines (Python `app/domain/grading.py`, Dart `lib/domain/grading.dart`) must pass every golden case.

## 1. Modes
| Mode | Timed | Scored | Shows answers | Phase |
|---|---|---|---|---|
| `mock` (past paper) | yes, set's `duration_min` | yes, with negative marking | after submit | D |
| `practice` (instant explanation) | no | no mark, accuracy only | after each answer | D |
| `drill` (subject drill) | no | accuracy only | after each answer | D |
| `ranked` (F050) | yes, from the server's start | server only | after submit; answers withheld | P1 |

## 2. Marking (mock)
For each question `q` with the student's choice `c` (`null` = blank):

| Case | Mark |
|---|---|
| `q.held == true` | not scored: 0, excluded from `scored_total` (held wins over bonus) |
| `q.bonus_reason` set, no answer key | `+1` for everyone; outcome `bonus`, never right, wrong or blank (Q-14, F078) |
| `q.bonus_reason` set | `+1` whatever `c` is (blank included) |
| `c == null` | `0` |
| `c == q.answer`, or `c` in `q.accepted` | `+1` |
| otherwise | `−negative_marking` (from the bundle) |

**Several correct options (F104, D-083, the human's answer).** Some papers' keys name more than one option (the page
writes `"answer": "A,B,D"`; the site then marks every pick wrong). The bundle keeps `answer` = the first listed letter
and adds `accepted` = every listed letter (at least two, distinct, `answer` among them); a question without
`accepted` has exactly one right option. Any listed option is right (+1), any other pick is wrong
(−negative_marking), blank is 0 (rules `multiple_keys: any_listed_is_right`). Review shows every accepted option as
correct. A bonus or held question with `accepted` follows the bonus/held rows as usual.

**A paper's own mark per right answer (F115, D-089).** Some tests give other than 1 mark per question (RU: 80 questions
for 100 marks, so 1.25). A bundle may say so in `mark_per_correct`; then every `+1` of the table, a bonus question's too, is
that many marks, and the percent is of `scored_total × mark_per_correct`. The result adds `full_marks` (that product), which
the screens show as "out of". Without the field nothing changes: 1 per right answer, no `full_marks`. It must be above 0
with at most `mark_decimals` places (rules `paper_mark_per_correct: from_bundle_if_given`).

- `scored_total = count(questions where not held)`
- `mark = Σ marks`, rounded to 2 decimals **only for display**; store the exact value as a decimal string
  (e.g. `"61.75"`) to avoid float drift between Dart and Python.
- `percent = max(0, mark / full marks × 100)`, the full marks being `scored_total` (× the paper's own mark), rounded half-up to 1 decimal. If `scored_total == 0`: percent `0`.
- Counts reported: `right`, `wrong`, `blank`, `bonus`, `held`. A bonus question **with** an answer key is counted in
  right/wrong/blank by the student's choice and also in `bonus`. A bonus question **without** a key ("bonus only",
  rules `bonus_without_key: bonus_only`, Q-14, F078) is counted only in `bonus`: no choice can be compared with a
  key that isn't there, so it is shown as "Bonus" in the result and review, never as right, wrong or blank. So
  `right + wrong + blank + held + bonus-only == total`. Per subject the same: it adds its +1 and its place in
  `scored_total`, not a right, wrong or blank.
- **Per subject:** the same formulas over that subject's questions.
- **Exactness (both engines, D-025):** marks are exact decimal sums. Percent is computed as an exact fraction
  (`mark × 100 / scored_total`), clamped at `percent_floor`, then rounded half-up, so no binary float or intermediate
  division can move a half. "Half-up" means ties round away from zero (`-0.125` → `"-0.13"`). A rounded zero is
  reported as `"0.00"`, never `"-0.00"`. `negative_marking` and the rule marks have at most `mark_decimals` places
  (refused otherwise, e.g. a value built from a binary float), so a mark is exact and only the percent is rounded.
- **Five options (F105, D-083, the human's answer).** A question has options A-D, or A-E on a five-option paper (a
  paper may mix both). Its `answer`, `accepted` and the student's choice are among its own options; marking is the
  same. The bundle writes `options.E` only on a five-option question.
- **Shown but never scored (F106, D-083).** A bundle question with `not_scored` (`figure_missing`: its figure is only
  in the original paper; `display_broken`: the source shows it broken, a reviewed list; `blank_option`: its option E
  reads only "Blank", a form artefact) is graded exactly as a held question (never scored, not in `scored_total`, left
  out of practice and drill); the screens say why instead of "under review". The source's `held`, key and text are
  unchanged; the grading engines don't change: the mapping to a graded question sets held.
- **Refused input:** an answer for an unknown question id, a choice outside the question's options (A-D, or A-E on a
  five-option question)/null, a repeated question id, a
  non-held non-bonus question without an answer key, or a negative/non-finite `negative_marking`. A question missing
  from the answers is blank. A rules file with a key or value the engine does not implement (unknown keys, precedence,
  rounding, schema, non-string decimals) is refused, never ignored.

## 3. Timer
- On start: `end_at = now_utc + duration_min`. Save `started_at` and `end_at` before showing question 1.
- Remaining time = `end_at − now_utc`, recomputed every second from the clock (never a decrementing counter).
- At ≤ 0: auto-submit with the saved answers; the result says "Time's up".
- If the app was killed and reopened after `end_at`: submit immediately with the saved answers.
- Device clock changes: use monotonic elapsed time while the app runs; on resume, if the wall clock moved backward,
  keep the larger elapsed value (never give extra time).
- As built (F037, D-035, `lib/domain/timer.dart`): elapsed never goes down and is saved with the exam on every tick
  and tap, together with Android's boot clock (time since start-up, counting deep sleep, untouched by clock changes).
  With a boot clock reading from the same boot, elapsed = saved + boot clock since (across a kill and through sleep)
  and the wall clock is not read, so moving the clock either way changes nothing. After a phone restart, or without a
  boot clock, the wall clock counts the time away (the limits are Open_Questions Q-19). Times are whole seconds in
  UTC (`started_at` truncated: on the wall-clock fallback an exam can end up to 1 s early, never late).
- `submitted_at` = `started_at` + min(elapsed, duration), so it is never before `started_at` and never after `end_at`
  (answers stop at the end time; a phone reopened days later still sends a valid attempt).
- `time_taken_seconds = min(submitted_at, end_at) − started_at`.

### 3.1 Ranked mock (F050, FR-4.8, D-060)
- Only papers listed in `content/ranked/ranked_sets.json` (copied to the backend by `scripts/sync_assets.py`; a demo
  paper or its twin is refused) are ranked. A paper and its language twin are one ranked mock: both are ranked, and
  the learner takes it once, in either language. A ranked paper is never a mock, practice or drill paper. List a paper
  before it is first imported: one already published has been served with its answers.
- If its key is corrected while it runs, it is graded on the new release (F052), and that release's paper is the one
  released with the result.
- course-service starts it (`POST /ranked/{note_code}/start`): `started_at` is the server's clock, `ends_at` =
  `started_at` + `duration_min`, `upload_by` = `ends_at` + `grace_hours` (24). Starting again before the hand-in returns
  the same attempt and times: the timer never restarts.
- The phone measures `offset` = server time − phone time when the answer arrives, stores the start and end on its own
  clock (server − offset) and runs the timer of §3 on them; a mock started earlier (another phone) keeps its time, one
  already past its end is handed in at once. The hand-in is sent with `submitted_at` = the phone's + offset.
- The phone never grades it (its answers are not on the phone). The result says it is marked on the server; the
  server's answer brings the mark, `on_time` and the paper with its answers, stored with the exam for review.
- The stored `submitted_at` is the phone's, kept between the start and the earliest of its receipt and `upload_by`.
  `on_time` = `submitted_at ≤ ends_at + 1 min` and received by `upload_by`. A late one is still graded, never ranked.
  Within the grace window `on_time` trusts the phone's hand-in time (Q-41).
- `mark`/`percent` are set as for a mock; it counts as a mock in progress and readiness.

## 4. Answer state
- Tap an option → it's chosen (saved at once). Tap the chosen option again → cleared (blank). "Clear my answer" (F094,
  shown once the question is answered) clears it too; a second clear leaves it blank, never chosen again.
- Flag is independent of the answer.
- An answer to a `held` question can be given (the student doesn't know it's held during a mock) but is never scored. The
  "Under review" badge is shown only in review.

## 5. Results and comparison
- Result screen data = the grading output + time taken + the previous attempt of the same `note_code` (any release).
- If the release changed since the previous attempt, show "Updated paper" next to the comparison.
- "New personal best" (F095, D-078): the mark is greater than every earlier attempt of the same `note_code` (any
  release), compared exactly, and every one of them has a mark (none still waiting). Not on a first attempt or a tie;
  a later attempt doesn't change it.
- The server result replaces the local one when it arrives; if `mark` differs, show the server value without alarm and
  log `grade_mismatch` (non-PII).

## 6. Readiness (estimate, 0–100)
Per target (course), from the student's own attempts:
- `A` = mean percent of the **last 3 mocks** in this course (0 if none).
- `C` = coverage: share of the course's non-held questions answered correctly at least once (0–100). Bonus-only
  questions (no answer key, Q-14) are left out of the denominator: they can never be answered right. Course-service
  reads them from the questions; the phone from the listing's `bonus_only_count`.
- `S` = consistency: `min(100, minutes studied in the last 7 days / 300 × 100)` (300 min/week = 100).
- `readiness = round(0.6·A + 0.3·C + 0.1·S)`.
- Precision (D-027): A is the exact mean of the mocks' stored percents; C enters as shown, i.e. rounded half-up to
  1 decimal first; S is exact from whole minutes. Python and Dart must do the same, or they can differ by 1 point.
- Show "—" (not 0) until the first mock is submitted. Always labelled "estimate".
- Weights live in `content/grading/rules.json` (`readiness`), with golden cases.

## 6a. Questions answered a day or a week (Progress's chart, F097, D-080)
Not a readiness input. Each submitted mock or drill in the course adds its answers (right or wrong; blank, held and
bonus-only never, as the subject tally counts them) to the **local date it was handed in** (a mock that runs past
midnight counts on the day it ended; a time after today counts today).
- Seven bars: the last 7 days (the local dates of today and the 6 days before, not the 7 × 24 hours of the minutes in
  §6), or the last 7 weeks of 7 days each, the newest ending today (no week start is assumed).
- The bars over all time add up to Course home's "Questions answered". Nothing is estimated: an empty day is 0.

## 7. Practice / drill selection
- Pool: non-held, non-bonus questions with an answer key from the target's downloaded sets matching the subject
  (bonus-only questions can never be answered right, Q-14).
- Order: never answered → previously wrong → previously right (random within each group, with a seeded RNG in tests).
- Show the correct answer and explanation right after each answer; record per-question outcomes for coverage and accuracy.
- Fix my mistakes (FR-6.2, F053, Q-28): the questions whose latest showing in any mode was wrong or blank (a mock
  shows its whole paper, a drill the questions it asked), held/bonus/keyless never; a session of up to 20, oldest
  first, runs as a drill, so a question answered right leaves the list.
- One paper practised without a timer (F093, from its details, D-076): the same pool from that paper only (non-held,
  non-bonus, with a key), every one of them in the paper's order, run as a drill (answer and explanation after each,
  stored and sent as drill answers). Not offered for a ranked paper (no answers on the phone) nor while that paper's
  timed mock is running.
- Quick quiz (F096, D-079): the same pool and order across every subject of the downloaded sets, 10 at most.
- Recommended subjects (F096): the weakest by FR-7.3's rule (at least 10 answers, lowest share right), only those the
  phone can drill; a tap starts a 10-question drill in that subject.
- Flash cards (FR-6.3, F054, Q-29): self-rated, never graded, saved or counted; drawn in the drill order from the chosen
  subject; rated only after the answer shows; "Again" returns a card to the back of the deck.

## 8. Golden cases (must include)
1. All right → mark = total, percent 100.
2. All wrong with 0.25 → mark = −0.25·total, percent clamped to 0.
3. All blank → 0.
4. Mixed with JU 0.2 negative marking.
5. One held question answered correctly → excluded from the mark and from `scored_total`.
6. A bonus question left blank → +1.
7. Every question held → `scored_total` 0, percent 0, no division error.
8. Per-subject breakdown sums to the total.
9. Readiness with no mocks → null; with 1, 2 and 3+ mocks.
10. Decimal output: 61.75 stays `"61.75"` in both engines.
11. Percent 12.25 rounds half-up to 12.3 (floats or banker's rounding give 12.2).
12. A question both held and bonus is held (not scored).
13. A bonus question answered wrongly gives +1 and is counted as wrong and as bonus.
14. A bonus question without an answer key, answered: +1, counted only as bonus (F078).
15. A bonus question without an answer key, left blank: +1, counted only as bonus; its subject's percent is 100.
16. A held bonus question without an answer key is held (not scored, not bonus).
17. A question accepting A, B and D (F104): B is right (+1), C is wrong (−negative marking), blank is 0; per subject the
    same. A bonus one counts the pick by the list too; a held one is held (not scored).
18. A five-option question with key E (F105): E is right, D wrong; in the same paper a four-option question is marked
    as usual. A choice of E on a four-option question is refused; E picked on a five-option question keyed B is wrong.
