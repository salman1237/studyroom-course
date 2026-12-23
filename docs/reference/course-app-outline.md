> Background only. Written before this harness; where it disagrees with docs/, docs/ wins.

# StudyRoom Admission Course: Flutter App Outline

**Product:** an admission course inside Campus365 StudyRoom, as a Flutter mobile app (Android first, then iOS)
**For:** Bangladeshi students preparing for university admission tests
**Content source:** the Campus365 question bank at https://publications.campus365.pro/
**Written:** 23 Dec 2026
**Related:** earlier review notes of the live web Study Room and of the `campus365-studyroom` prototype (kept outside this repo).

---

## 1. Goal

Turn the verified past-paper question bank into a guided admission course on the phone. A student picks a target such as **DU Unit-A** or **JU Unit-D** and gets four things:

1. Every past paper for that unit, as a **real-exam mock** with the right timing, negative marking and OMR sheet.
2. **Subject and topic drills** drawn from the same questions.
3. **Explanations** for every answer, in Bangla or English.
4. **Progress tracking** that shows what to study next.

The course lives inside StudyRoom, so it shares the same Campus365 account, XP and leaderboards as the web Study Room.

## 2. What the question bank provides

Read from the site on 23 Dec 2026.

| Item | What's there |
|---|---|
| Question sets | **91 listed** (88 published, 3 upcoming), covering 2015-16 to 2026-27 |
| Universities and units | **DU:** Unit-A, B, C, D, FA, IBA · **JU:** Unit-A, D, H (with several printed sets per year, e.g. Set-I, Set-N) |
| Planned next | BUET, CUET-KUET-RUET cluster, Medical (DGME), Agriculture cluster, GST cluster, CU, RU (0% done) |
| Questions | About **7,844** audited MCQs, with 38–180 per set |
| Languages | Bangla and English. DU Unit-A has **twin** Bangla and English versions of the same paper |
| Formats per set | Online exam (one offline HTML page), PDF, Interactive OMR PDF, GitHub and Drive copies, and QA / Truth / L0 audit reports |
| Quality checks | A 6-layer check: wording faithful to the original paper (Layer 0) and answer truth (Layers 1–5). Average QA score is 97.89/100 |
| Corrections | A public corrections page. **7 corrected** questions and **222 answers under review**. Questions under review are not scored |
| Reference books | 92 textbooks (NCTB 25, BOU HSC 39, OpenStax 28), 41,834 pages, indexed for full-text search |
| Data feed | `data/dashboard_data.json` lists every set: id, university, unit, year, language, subjects, counts, status, file links and audit scores |

### 2.1 How a question is stored (from the online exam page)

Each set's exam page embeds one `EXAM` object:

```jsonc
{
  "note_code": "DU_A_2026-27_BN",        // set id
  "release_version": "v1 (14 Dec 2026)",  // changes when answers are corrected
  "university_en": "University of Dhaka", "university_bn": "ঢাকা বিশ্ববিদ্যালয়",
  "unit_display_en": "...", "unit_display_bn": "...",
  "academic_year_en": "2026–27", "academic_year_bn": "২০২৬–২৭",
  "duration_min": 90,
  "negative_marking": 0.25,               // DU 0.25, JU 0.2, RU 0.2
  "language_primary": "bn",
  "source_en": "...", "source_bn": "...",
  "subjects": ["পদার্থবিজ্ঞান (Physics)", "..."],
  "questions": [
    {
      "num": 1,
      "id": "dua202627_1_01",
      "subject": "পদার্থবিজ্ঞান (Physics)",
      "q_html": "<question as HTML, may contain MathML>",
      "svg": "<optional diagram>",
      "options": { "A": "<html>", "B": "<html>", "C": "<html>", "D": "<html>" },
      "answer": "B",
      "explanation": "<HTML with MathML>",
      "held": false,                      // true = under review, not scored
      "bonus_reason": "<optional>"        // bonus question: everyone gets the mark
    }
  ]
}
```

### 2.2 Gaps to fix before the app can use it

