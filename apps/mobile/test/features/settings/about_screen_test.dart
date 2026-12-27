// F099 About (Redesign 2.0), opened from Profile: the Campus365 logo, the app's name, its version and maker, what it is
// for; where the questions come from; the disclaimer; the open-source licences (the bundled fonts' OFL among them);
// the closing line. EN and BN, light and dark, text scale 2.0 on a 360×690 phone, Reduce Motion, TalkBack.
import 'dart:ui' show AccessibilityFeatures, SemanticsAction;

import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/app_info.dart';
import 'package:studyroom_course/core/l10n/digits.dart';
import 'package:studyroom_course/features/settings/presentation/about_screen.dart';

import '../../helpers/app_harness.dart';

class _ReducedMotion implements AccessibilityFeatures {
  @override
  bool get disableAnimations => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => false;
}

void main() {
  Future<void> open(WidgetTester tester, {Locale locale = const Locale('en'), double textScale = 1}) async {
    await pumpApp(tester, locale: locale, textScale: textScale);
    final bn = locale.languageCode == 'bn';
    await openProfile(tester, bn: bn);
    final row = find.text(bn ? 'Admission Aid সম্পর্কে' : 'About Admission Aid');
    await tester.scrollUntilVisible(row, 150, scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.byType(AboutScreen), findsOneWidget);
  }

  Future<void> show(WidgetTester tester, Finder target) async {
    await tester.scrollUntilVisible(target, 150, scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
  }

  testWidgets('the logo, name, version and maker, what it is for, the sources, the disclaimer, the licences', (
    tester,
  ) async {
    await open(tester);
    expect(find.descendant(of: find.byType(AboutScreen), matching: find.byType(SvgPicture)), findsOneWidget);
    expect(find.text('Admission Aid'), findsOneWidget);
    expect(find.text('Version $appVersion (build $appBuild) · by Campus365'), findsOneWidget);
    expect(find.textContaining('Real past papers, timed mocks and a guide to the universities'), findsOneWidget);
    await show(tester, find.textContaining('publications.campus365.pro'));
    expect(find.text('Sources'), findsOneWidget);
    await show(tester, find.textContaining('not affiliated with the University of Dhaka'));
    await show(tester, find.text('Made for students in Bangladesh'));
    await tester.tap(find.text('Open-source licences'));
    await tester.pumpAndSettle();
    expect(find.byType(LicensePage), findsOneWidget);
    expect(find.text('Admission Aid'), findsWidgets); // the app's name, in Latin letters in both languages (Q-34)
  });

  testWidgets('Bangla: the words, and the version in Bangla digits; the licences open', (tester) async {
    await open(tester, locale: const Locale('bn'));
    expect(
      find.text(
        'সংস্করণ ${localDigits(appVersion, 'bn')} (বিল্ড ${localDigits('$appBuild', 'bn')}) · Campus365-এর তৈরি',
      ),
      findsOneWidget,
    );
    await show(tester, find.textContaining('বিশ্ববিদ্যালয়ের সঙ্গে যুক্ত নয়'));
    await show(tester, find.text('বাংলাদেশের শিক্ষার্থীদের জন্য তৈরি'));
    // Bangla digits everywhere (only the names "Campus365" and its web address keep theirs)
    final latin = find.descendant(
      of: find.byType(AboutScreen),
      matching: find.byWidgetPredicate(
        (w) =>
            w is Text &&
            RegExp('[0-9]').hasMatch((w.data ?? '').replaceAll(RegExp('campus365', caseSensitive: false), '')),
      ),
    );
    expect(latin, findsNothing);
    await tester.tap(find.text('ওপেন-সোর্স লাইসেন্স'));
    await tester.pumpAndSettle();
    expect(find.byType(LicensePage), findsOneWidget);
  });

  for (final language in ['en', 'bn']) {
    for (final brightness in Brightness.values) {
      testWidgets('text scale 2.0 on 360×690 ($language, ${brightness.name}): nothing overflows to the last line', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(360, 690);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        await open(tester, locale: Locale(language), textScale: 2);
        expect(tester.takeException(), isNull);
        final bn = language == 'bn';
        final licences = find.text(bn ? 'ওপেন-সোর্স লাইসেন্স' : 'Open-source licences');
        await show(tester, licences);
        expect(licences.hitTestable(), findsOneWidget);
        await show(tester, find.text(bn ? 'বাংলাদেশের শিক্ষার্থীদের জন্য তৈরি' : 'Made for students in Bangladesh'));
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final reduced in [false, true]) {
    testWidgets(reduced ? 'Reduce Motion: the logo is there at once' : 'the logo settles in within 300 ms', (
      tester,
    ) async {
      if (reduced) {
        tester.platformDispatcher.accessibilityFeaturesTestValue = _ReducedMotion();
        addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      }
      await pumpApp(tester);
      await openProfile(tester);
      final row = find.text('About Admission Aid');
      await tester.scrollUntilVisible(row, 150, scrollable: find.byType(Scrollable).last);
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pump(); // the tap
      await tester.pump(); // the route: the logo is built
      double scale() {
        final transform = tester.widget<Transform>(
          find.descendant(of: find.byKey(const Key('about-logo')), matching: find.byType(Transform)),
        );
        return transform.transform.storage[0]; // x scale (the z axis is never scaled)
      }

      if (reduced) {
        expect(scale(), 1);
      } else {
        expect(scale(), lessThan(1), reason: 'starts small');
        await tester.pump(const Duration(milliseconds: 300));
        expect(scale(), closeTo(1, 0.001), reason: 'settled by 300 ms');
      }
      await tester.pumpAndSettle();
    });
  }

  testWidgets('TalkBack: headings alone; the sources and the disclaimer are words, the licences one button', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await open(tester);
    final name = tester.getSemantics(find.text('Admission Aid'));
    expect(name.flagsCollection.isHeader, isTrue);
    await show(tester, find.text('Sources'));
    final sources = tester.getSemantics(find.text('Sources'));
    expect(sources.label, 'Sources');
    expect(sources.flagsCollection.isHeader, isTrue);
    final disclaimer = find.textContaining('not affiliated with the University of Dhaka');
    await show(tester, disclaimer);
    expect(tester.getSemantics(disclaimer).getSemanticsData().hasAction(SemanticsAction.tap), isFalse);
    await show(tester, find.text('Open-source licences'));
    final licences = tester.getSemantics(find.text('Open-source licences'));
    expect(licences.label, 'Open-source licences');
    expect(licences.flagsCollection.isButton, isTrue);
    expect(licences.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    handle.dispose();
  });
}
