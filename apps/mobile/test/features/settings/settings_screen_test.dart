// F044 Settings (FR-9.1): language EN/BN at once without a restart and kept, theme light/dark/system, the target and
// "Change target" (back to Settings after a choice), sign out / leave the demo, About (version, disclaimer, sources);
// Bangla, and text scale 2.0 on a 360×690 phone.
import 'dart:ui' show AccessibilityFeatures, SemanticsAction;

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/semantics.dart' show LocaleStringAttribute, SemanticsNode;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/app_info.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/l10n/digits.dart';
import 'package:studyroom_course/features/settings/presentation/settings_screen.dart';
import 'package:studyroom_course/features/course_home/presentation/course_home_screen.dart';
import 'package:studyroom_course/app/theme/sheet.dart';

import 'dart:ui' show CheckedState;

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
    Locale locale = const Locale('en'),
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
      await tester.ensureVisible(find.text(locale.languageCode == 'bn' ? 'আগে একটু ঘুরে দেখি' : 'Look around first'));
      await tester.tap(find.text(locale.languageCode == 'bn' ? 'আগে একটু ঘুরে দেখি' : 'Look around first'));
      await tester.pumpAndSettle();
    }
    await openProfile(tester, bn: locale.languageCode == 'bn');
    await tester.tap(find.byTooltip(locale.languageCode == 'bn' ? 'সেটিংস' : 'Settings'));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
  }

  /// The theme's "Like phone", scrolled into view first.
  Future<void> tapPhone(WidgetTester tester) async {
    final down = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);
    await tester.drag(down.last, const Offset(0, 2000)); // to the top: it is near it
    await tester.pumpAndSettle();
    final row = find.text('Like phone');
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

  testWidgets('opened from Profile: the sheet, language, light, reminder, delete my data and the version', (
    tester,
  ) async {
    await open(tester);
    for (final heading in ['The colour of your sheet', 'Language', 'Light']) {
      expect(find.text(heading), findsOneWidget, reason: heading);
    }
    await showText(tester, 'Daily reminder');
    await showText(tester, 'Delete my course data');
    await showText(tester, 'Version $appVersion (build $appBuild)');
    expect(find.text('Version $appVersion (build $appBuild)'), findsOneWidget);
    // Change target, Downloads, About and Sign out are on Profile, not repeated here
    for (final elsewhere in ['Change target', 'Downloads', 'About the app', 'Sign out']) {
      expect(find.descendant(of: find.byType(SettingsScreen), matching: find.text(elsewhere)), findsNothing);
    }
  });

  testWidgets("the sheet's colour: five, pencil first; a tap colours the app at once and is saved", (tester) async {
    final handle = tester.ensureSemantics();
    await open(tester);
    SheetColors colors() => SheetColors.read(tester.element(find.byType(SettingsScreen)));
    Finder sheet(SheetColor color) => find.byKey(ValueKey('sheet-${color.name}'));
    bool checked(SheetColor color) =>
        tester.getSemantics(sheet(color)).getSemanticsData().flagsCollection.isChecked == CheckedState.isTrue;
    for (final color in SheetColor.values) {
      expect(sheet(color), findsOneWidget);
      expect(checked(color), color == SheetColor.pencil, reason: color.name);
      expect(tester.getSize(sheet(color)).shortestSide, greaterThanOrEqualTo(48));
    }
    expect(find.bySemanticsLabel('Mint'), findsOneWidget);
    for (final color in SheetColor.values.reversed) {
      await tester.tap(sheet(color));
      await tester.pumpAndSettle();
      expect(colors().hero, color.color, reason: color.name);
      expect(checked(color), isTrue, reason: color.name);
      expect(await db.preference(Preference.sheetColor), color.name);
    }
    handle.dispose();
  });

  testWidgets("a saved sheet is used from launch; one the app doesn't know is the pencil's", (tester) async {
    for (final (saved, color) in [('sky', SheetColor.sky), ('gold', SheetColor.pencil)]) {
      await db.setPreference(Preference.sheetColor, saved);
      await pumpApp(tester, database: db, target: target);
      expect(SheetColors.read(tester.element(find.byType(Scaffold).first)).hero, color.color, reason: saved);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('বাংলা: the app switches at once, no restart, and the choice is saved', (tester) async {
    await open(tester);
    await tapText(tester, 'বাংলা');
    expect(language(tester), 'bn');
    expect(await db.preference(Preference.language), 'bn');
    await tapText(tester, 'English');
    expect(language(tester), 'en');
    expect(await db.preference(Preference.language), 'en');
  });

  testWidgets('each language is named in its own language and read out in it (screen readers)', (tester) async {
    await open(tester);
    expect(tester.widget<Text>(find.text('বাংলা')).locale, const Locale('bn'));
    expect(tester.widget<Text>(find.text('English')).locale, const Locale('en'));
    expect(tester.widget<Text>(find.text('Like phone')).locale, isNull); // in the app's language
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
    for (final (key, checked) in [('settings-language', 'English'), ('settings-theme', 'Like phone')]) {
      expect(
        node(key, checked),
        isSemantics(isInMutuallyExclusiveGroup: true, isChecked: true, hasCheckedState: true, isButton: true),
        reason: key,
      );
    }
    expect(node('settings-language', 'বাংলা'), isSemantics(isChecked: false, hasCheckedState: true));
    expect(localeOf('বাংলা').locale, const Locale('bn'));
    expect(localeOf('English').locale, const Locale('en'));
    expect(
      node('settings-theme', 'Like phone').getSemanticsData().attributedLabel.attributes,
      isEmpty,
      reason: 'in the app\'s language',
    );
    await tapText(tester, 'Night');
    expect(node('settings-theme', 'Night'), isSemantics(isChecked: true, hasCheckedState: true));
    expect(node('settings-theme', 'Like phone'), isSemantics(isChecked: false, hasCheckedState: true));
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
    await db.setPreference(Preference.language, 'en');
    await pumpApp(tester, locale: null, database: db, target: target);
    expect(find.byType(CourseHomeScreen), findsOneWidget);
    expect(find.byTooltip('Profile'), findsOneWidget);
  });

  testWidgets('the language has two choices, Bangla and English: none follows the phone (D-095)', (tester) async {
    await open(tester);
    final choice = find.byKey(const Key('settings-language'));
    for (final name in ['বাংলা', 'English']) {
      expect(
        find.descendant(of: choice, matching: find.text(name)),
        findsOneWidget,
        reason: name,
      );
    }
    expect(find.descendant(of: choice, matching: find.text('Like phone')), findsNothing);
  });

  testWidgets('theme: dark and light at once, saved; Same as the phone follows the phone', (tester) async {
    await open(tester);
    Brightness brightness() => Theme.of(tester.element(find.byType(Scaffold).first)).brightness;
    expect(brightness(), Brightness.light); // the test phone is light
    await tapText(tester, 'Night');
    expect(brightness(), Brightness.dark);
    expect(await db.preference(Preference.theme), 'dark');
    await tapText(tester, 'Day');
    expect(brightness(), Brightness.light);
    expect(await db.preference(Preference.theme), 'light');
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpAndSettle();
    expect(brightness(), Brightness.light); // chosen, not the phone's
    await tapPhone(tester);
    expect(brightness(), Brightness.dark);
    expect(await db.preference(Preference.theme), isNull);
  });

  testWidgets('a saved theme is used from launch', (tester) async {
    await db.setPreference(Preference.theme, 'dark');
    await pumpApp(tester, database: db, target: target);
    expect(Theme.of(tester.element(find.byType(Scaffold).first)).brightness, Brightness.dark);
  });

  testWidgets('a language that cannot be saved still applies, and says so', (tester) async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    db = _UnwritableDatabase();
    addTearDown(db.close);
    await open(tester);
    await tapText(tester, 'বাংলা');
    expect(language(tester), 'bn');
    expect(find.text('সেটিংটা ফোনে রাখা যায়নি। অ্যাপ বন্ধ না হওয়া পর্যন্ত এটা চালু থাকবে।'), findsOneWidget);
  });

  testWidgets('in Bangla: headings and the version', (tester) async {
    await open(tester, locale: const Locale('bn'));
    expect(find.text('ভাষা'), findsOneWidget);
    expect(find.text('আলো'), findsOneWidget);
    expect(find.text('তোমার শিটের রং'), findsOneWidget);
    await showText(tester, 'সংস্করণ ${localDigits(appVersion, 'bn')} (বিল্ড ${localDigits('$appBuild', 'bn')})');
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
      final down = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);
      for (var i = 0; i < 15; i++) {
        await tester.drag(down.last, const Offset(0, -300));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });
  }
  group('the new look (F071)', () {
    for (final demo in [false, true]) {
      testWidgets('each heading is read alone as a heading, and each row alone as its own control (demo: $demo)', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await open(tester, demo: demo, token: demo ? null : 'test-token');
        for (final heading in ['The colour of your sheet', 'Language', 'Light']) {
          await showText(tester, heading);
          final node = tester.getSemantics(find.text(heading));
          expect(node.label, heading, reason: heading);
          expect(node.flagsCollection.isHeader, isTrue, reason: heading);
          expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isFalse, reason: heading);
        }
        if (!demo) {
          await showText(tester, 'Delete my course data');
          final row = tester.getSemantics(find.text('Delete my course data'));
          expect(row.label, 'Delete my course data');
          expect(row.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
        }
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