| Gap | Why it matters | Fix |
|---|---|---|
| **Maths is MathML inside HTML.** About 28 of 90 questions in DU Unit-A 2026-27 use it, and explanations do too | Flutter can't display MathML natively. Showing HTML through web views in a long list is slow on low-cost phones | Convert MathML to LaTeX when exporting, and display it with `flutter_math_fork`. Use a web view only as a fallback for rare cases |
| **Subject names aren't consistent.** "উচ্চতর গণিত (Mathematics)", "Higher Mathematics", "GK", "সাধারণ জ্ঞান (General Knowledge)" and others all appear | Subject drills and per-subject progress need one fixed list of subjects | Add a `subject_id` list (physics, chemistry, math, biology, bangla, english, gk, ict, accounting…) with Bangla and English labels |
| **There are no chapter or topic tags.** Each question has only a subject | Topic drills and "weakest topic" advice need topics | Tag each question with an NCTB chapter, using the indexed textbooks plus AI, then have a teacher check the tags |
| **Questions are only inside each set's HTML page** | The app needs clean data it can fetch and update | Publish one JSON bundle per set, plus a manifest (see §4) |
| **"Keys %" isn't explained** (most sets show 82–98%) | A student-facing trust badge needs a clear meaning | Define it, or keep it internal |
| **Counts don't agree:** the summary says 88/102 while the list shows 91 sets | Course totals shown to students must be right | Use one source of truth (the manifest) |

## 3. Course structure

```
Course (one per target)              e.g. "DU Unit-A (Science) 2027"
├── Past papers                      every year, in Bangla and English, as full mocks
├── Subject drills                   Physics · Chemistry · Math · Biology · Bangla · English
│   └── Topic drills                 after topic tagging (phase 2)
├── Mock tests                       real past paper · mixed paper · timed sections
├── Fix my mistakes                  wrong and skipped questions, drawn from every mode
├── Flash cards                      made from question + answer + explanation
├── Doubts                           per question; CampusMate explains (server-side AI)
└── Progress                         readiness score, subject accuracy, time, streak
```

**Targets at launch** (content already published):

| Target | Sets | Language |
|---|---|---|
| DU Unit-A (Science) | 23 | Bangla and English |
| DU Unit-B (Humanities) | 11 | Bangla |
| DU Unit-C (Business) | 12 | Bangla |
| DU Unit-D | 7 | Bangla |
| DU Unit-FA (Fine Arts) | 3 | Bangla |
| DU Unit-IBA | 4 | English |
| JU Unit-A / D / H | 13 / 11 / 4 | Bangla |

Units with few sets (FA, IBA, JU-H) can launch as "Past papers only" until there are more.

## 4. Content pipeline (publications → app)

```
publication-house (MySQL + GitHub)
   └─ exporter (new)
        ├─ reads the EXAM data for each published set
        ├─ converts MathML to LaTeX and cleans the HTML into a small, safe subset
        ├─ maps subjects to subject_id (and later topic_id)
        ├─ writes  sets/<note_code>@<release>.json   (one bundle per set)
        └─ writes  manifest.json                     (every set + release + hash)
   └─ CDN / Campus365 API
        └─ app checks manifest.json → downloads only changed bundles → saves them offline
```

- **Versioning:** a set's `release_version` changes when an answer is corrected. The app re-downloads that set, **re-marks past attempts** on the affected questions, and shows the student a note: "An answer in DU Unit-A 2021-22 was corrected."
- **Questions under review (`held`):** shown with a "Under review" badge and **never scored**, the same as the offline exam today.
- **Bonus questions:** everyone gets the mark, with the reason shown.
- **Bangla and English twins:** link them with a `twin_id`, so a student can switch language in the middle of a paper.
- **Rights:** answers and explanations stay server-side until a set is opened. Free and paid access is decided by the server, not by the bundle.

## 5. Exam engine rules

