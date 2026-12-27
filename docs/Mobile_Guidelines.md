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
| `/target` | Choose university → unit → language | first run, and from Settings |
| `/` | Course home | requires session or demo |
| `/papers` | Past papers list: search, decade / Bookmarks chips, sort (F093) | |
| `/papers/:noteCode` | Paper details: facts, subjects, best and last mock, bookmark, Start, Practise (F093) | no bottom bar; from a Past papers row |
| `/papers/:noteCode/start` | Start sheet (rules) | from the details' Start, or Course home's next step |
| `/exam/:attemptId` | Exam | full screen; back asks "Leave exam? The timer keeps running." |
| `/exam/:attemptId/omr` | OMR sheet (answer sheet) | `?at=<index>` rings the question the exam shows (F094); pops with a question's index, or -1 for Submit exam (the exam asks first) |
| `/result/:attemptId` | Result | |
| `/review/:attemptId` | Review | `?filter=wrong&subject=physics` |
| `/practice` | Subject drill setup | `?subject=physics` (FR-7.3's Practise button) |
| `/practice/drill` | Subject drill, one question at a time (FR-4.7) | full screen; back asks "End this practice?" and keeps what was answered |
| `/practice/flashcards` | Flash cards, one card at a time (FR-6.3) | full screen; back asks "End flash cards?" (nothing is saved) |
| `/progress` | Progress | |
| `/universities` | Universities: the admission routine and every university (F076) | the fifth tab (Q-33); from course-service's public guide, or the copy stored on this phone |
| `/universities/:universityId` | A university's page in the guide (F076) | inside the Universities tab; every section with its sources and checked dates |
| `/leaderboard` | Campus365 Study Room leaderboard | full screen, opened from Progress and the Leaderboard tile on Course home (D-045); hidden in demo mode |
| `/profile` | Profile | full screen, opened from the avatar on Course home: name, target, numbers, sync, links, sign out (F099, D-082) |
| `/profile/about` | About | full screen, from Profile: version, sources, disclaimer, licences (F099, D-082) |
| `/settings` | Settings | full screen, opened from Profile's gear (D-042, D-045, D-082) |
| `/settings/downloads` | Downloads | full screen, from Profile: stored papers, their size, delete; the target's papers not stored, Download (F063, D-051, D-082) |
Bottom navigation: **Home · Papers · Practice · Progress · Universities** (the fifth shown as "Unis" in English, F090). Exam, result and review hide the bottom bar.

- Every screen shown while signed in or in demo mode uses `core/widgets/app_top_bar.dart` (`AppTopBar`), which carries
  the Demo badge (FR-1.2). Exam/result/review screens too.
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
The Campus365 web's look (D-045; design canvas https://claude.ai/artifact/R9qZKu2BQcJdPoZx3ZKoFL), refreshed by
Redesign 2.0 (D-073, F090-F100; canvas https://claude.ai/artifact/JuqegH6P7uhPcXeuykmSSx).
- Tokens in `app/theme/tokens.dart`: colours light/dark (`AppPalette`, `BrandColors`, `AnswerColors`), spacing
  4/8/12/16/24/32, radius 12/16/20 (cards)/24/26 (bar)/pill, durations 150 (taps) / 200 / 280 (enter) / 300 /
  360 (icon lift) / 420 (bar pill) / 600 (fill and count-up) / 640 (flashcard flip) / 1000 ms (a ring filling),
  curves `AppCurves.standard|spring|enter`.
- Brand: indigo #4F46E5 -> violet #7C3AED -> fuchsia. Behind white text use `heroGradient` (ends on #C026D3,
  every stop 4.5:1 with white); `accentGradient` (ends on #D946EF) only behind icons;
  `BrandColors.navPill` (indigo to violet) behind the bar's white labels. Cool grey ground #F5F7FB,
  white cards with a #E5E7EB hairline; dark: ground #080C16, cards #0C1322.
- Fonts: Plus Jakarta Sans (Latin, 800 headlines with negative letter-spacing) with Hind Siliguri as the fallback
  family for Bangla, both bundled in `assets/fonts/` with their OFL licences (registered for Flutter's licence page
  in `main.dart`; Settings gets a link to that page in F071); never fetched at run time. Body text has line height 1.5.
- Shared widgets in `core/widgets`: `GradientHero`, `AppCard`, `PillButton` (52 dp, presses in, spinner while
  loading), `StatusChip` (icon + words on an opaque 6% tint, so it reads the same on a card or the ground);
  from F090 `StatTile` (value + label, one TalkBack line, each on one line shrinking to fit), `SegmentedChoice`
  (2-4 options, a radio group to TalkBack, labels shrink to fit; stacked when a label would shrink below its size at
  text scale 1.0; `compact:` smaller labels for four short tabs, F098) and `SwitchRow` (one toggled TalkBack node).
  The bottom bar is `app/nav_bar.dart` (`AppNavBar`): five equal-height tabs; a pill as tall as the tab holds the
  selected icon and label in white, which turn white only once the pill has nearly arrived; TalkBack hears
  "Tab n of 5" and the full name for a short label ("Unis" → "Universities").
- Motion: every movement takes its duration from `AppMotion.of(context, …)`, which is zero under Reduce Motion
  (the tap ripple is feedback, not movement, and stays).
  No animation repeats forever (a battery cost, and it would keep tests from settling).
- Contrast: `test/app/theme_test.dart` checks every text colour on the surface it is used on, tints and overlays
  included (NFR-A3); add a pair there when a new colour, tint or overlay is used behind or as text.
- Answer states: correct = green + check icon + "Correct"; wrong = red + cross icon + "Wrong"; blank = grey + dash +
  "Not answered"; held = amber + info icon + "Under review, not scored".
- Bangla option letters ক খ গ ঘ for Bangla sets; A B C D for English sets.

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
- `--dart-define=C365_API_BASE=https://betapi.campus365.app`.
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
  account's Actions storage allows (best effort). The
  defines come from repository variables `DEMO_MODE`, `C365_API_BASE`, `COURSE_API_BASE` (defaults: demo, beta,
  `https://api-studyroom.salmandev.io`, the deployed course-service, D-066).
