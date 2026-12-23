---
name: new-flutter-screen
description: Add a Flutter screen or feature in apps/mobile the project's way - feature folders, Riverpod, go_router, EN+BN strings, RichQuestion for content, offline states, tests. Use for any new mobile screen.
---

# New Flutter screen

Read first: `docs/Mobile_Guidelines.md`, `docs/Rules.md` §C and §E. Exam/result/review screens: also
`docs/Exam_Engine_Spec.md`.

1. Location: `lib/features/<feature>/{data,domain,presentation}/`. Pure logic goes in `domain/` (no Flutter imports).
2. **Test first:**
   - `test/features/<feature>/..._test.dart`: widget tests in **EN and BN**; states: loading, empty, error, offline, data.
   - Text scale 2.0 on a 360×690 surface for exam, OMR, result, review and course home.
   - Domain unit tests with a fake clock for anything time-based.
   - Fake repositories via provider overrides. Never call real course-service or Campus365.
3. **Strings:** add keys to `lib/l10n/app_en.arb` **and** `app_bn.arb`, run `flutter gen-l10n`, then
   `python scripts/check_l10n.py`. List any Bangla you drafted in PROGRESS.md "BN to review".
4. **State:** Riverpod `Notifier`/`AsyncNotifier`; repositories injected through providers.
5. **Route:** add it to `app/router.dart` (path table in Mobile_Guidelines §3).
6. **UI:** theme tokens and `core/widgets` only; question content only through `RichQuestion`; tap targets ≥ 48 dp;
   `Semantics` labels; correct/wrong with colour + icon + words.
7. **Privacy:** no `print`, nothing private in SharedPreferences, no token in logs.
8. Run: `cd apps/mobile && flutter analyze && dart format --set-exit-if-changed lib test && flutter test test/features/<feature>`