| Rule | Value |
|---|---|
| Duration | `duration_min` from each set (e.g. 90 min for DU Unit-A) |
| Mark per question | 1 |
| Negative marking | From each set: DU 0.25, JU 0.2. Never hard-code it |
| Blank | 0 |
| Held question | Not scored, and removed from the total |
| Bonus question | Full mark for everyone |
| Percent | mark ÷ scored total, never below 0 |
| Clock | Save the end time, so leaving the app doesn't stop it. Submit automatically when time runs out |
| Resume | Answers save on every tap, so an exam interrupted by a crash or a call can continue |
| OMR sheet | A numbered grid showing answered, flagged and blank. Tapping the chosen answer again clears it (as in today's exam) |
| Instant explanation mode | An optional practice mode that shows the explanation right after each answer |
| Result | Mark, right / wrong / blank, a per-subject breakdown, time per subject, comparison with the last attempt, and a review of every answer |

All rule numbers go in `lib/domain/rules.dart` with tests, as in the existing starter.

## 6. Screens

| # | Screen | Main action |
|---|---|---|
| 1 | Welcome and sign-in (Campus365 account, plus guest mode) | Continue |
| 2 | Choose your target (university, unit, language) | Start course |
| 3 | **Course home**: readiness ring, today's plan, continue where you left off | Continue |
| 4 | Past papers list (year, set, language, best score, a "corrected" badge) | Start mock |
| 5 | Exam (question, options, timer, OMR button, flag, language switch) | Answer |
| 6 | OMR sheet (grid, jump to a question) | Submit |
| 7 | Result (score, subject bars, comparison) | Review answers |
| 8 | Answer review (correct, your answer, explanation, "Ask CampusMate", report) | Next |
| 9 | Subject drill setup (subject, count, difficulty, include mistakes) | Start |
| 10 | Practice question (instant answer and reason, streak counter) | Next |
| 11 | Fix my mistakes | Practise |
| 12 | Flash cards (flip; swipe for known / again; buttons do the same) | Flip |
| 13 | Doubts for a question (post, reply, CampusMate answer labelled as AI) | Post |
| 14 | Progress (readiness, accuracy by subject, minutes, streak, mock history) | Practise weakest |
| 15 | StudyRoom leaderboard (weekly / monthly / all time, nicknames) | — |
| 16 | Downloads (offline sets, storage used) | Download |
| 17 | Settings (language, theme, text size, reminders, delete account) | — |

**Navigation:** four tabs, namely **Home · Papers · Practice · Progress**. Exam and practice screens fill the whole screen.

## 7. Progress, XP and leaderboard

- **Readiness score per target:** a weighted mix of accuracy in recent mocks, coverage (the share of the unit's questions answered correctly at least once) and consistency (streak and minutes).
- **Weakest subject or topic:** named only after at least 10 answers in it.
- **XP must match the web Study Room.** It currently gives +5 for an MCQ score of 70% or more, +5 for flash cards of 70% or more, +10 for a mock of 70% or more and +3 for adding material. The `campus365-studyroom` starter uses different numbers (10 per correct answer). **Choose one set of rules** and have the server award XP.
- **Weekly leaderboard:** filter by the real date window. The live web board currently shows the same XP for weekly and all time; that bug shouldn't carry over.
- Every action is saved as an event with an id made on the phone, so it's safe to send again when the phone comes back online.

## 8. Flutter architecture

**Base:** reuse the `campus365-studyroom` starter's choices: Flutter 3.50 / Dart 3.14, `material_ui`, Riverpod 3 (`Notifier` / `AsyncNotifier`), `go_router`, and the fonts Baloo Da 2 and Hind Siliguri. The 3D room and the map are optional for this course and can come later.

```
app/lib/
  main.dart, app.dart            start, routes, 4-tab shell
  theme/                         tokens, text styles (Bangla-safe)
  domain/
    rules.dart                   marking, XP, streak, readiness
    grading.dart                 MockResult with held/bonus handling, re-marking
  data/
    models/                      Course, ExamSet, Question, Option, Attempt, Answer, Event
    content_repository.dart      manifest + set bundles (server / offline cache)
    progress_repository.dart     attempts, events, streak (drift)
    db/                          drift tables + migrations
  state/                         providers per feature
  features/
    onboarding/  course/  papers/  exam/  review/
    practice/    mistakes/  cards/  doubts/  progress/
    leaderboard/ downloads/ settings/
  widgets/
    rich_question.dart           HTML subset + LaTeX display
    omr_grid.dart  timer_chip.dart  press_button.dart
```

**Packages** (ask before adding any; check each package's current docs):

| Need | Package |
|---|---|
| Saving offline | `drift` |
| Maths display | `flutter_math_fork` |
| Limited HTML (bold, sub/sup, tables) | `flutter_widget_from_html_core`, or a small custom renderer |
| Network | `dio` |
| Tokens | `flutter_secure_storage` |
| Reminders | `flutter_local_notifications` |
| Diagrams (`svg`) | `flutter_svg` (already in the starter) |
| Crash reports without personal data | `sentry_flutter` or Firebase Crashlytics |

**Offline first:** a downloaded set works with no internet. Attempts and events wait in a queue and sync later. Points and leaderboard places are decided by the server.

## 9. Server API (a proposal; confirm with the Campus365 backend team)

| Need | Request |
|---|---|
| Sign in / refresh / sign out | The existing Campus365 auth |
| Course catalogue | `GET /studyroom/courses` |
| Content manifest | `GET /studyroom/content/manifest` |
| One set bundle | `GET /studyroom/content/sets/{note_code}?release=` |
| Enrolment / access | `POST /studyroom/courses/{id}/enroll` |
| Send events | `POST /studyroom/events` (repeat-safe by event id) |
| Progress | `GET /studyroom/me/progress?course=` |
| Leaderboard | `GET /studyroom/leaderboard?period=weekly|monthly|all` |
| Doubts | `/studyroom/questions/{id}/doubts` |
| Report a question | `POST /studyroom/questions/{id}/report` → feeds the corrections page |
| CampusMate (streamed) | `POST /studyroom/campusmate` (the AI key stays on the server) |
| Delete account | `DELETE /studyroom/me` |

## 10. Design and accessibility

- **Bangla first:** every label in Bangla and English. Show numbers in the student's chosen script (২০২৬ or 2026).
- **Text size:** works at 1.3× text on a 360-wide phone with no overflow. Maths must wrap or scroll sideways, not get cut off.
- **Tap targets:** at least 44×44. Option buttons are large and well spaced.
- **Answers:** correct and wrong are shown by **colour, an icon and words**, never by colour alone.
- **Reduced motion:** respect the phone's setting. Confetti only for a personal best.
- **Dark mode** and a calm palette (see the `tokens.dart` colours in the starter).

## 11. Rights, trust and safety

- **Sources:** set records say questions come from photos of the original papers posted by third-party sites. Get legal advice on republishing past admission papers and on using university names. Say clearly that Campus365 is **not affiliated** with DU, JU or any other university.
- **Reference books:** NCTB and BOU books have their own terms, while OpenStax is CC-BY. Link to chapters; don't embed pages.
- **Trust:** show "Checked by Campus365" with the release number, a link to corrections, and a **Report this question** button on every question.
- **Students under 18:** nicknames only on leaderboards and in doubts, report and block on everything user-generated, and AI answers always labelled.
- Account deletion inside the app and on the web, as Google Play requires.

## 12. Release plan

| Phase | Scope | Done when |
|---|---|---|
| **0. Content export** | Exporter, MathML→LaTeX, subject list, manifest, bundles for every published set | All 88 sets load in a test app; maths displays correctly on a low-cost Android phone |
| **1. MVP** | Sign-in, choose target, past papers as full mocks, OMR, result and review, offline downloads, basic progress | 10–20 real students finish a full DU Unit-A mock on their own phones |
| **2. Practice** | Subject drills, Fix my mistakes, flash cards, streak and XP synced with the web Study Room | XP and leaderboard match the web Study Room |
| **3. Topics and AI** | Topic tagging, weakest-topic advice, CampusMate explanations, doubts | Every question has a teacher-checked topic tag |
| **4. More targets** | BUET, the engineering cluster, Medical, the Agriculture and GST clusters, CU, RU as they're published | Each new target has at least 5 years of papers |
| **5. Launch** | Paid access (if chosen), reminders, Play Store listing, privacy policy | The release build opens in under 3 s on a 3 GB phone |

## 13. Decisions needed from you

| Question | Suggested default |
|---|---|
| Free, paid, or free past papers plus paid drills and analytics? | Free past papers; paid course features (the "Premium Room" toggle already exists on the web) |
| A separate app, or a tab in the main Campus365 app? | One "StudyRoom" app using the Campus365 account |
| Use the existing `campus365-studyroom` starter, or start a new repo? | Reuse the starter; leave the map and 3D room for later |
| One XP system for web and mobile? | Yes, with the server deciding XP |
| Who tags topics and checks disputed answers? | One named teacher per subject |
| Who runs the exporter and owns `manifest.json`? | The publication-house pipeline, on each publish |
| Which targets at launch? | DU Unit-A (Bangla and English) first, then DU B/C/D and JU A/D |
