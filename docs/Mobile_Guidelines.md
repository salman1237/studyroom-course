# Mobile Guidelines (Flutter)

**Read when:** writing any Flutter code. Also read Rules §C and §E.

## 1. Version and setup (build VM)
- Pin the Flutter SDK at F005: record `flutter --version` in DECISIONS.md and `apps/mobile/README.md`, and set
  `environment: flutter: "<exact version>"` in `pubspec.yaml` (CI reads it through `flutter-version-file`).
- Check the installed SDK's docs before using an API. Don't rely on remembered APIs: check package docs for the version
  in `pubspec.lock`.
- Android first (minSdk from the Flutter default of the pinned version; targetSdk = what Google Play currently requires,
  checked at release). iOS builds need a Mac (P1).
- App id: `app.campus365.admissionaid` (Android application id and namespace, Kotlin package, iOS bundle id; Q-10, F080,
  D-064). It can never change after the first store upload. Method channels: `admissionaid/boot_clock`, `admissionaid/links`.

## 2. Structure
```
lib/
  main.dart                    reads --dart-define, runs ProviderScope(App())
  app/ router.dart, routes.dart, theme/ (tokens.dart, theme.dart), app.dart
  core/
    api/course_api.dart        dio client for course-service (generated models or hand-written from openapi.json)
    api/campus365_api.dart     dio client for Campus365 (login, refresh, me, logout, leaderboard ONLY)
    auth/                      session controller, token storage, 401 refresh interceptor
    db/                        drift database + DAOs
    l10n/                      context.l10n extension, digit formatting
    widgets/                   RichQuestion, OptionTile, PressButton, EmptyState, ErrorState, DemoBadge
  domain/ grading.dart, timer.dart, readiness.dart (pure Dart)
  features/
    auth/ onboarding/ course_home/ papers/ exam/ result/ review/ practice/ progress/ leaderboard/ settings/
```

