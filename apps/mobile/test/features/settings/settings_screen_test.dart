// F044 Settings (FR-9.1): language EN/BN at once without a restart and kept, theme light/dark/system, the target and
// "Change target" (back to Settings after a choice), sign out / leave the demo, About (version, disclaimer, sources);
// Bangla, and text scale 2.0 on a 360×690 phone.
import 'dart:ui' show AccessibilityFeatures, SemanticsAction;

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/semantics.dart' show LocaleStringAttribute, SemanticsNode;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/app_info.dart';
import 'package:studyroom_course/core/auth/session.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/widgets/app_card.dart';
import 'package:studyroom_course/core/l10n/digits.dart';
import 'package:studyroom_course/features/auth/presentation/sign_in_screen.dart';
import 'package:studyroom_course/features/onboarding/presentation/target_screen.dart';
import 'package:studyroom_course/features/settings/presentation/settings_screen.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/auth_fakes.dart';

/// The phone's database refuses to save a preference (e.g. a full disk); everything else works.
class _UnwritableDatabase extends AppDatabase {
  _UnwritableDatabase() : super(NativeDatabase.memory());

  @override
  Future<void> setPreference(Preference key, String value) async => throw Exception('disk full');
}

void main() {
  late AppDatabase db;
  late MemoryTargetStore target;

  setUp(() {
    db = memoryDatabase();
    target = MemoryTargetStore('DU-A-bn');
  });

  Future<void> open(
    WidgetTester tester, {
    Locale? locale,
    String? token = 'test-token',
    double textScale = 1,
    List<Override> overrides = const [],
    bool demo = false,
  }) async {
    await pumpApp(
      tester,
      locale: locale,
      token: token,
      textScale: textScale,
      database: db,
      target: target,
      overrides: overrides,
    );
    if (demo) {
      await tester.ensureVisible(find.text(locale?.languageCode == 'bn' ? 'ডেমো চালু করুন' : 'Try the demo'));
      await tester.tap(find.text(locale?.languageCode == 'bn' ? 'ডেমো চালু করুন' : 'Try the demo'));
      await tester.pumpAndSettle();
    }
    await openProfile(tester, bn: locale?.languageCode == 'bn');
    await tester.tap(find.byTooltip(locale?.languageCode == 'bn' ? 'সেটিংস' : 'Settings'));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
  }

  /// The [index]th "Same as the phone" (0: language, 1: theme), scrolled into view first.
  Future<void> tapPhone(WidgetTester tester, int index) async {
    final down = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);
    await tester.drag(down.last, const Offset(0, 2000)); // to the top: both are near it
    await tester.pumpAndSettle();
    // the element itself: once scrolled, the other one may no longer be built, so an index would shift
    final element = find.text('Same as the phone').evaluate().elementAt(index);
    final row = find.byElementPredicate((e) => identical(e, element));
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
  }

  /// Scrolls until [text] is on screen, without tapping it.
  Future<void> showText(WidgetTester tester, String text) async {
    final down = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);
    for (var i = 0; i < 20 && find.text(text).evaluate().isEmpty; i++) {
      await tester.drag(down.last, const Offset(0, -200));
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(find.text(text).last);
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    final down = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);
    for (var i = 0; i < 20 && find.text(text).evaluate().isEmpty; i++) {
      await tester.drag(down.last, const Offset(0, -200));
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(find.text(text).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  String language(WidgetTester tester) =>
      Localizations.localeOf(tester.element(find.byType(SettingsScreen))).languageCode;

  ProviderContainer container(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));

  testWidgets('opened from Profile: language, theme, preferences, target, account and the version', (tester) async {
    await open(tester);
    for (final heading in ['Language', 'Theme', 'Preferences']) {
      expect(find.text(heading), findsOneWidget);
    }
    await tapText(tester, 'Your target');
    expect(find.text('DU Unit-A (Science), Bangla version'), findsOneWidget);
    await tapText(tester, 'Version $appVersion (build $appBuild)');
    expect(find.text('Account'), findsOneWidget);
    expect(find.text('Sign out'), findsOneWidget);
    expect(find.text('Version $appVersion (build $appBuild)'), findsOneWidget);
    // About and Downloads are on Profile now (F099), not repeated here
    expect(find.text('Open-source licences'), findsNothing);
    expect(find.text('Downloaded papers'), findsNothing);
  });

  testWidgets('বাংলা: the app switches at once, no restart, and the choice is saved', (tester) async {
    await open(tester);
    await tapText(tester, 'বাংলা');
    expect(language(tester), 'bn');
    expect(await db.preference(Preference.language), 'bn');
    await tapText(tester, 'English');
    expect(language(tester), 'en');
    expect(await db.preference(Preference.language), 'en');
    await tapPhone(tester, 0);
    expect(await db.preference(Preference.language), isNull);
    expect(language(tester), 'en'); // the test phone is in English
  });

  testWidgets('each language is named in its own language and read out in it (screen readers)', (tester) async {
    await open(tester);
    expect(tester.widget<Text>(find.text('বাংলা')).locale, const Locale('bn'));
    expect(tester.widget<Text>(find.text('English')).locale, const Locale('en'));
    expect(tester.widget<Text>(find.text('Same as the phone').first).locale, isNull); // in the app's language
  });

  testWidgets('language and theme as segments (F099): a radio group each, one checked, the language names in theirs', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await open(tester);
    Finder segments(String key) => find.byKey(Key(key));
    expect(segments('settings-language'), findsOneWidget);
    expect(segments('settings-theme'), findsOneWidget);
    SemanticsNode node(String key, String label) =>
        tester.getSemantics(find.descendant(of: segments(key), matching: find.text(label)));
    LocaleStringAttribute localeOf(String label) => node(
      'settings-language',
      label,
    ).getSemanticsData().attributedLabel.attributes.whereType<LocaleStringAttribute>().single;
    // the test phone follows its own language and theme: "Same as the phone" is checked in both
    for (final key in ['settings-language', 'settings-theme']) {
      expect(
        node(key, 'Same as the phone'),
        isSemantics(isInMutuallyExclusiveGroup: true, isChecked: true, hasCheckedState: true, isButton: true),
        reason: key,
      );
    }
    expect(node('settings-language', 'বাংলা'), isSemantics(isChecked: false, hasCheckedState: true));
    expect(localeOf('বাংলা').locale, const Locale('bn'));
    expect(localeOf('English').locale, const Locale('en'));
    expect(
      node('settings-language', 'Same as the phone').getSemanticsData().attributedLabel.attributes,
      isEmpty,
      reason: 'in the app\'s language',
    );
    await tapText(tester, 'Dark');
    expect(node('settings-theme', 'Dark'), isSemantics(isChecked: true, hasCheckedState: true));
    expect(node('settings-theme', 'Same as the phone'), isSemantics(isChecked: false, hasCheckedState: true));
    handle.dispose();
  });

  for (final reduced in [false, true]) {
    testWidgets(
      reduced ? 'Reduce Motion: a chosen segment shows at once' : 'a chosen segment slides its colour in 200 ms',
      (tester) async {
        tester.platformDispatcher.accessibilityFeaturesTestValue = _Motion(reduced: reduced);
        addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
        await open(tester);
        final durations = tester
            .widgetList<AnimatedContainer>(
              find.descendant(of: find.byKey(const Key('settings-theme')), matching: find.byType(AnimatedContainer)),
            )
            .map((c) => c.duration)
            .toSet();
        expect(durations, {reduced ? Duration.zero : const Duration(milliseconds: 200)});
      },
    );
  }

  testWidgets('a saved language is used from launch', (tester) async {
    await db.setPreference(Preference.language, 'bn');
    await pumpApp(tester, locale: null, database: db, target: target);
    expect(screenTitle('কোর্স হোম'), findsOneWidget);
  });

  testWidgets('theme: dark and light at once, saved; Same as the phone follows the phone', (tester) async {
    await open(tester);
    Brightness brightness() => Theme.of(tester.element(find.byType(Scaffold).first)).brightness;
    expect(brightness(), Brightness.light); // the test phone is light
    await tapText(tester, 'Dark');
    expect(brightness(), Brightness.dark);
    expect(await db.preference(Preference.theme), 'dark');
    await tapText(tester, 'Light');
    expect(brightness(), Brightness.light);
    expect(await db.preference(Preference.theme), 'light');
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpAndSettle();
    expect(brightness(), Brightness.light); // chosen, not the phone's
    await tapPhone(tester, 1);
    expect(brightness(), Brightness.dark);
    expect(await db.preference(Preference.theme), isNull);
  });

  testWidgets('a saved theme is used from launch', (tester) async {
    await db.setPreference(Preference.theme, 'dark');
    await pumpApp(tester, database: db, target: target);
    expect(Theme.of(tester.element(find.byType(Scaffold).first)).brightness, Brightness.dark);
  });

  testWidgets('Change target: the picker, and back to Settings with the new target', (tester) async {
    await open(tester);
    await tapText(tester, 'Change target');
    expect(find.byType(TargetScreen), findsOneWidget);
    await tapText(tester, 'DU');
    await tapText(tester, 'Unit A');
    await tapText(tester, 'English version');
    expect(target.courseId, 'DU-A-en');
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.text('DU Unit-A (Science), English version'), findsOneWidget);
  });

  testWidgets('sign out from Settings: asked first, then the sign-in screen; language and theme stay', (tester) async {
    await db.setPreference(Preference.theme, 'dark');
    await open(tester);
    await tapText(tester, 'English');
    await tapText(tester, 'Sign out');
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
    await tester.pumpAndSettle();
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(await db.preference(Preference.language), 'en');
    expect(await db.preference(Preference.theme), 'dark');
    expect(target.courseId, isNull); // the target is the student's own (D-031)
  });

  testWidgets('demo: Leave the demo instead of Sign out, no question asked', (tester) async {
    await open(tester, token: null, demo: true);
    expect(find.text('Sign out'), findsNothing);
    await tapText(tester, 'Leave the demo');
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(container(tester).read(sessionProvider).value, isA<SignedOut>());
  });

  testWidgets('a language that cannot be saved still applies, and says so', (tester) async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    db = _UnwritableDatabase();
    addTearDown(db.close);
    await open(tester);
    await tapText(tester, 'বাংলা');
    expect(language(tester), 'bn');
    expect(find.text('সেটিংটি ফোনে সংরক্ষণ করা যায়নি। অ্যাপ বন্ধ না হওয়া পর্যন্ত এটি চালু থাকবে।'), findsOneWidget);
  });

  testWidgets('in Bangla: headings, the version and About', (tester) async {
    await open(tester, locale: const Locale('bn'));
    expect(find.text('ভাষা'), findsOneWidget);
    expect(find.text('থিম'), findsOneWidget);
    expect(find.text('পছন্দ'), findsOneWidget);
    await tapText(tester, 'ঢাবি ক ইউনিট (বিজ্ঞান), বাংলা ভার্সন'); // the target in Bangla
    await tapText(tester, 'সংস্করণ ${localDigits(appVersion, 'bn')} (বিল্ড ${localDigits('$appBuild', 'bn')})');
    expect(
      find.text('সংস্করণ ${localDigits(appVersion, 'bn')} (বিল্ড ${localDigits('$appBuild', 'bn')})'),
      findsOneWidget,
    );
    // Bangla digits, the version too (only the names "Campus365" and its web address keep theirs)
    final latin = find.byWidgetPredicate(
      (w) =>
          w is Text &&
          RegExp('[0-9]').hasMatch((w.data ?? '').replaceAll(RegExp('campus365', caseSensitive: false), '')),
    );
    expect(latin, findsNothing);
  });

  for (final (language, demo) in [('en', false), ('bn', false), ('en', true), ('bn', true)]) {
    testWidgets('text scale 2.0 on 360×690 ($language${demo ? ', demo' : ''}): nothing overflows, the title whole', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 690);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await open(tester, locale: Locale(language), textScale: 2, token: demo ? null : 'test-token', demo: demo);
      expect(tester.takeException(), isNull);
      // in the page, where it wraps: never cut with an ellipsis as an app bar title is beside the Demo badge
      final title = tester.widget<Text>(find.text(language == 'bn' ? 'সেটিংস' : 'Settings'));
      expect((title.maxLines, title.overflow), (null, null));
      expect(
        find.descendant(of: find.byType(AppBar), matching: find.text(language == 'bn' ? 'সেটিংস' : 'Settings')),
        findsNothing,
      );
      final down = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);
      for (var i = 0; i < 15; i++) {
        await tester.drag(down.last, const Offset(0, -300));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });
  }
  group('the new look (F071)', () {
    testWidgets('each group is a card under its heading', (tester) async {
      await open(tester);
      for (final (heading, inside) in [
        ('Language', 'English'),
        ('Theme', 'Dark'),
        ('Your target', 'Change target'),
        ('Preferences', 'Daily study reminder'),
        ('Account', 'Sign out'),
      ]) {
        final down = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);
        for (var i = 0; i < 20 && find.text(inside).evaluate().isEmpty; i++) {
          await tester.drag(down.last, const Offset(0, -200));
          await tester.pumpAndSettle();
        }
        expect(
          find.ancestor(of: find.text(inside).last, matching: find.byType(AppCard)),
          findsOneWidget,
          reason: inside,
        );
        // the heading sits outside the card, above it
        expect(
          find.ancestor(of: find.text(heading), matching: find.byType(AppCard)),
          findsNothing,
          reason: heading,
        );
      }
    });

    for (final demo in [false, true]) {
      testWidgets('each heading is read alone as a heading, and each row alone as a button (demo: $demo)', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await open(tester, demo: demo, token: demo ? null : 'test-token');
        for (final heading in ['Language', 'Theme', 'Preferences', 'Your target', 'Account']) {
          final down = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);
          for (var i = 0; i < 20 && find.text(heading).evaluate().isEmpty; i++) {
            await tester.drag(down.last, const Offset(0, -200));
            await tester.pumpAndSettle();
          }
          final node = tester.getSemantics(find.text(heading));
          expect(node.label, heading, reason: heading);
          expect(node.flagsCollection.isHeader, isTrue, reason: heading);
          expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isFalse, reason: heading);
        }
        // the chosen target is words, not part of the Change target button beside it
        await tester.drag(
          find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last,
          const Offset(0, 3000),
        );
        await tester.pumpAndSettle();
        await showText(tester, 'Change target');
        final chosen = tester.getSemantics(find.text('DU Unit-A (Science), Bangla version'));
        expect(chosen.label, 'DU Unit-A (Science), Bangla version');
        expect(chosen.getSemanticsData().hasAction(SemanticsAction.tap), isFalse);
        final change = tester.getSemantics(find.text('Change target'));
        expect(change.label, 'Change target');
        expect(change.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
        await tester.drag(
          find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last,
          const Offset(0, -3000),
        );
        await tester.pumpAndSettle();
        // the account rows are buttons of their own words only, not of the heading above them
        final leave = demo ? 'Leave the demo' : 'Sign out';
        await showText(tester, leave);
        final row = tester.getSemantics(find.text(leave));
        expect(row.label, leave);
        expect(row.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
        handle.dispose();
      });
    }

    testWidgets('dark mode at text scale 2.0 on 360×690: nothing overflows down to the version', (tester) async {
      tester.view.physicalSize = const Size(360, 690);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await open(tester, textScale: 2);
      expect(tester.takeException(), isNull);
      final down = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);
      final version = find.text('Version $appVersion (build $appBuild)');
      for (var i = 0; i < 25 && version.evaluate().isEmpty; i++) {
        await tester.drag(down.last, const Offset(0, -300));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      expect(version, findsOneWidget);
    });
  });
}

class _Motion implements AccessibilityFeatures {
  _Motion({required this.reduced});

  final bool reduced;

  @override
  bool get disableAnimations => reduced;

  @override
  dynamic noSuchMethod(Invocation invocation) => false;
}
