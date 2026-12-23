# StudyRoom Admission Course — Flutter app

Android first (iOS in P1). Guidelines: `docs/Mobile_Guidelines.md`, rules: `docs/Rules.md` §C and §E.

## SDK (pinned, DECISIONS D-017)
- **Flutter 3.50.3** (stable, framework 493b58a7f9, Dart 3.14.3). Pinned in `pubspec.yaml` `environment.flutter`;
  CI reads it through `subosito/flutter-action` `flutter-version-file`.
- Material is imported from `package:material_ui/material_ui.dart` (`package:flutter/material.dart` is deprecated in
  this version). Never import `flutter/material.dart` or `flutter/cupertino.dart`.

## Run and check
```bash
flutter pub get                    # also runs gen-l10n (lib/l10n/generated, git-ignored)
flutter analyze && dart format --output=none --set-exit-if-changed lib test && flutter test
flutter run --dart-define=DEMO_MODE=true
```
Build-time config (`--dart-define`): `COURSE_API_BASE`, `C365_API_BASE`, `DEMO_MODE`.

## Strings
Every user-facing string lives in `lib/l10n/app_en.arb` **and** `app_bn.arb` (`python scripts/check_l10n.py`).
Bangla drafted by an agent is listed in PROGRESS.md "BN to review".

## On the physical phone (every mobile feature)
`docs/Testing_Standards.md` §9: install the debug APK on the connected phone, run `integration_test` there, and check the
feature by hand in EN and BN before `python scripts/feature.py verify <ID>`.