## 3. Routes (go_router)
| Path | Screen | Notes |
|---|---|---|
| `/welcome` | Three-step introduction (F091) | once per phone, before the target: before sign-in on a fresh install |
| `/signin` | Sign in + "Try the demo" | |
| `/signin/create`, `/signin/forgot`, `/signin/confirm` | Create an account; ask for a password reset email; ask for the confirmation email again | signed out only (F116, D-090) |
| `/target` | Choose university → unit → language; or, for a signed-in student, one that only the question bank has (F114): stored as `bank:<code>`, its tabs say it has no mocks | first run, and from Settings |
| `/` | Course home | requires session or demo |
| `/papers` | Past papers list: search, decade / Bookmarks chips, sort (F093) | |
| `/papers/:noteCode` | Paper details: facts, subjects, best and last mock, bookmark, Start, Practise (F093) | no bottom bar; from a Past papers row |
| `/papers/:noteCode/start` | Start sheet (rules) | from the details' Start, or Course home's next step |
| `/exam/:attemptId` | Exam | full screen; back asks "Leave exam? The timer keeps running." |
| `/exam/:attemptId/omr` | OMR sheet (answer sheet) | `?at=<index>` rings the question the exam shows (F094); pops with a question's index, or -1 for Submit exam (the exam asks first) |
| `/result/:attemptId` | Result | |
| `/review/:attemptId` | Review | `?filter=wrong&subject=physics`; `?question=<num>` opens at that question (F109) |
| `/practice` | Subject drill setup | `?subject=physics` (FR-7.3's Practise button) |
| `/practice/drill` | Subject drill, one question at a time (FR-4.7) | full screen; back asks "End this practice?" and keeps what was answered |
| `/practice/flashcards` | Flash cards, one card at a time (FR-6.3) | full screen; back asks "End flash cards?" (nothing is saved) |
| `/practice/bank` | The question bank: whose questions, then a subject (F112) | full screen, from Practice; signed in only (the demo is told so), needs the internet |
| `/practice/bank/setup` | How many, which language, verified only, chapter (F112) | `?subject=&university=`, both optional |
| `/practice/bank/run` | A practice from the bank, one question at a time (F112) | full screen; back asks; kept in memory; at its end handed in for XP (F130) |
| `/progress` | Progress | |
| `/universities` | Universities: the admission routine and every university (F076) | the fifth tab (Q-33); from course-service's public guide, or the copy stored on this phone |
| `/universities/:universityId` | A university's page in the guide (F076) | inside the Universities tab; every section with its sources and checked dates |
| `/leaderboard` | Admission Aid's leaderboard (F130) | full screen, opened from Progress and Profile; hidden in demo mode |
| `/profile` | Profile | full screen, opened from the avatar on Course home: admit card with the target and numbers, sync, leaderboard, links, sign out (D-086) |
| `/profile/about` | About | full screen, from Profile: version, sources, disclaimer, licences (F099, D-082) |
| `/settings` | Settings | full screen, opened from Profile's gear (D-042, D-045, D-082) |
| `/settings/password` | Change password | signed in only, from Settings (F117) |
| `/settings/delete-account` | Delete my account | signed in only, from Settings (F119) |
| `/settings/downloads` | Downloads | full screen, from Profile: stored papers, their size, delete; the target's papers not stored, Download (F063, D-051, D-082) |
Bottom navigation: **Home · Papers · Practice · Progress · Universities** (the fifth shown as "Unis" in English, F090). Exam, result and review hide the bottom bar.

- Every screen shown while signed in or in demo mode carries the Demo badge (FR-1.2): through `TabTitle` / `TabFrame` on a
  tab (also while it loads or fails), `PageTop` / `PageFrame` on a page over the tabs, `GuestBadge` where a screen has a
  head of its own (target, exam, answer sheet, result, drill, flash cards).
- Session and redirects: `core/auth/session.dart`, `app/router.dart` (D-028). The sign-in form commits autofill only on
  success. A session without a chosen target is sent to `/target` (`features/onboarding`, D-031); the router refreshes
  only when a target appears, disappears or is being read, never when one replaces another.
  A phone that hasn't seen the introduction (the `onboardingSeen` preference) goes to `/welcome` first, signed out
  or signed in without a target (F091); Skip and Get started both mark it seen.

## 4. State
- Riverpod v3: `Notifier` / `AsyncNotifier`; repositories exposed as providers; override them in tests.
- `ExamController` owns one running exam; it writes every change to drift before updating the UI state.
- No global mutable singletons.

## 5. Design system
**Redesign 3.0, the OMR answer sheet** (D-086, F109; prototype with every screen:
https://claude.ai/artifact/RGahfxroMHGczbeFzmXr8h). It replaces the Campus365 web look (D-045) and Redesign 2.0 (D-073).
- The idea: what the exam hall uses. Big numbers, short names and subject pictures are **written in filled bubbles**
  (`core/bubbles`: `BubbleField`, `writeBubbles`, `BubblePictures`, `BubbleWall`). Bubbles are decoration:
  the same thing always stands in words, or in `semanticLabel`.
- Colours, each with one job: the **sheet** (`SheetColors.hero`) is the one loud ground of a page, in the colour the
  student chose (`SheetColor`: pencil, rose, mint, sky, coral; Settings); the **pen** (`SheetColors.pen`) is the main
  action and what is chosen; a **subject** has its own (`SubjectLook.of(id)`, always with its name); a paper or a
  university has a **cover** (`SheetPalette.cover`). Green, red and amber mean right, wrong and flagged or under review,
  nothing else. At night the sheet is dark and its colour is in the bubbles.
- Flat: white paper, quiet panels (`BrandColors.card`), no gradients, no shadows but the bottom bar's, no borders on
  cards. Tokens in `app/theme/tokens.dart` and `sheet.dart`; the theme for a sheet is `themeFor(brightness, sheet)`.
- Fonts, bundled with their OFL licences (`main.dart` registers them for the licence page), never fetched at run time:
  **Baloo Da 2** for titles, numbers and buttons, **Hind Siliguri** for reading, both scripts. No word under 13.
  Questions and options are read in normal weight, so maths never turns bold.
- Icons: `AppIcons` (Lucide) only, never `Icons.*`.
- Pages: a tab opens with `TabTitle` on its sheet; a page over the tabs has `PageTop` (back, title, Demo badge) or
  `PageFrame`; a page whose head is the sheet sits in `SheetPage` (the strip behind the status bar keeps the colour).
  An empty, offline or failed page is a `BubbleMessage`, a tab's inside `TabFrame`. What went wrong with an action stands
  in view beside its button, never below the fold. The main action stands in a `FootBar`.
- Choices open from below: `showModalBottomSheet(useRootNavigator: true, isScrollControlled: true)`; anything that can't be
  taken back asks with `askBefore` (`AskSheet`: the words scroll, the buttons stay in reach). No `AlertDialog`.
- Shared widgets in `core/widgets`: `SheetHero`, `AppCard`, `PillButton` (56 dp; primary, ink on the sheet, danger,
  secondary), `OptionBubble`, `ChoiceRow`, `CountChoice`, `SegmentedChoice`, `FilterPill`, `SwitchRow`, `NavRow`,
  `FigureRow`, `StatusChip`, `FillBar`, `StepBubbles`, `RoundIconButton`, `IconLine`. The bottom bar is `AppNavBar`: five
  bubbles, the open tab's filled with the pen; TalkBack hears "Tab n of 5" and the full name of a short label.
- Semantics: a label of its own needs `container: true`, else it is pooled with the words beside it. A tap target is
  at least 48 dp; where one can't be (the answer calendar's days) the whole thing is one adjustable control.
- Motion: every movement takes its duration from `AppMotion.of(context, …)`, zero under Reduce Motion. A bubble field
  fills in once; nothing repeats forever (a battery cost, and it would keep tests from settling).
- Contrast: `test/app/theme_test.dart` checks every text colour on the ground it is used on, for both themes, the five
  sheets, the covers and the subjects (NFR-A3); add a pair there with a new colour or ground.
- Answer states (Rule E5, never colour alone): right = green, check, "Right"; wrong = red, cross, "Wrong"; blank = an empty
  ring, "Blank"; held or not scored = amber, info, its words.
- Bangla option letters ক খ গ ঘ (ঙ) for Bangla sets; A B C D (E) for English sets. The app says "তুমি" in every string.
- Large text: words wrap and rows stack; nothing that matters is shrunk or cut. Tests draw a glyph 1 em wide, so a test of
  what fits loads the real fonts first (`test/helpers/real_fonts.dart`).

## 6. RichQuestion (stems, options, explanations)
- Input: the bundle's cleaned HTML subset with `<tex>` maths (Content_Pipeline §3).
- Render text runs and `<tex>` with `flutter_math_fork` (inline and display). Inline formulas break at relations and
  operators like text (`texBreak`). A part wider than the line is first shrunk to fit, never below its size at text
  scale 1.0; what still doesn't fit scrolls sideways, with the hidden side faded under a chevron. Display maths
  and wide tables scroll sideways too, but without the fade and chevron yet (none occur in the demo sets; logged
  in PROGRESS "Noticed"). Inline content never clips without showing there is more.
- Never put a RichQuestion with maths inside `IntrinsicWidth`/`IntrinsicHeight` (an `AlertDialog`'s content uses
  `IntrinsicWidth`): flutter_math_fork has no dry layout and throws there.
  Inside text, maths and sub/superscripts are drawn at scale 1: Flutter scales a WidgetSpan's child by the text scale.
- `latex_ok: false` fields (`<mathml>`): never drop the formula. Show it as readable text (tokens as written, real
  sub/superscripts, `(a)/(b)`, `√(…)`, an over-script such as the Δ on a reaction arrow as a superscript) plus a small
  "Formula shown in simplified form" note, and record a non-PII `math_fallback{question_id}` event (`onMathFallback`).
  **Never** a web view inside lists.
- `svg`: render with `flutter_svg` on a white backing (the source draws in fixed dark colours), max height 240 dp, tap
  to zoom. flutter_svg draws no `<marker>`: `core/content/svg_markers.dart` places each marker as a plain `<g>` first;
  a marker it can't place (an arc, an unknown id) shows "Part of this diagram may not be shown." under the diagram.
- An image (data URIs only, whitespace in the base64 allowed) or an SVG that can't be drawn shows "A figure in this
  question can't be shown.", never an empty space.
- Test with golden fixtures from `content/bundles/` covering Bangla, English, maths, tables and SVG.

## 7. Testing
- Widget tests per screen in **EN and BN**, with key states: loading, empty, error, offline, data.
- Text scale 2.0 on a 360×690 surface for: exam, OMR, result, review, course home.
- `domain/` unit tests with a fake clock; grading reads `assets/grading/golden_cases.json` (synced copy).
- `integration_test/exam_flow_test.dart`: demo mode → start a demo set → answer → kill/restore state → submit → result → review.
- Mock Campus365 and course-service with fakes; never call real servers in tests.
- Every mobile feature is also installed and checked on the connected physical phone before `feature.py verify`
  (`docs/Testing_Standards.md` §9).

## 8. Build flavours (phase D)
- `--dart-define=DEMO_MODE=true` shows "Try the demo" and the Demo badge.
- `--dart-define=COURSE_API_BASE=http://10.0.2.2:8100` for the Android emulator against local course-service.
- `--dart-define=COURSE_API_BASE=http://localhost:8100` on a **physical phone**, after `adb -s <id> reverse tcp:8100 tcp:8100`
  (`docs/Testing_Standards.md` §9).
- `--dart-define=C365_API_BASE=https://api.campus365.app` (the default).
- `--dart-define=C365_ROOM_ID=<invite code>,<id>`: the StudyRoom whoever signs in joins, by either (F128, F132, F136); empty: none.
- `--dart-define=COURSE_API_BASE=https://api-studyroom.salmandev.io`: the deployed course-service (D-066); a phone
  reaches it directly, no tunnel needed.
- Demo APK: `flutter build apk --release --dart-define=DEMO_MODE=true ...`. Release signing (F066, D-067): with an
  upload key configured the release build is signed with it, otherwise with the debug key (the demo APK; Google Play
  refuses it). Configure the key in one place: `android/key.properties` (gitignored, like every `*.jks`; when it
  exists it is the only source): `storeFile=<absolute path outside the repo>` (a relative path is resolved against
  `android/`), `storePassword=`, `keyAlias=`, `keyPassword=`; otherwise, in CI, the environment variables
  `ANDROID_KEYSTORE_PATH`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` (empty counts
  as unset). A key that is configured but incomplete, or a store file that doesn't exist, fails the build with the
  missing names. Check the signer with `apksigner verify --print-certs <apk>`. The key and its passwords never enter
  git, logs or the transcript.
- CI (`.github/workflows/release-apk.yml`, D-043): every push builds that APK; a push to the default branch replaces
  the repo's `latest` release with it (`admission-aid-<sha>.apk`), other branches keep it as a run artifact when the
  account's Actions storage allows (best effort). The release also holds the store build as an app bundle
  (`admission-aid-<sha>.aab`, D-094): no demo entry, version code = the workflow's run number, debug-signed, so Google
  Play refuses it until it is signed with the upload key. The
  defines come from repository variables `DEMO_MODE`, `C365_API_BASE`, `COURSE_API_BASE` (defaults: demo, the main server,
  `https://api-studyroom.salmandev.io`, the deployed course-service, D-066).
