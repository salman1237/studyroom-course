// F062 (FR-18, Q-31): "send crash reports?" on Course home from the first launch until answered, and Settings →
// Crash reports; EN and BN, text scale 2.0 on a 360×690 phone. Sentry is faked ([FakeCrashReporter]).
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/core/analytics/crash_consent_widgets.dart';
import 'package:studyroom_course/core/analytics/crash_reporting.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/widgets/switch_row.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/real_fonts.dart';
import '../../helpers/crash_fakes.dart';

void main() {
  late AppDatabase db;
  late FakeCrashReporter reporter;

  setUp(() {
    db = memoryDatabase();
    reporter = FakeCrashReporter();
  });

  Future<void> app(WidgetTester tester, {Locale locale = const Locale('en'), double textScale = 1}) => pumpApp(
    tester,
    locale: locale,
    textScale: textScale,
    database: db,
    overrides: [crashReporterProvider.overrideWithValue(reporter)],
  );

  Finder down() => find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last;

  Future<void> show(WidgetTester tester, Finder target) async {
    await tester.scrollUntilVisible(target, 150, scrollable: down());
    await tester.pumpAndSettle();
  }

  group('Course home asks', () {
    testWidgets('on the first launch, and nothing is sent until the student says yes', (tester) async {
      await app(tester);
      expect(find.text('May the app tell us when it breaks?'), findsOneWidget);
      expect(find.textContaining('Never your name, email, phone number or answers'), findsOneWidget);
      expect(reporter.starts, 0);
      await show(tester, find.text('Yes, tell you'));
      await tester.tap(find.text('Yes, tell you'));
      await tester.pumpAndSettle();
      expect(reporter.running, isTrue);
      expect(await db.preference(Preference.crashReports), 'on');
      expect(find.text('May the app tell us when it breaks?'), findsNothing, reason: 'answered: not asked again');
    });

    testWidgets('"No thanks" is kept and never sends', (tester) async {
      await app(tester);
      await show(tester, find.text('No, thanks'));
      await tester.tap(find.text('No, thanks'));
      await tester.pumpAndSettle();
      expect(find.text('May the app tell us when it breaks?'), findsNothing);
      expect(reporter.starts, 0);
      expect(await db.preference(Preference.crashReports), 'off');
    });

    testWidgets('not asked again once answered, and a yes starts reporting at launch', (tester) async {
      await db.setPreference(Preference.crashReports, 'on');
      await app(tester);
      expect(find.text('May the app tell us when it breaks?'), findsNothing);
      expect(reporter.starts, 1);
    });

    testWidgets('never asked in a build that can\'t send reports (no DSN)', (tester) async {
      reporter = FakeCrashReporter(configured: false);
      await app(tester);
      expect(find.text('May the app tell us when it breaks?'), findsNothing);
      await openSettings(tester);
      // the reminder is there, and it has no crash reports switch under it
      await show(tester, find.text('Daily reminder'));
      expect(find.byType(CrashReportsSetting), findsNothing);
      expect(find.text('Crash reports'), findsNothing);
    });

    testWidgets('in Bangla', (tester) async {
      await app(tester, locale: const Locale('bn'));
      expect(find.text('অ্যাপ আটকে গেলে আমাদের জানাবে?'), findsOneWidget);
      await show(tester, find.text('হ্যাঁ, জানাও'));
      expect(find.text('না, থাক'), findsOneWidget);
    });

    for (final locale in const [Locale('en'), Locale('bn')]) {
      testWidgets('text scale 2.0 on a 360×690 phone (${locale.languageCode}): fits, both answers reachable', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(360, 690);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await app(tester, locale: locale, textScale: 2);
        expect(tester.takeException(), isNull);
        final bn = locale.languageCode == 'bn';
        final no = find.text(bn ? 'না, থাক' : 'No, thanks');
        await show(tester, no);
        expect(tester.takeException(), isNull);
        expect(
          tester.getSize(find.ancestor(of: no, matching: find.byType(OutlinedButton))).height,
          greaterThanOrEqualTo(48),
        );
        final yes = find.text(bn ? 'হ্যাঁ, জানাও' : 'Yes, tell you');
        expect(
          tester.getSize(find.ancestor(of: yes, matching: find.byType(FilledButton))).height,
          greaterThanOrEqualTo(48),
        );
        await tester.tap(no);
        await tester.pumpAndSettle();
        expect(await db.preference(Preference.crashReports), 'off');
      });
    }
  });

  group('Settings → Crash reports', () {
    testWidgets('shows the answer and changes it both ways', (tester) async {
      await app(tester);
      await openSettings(tester);
      final row = find.text('Crash reports');
      await show(tester, row);
      final toggle = find.ancestor(of: row, matching: find.byType(SwitchRow));
      expect(tester.widget<SwitchRow>(toggle).value, isFalse, reason: 'not asked yet: off');
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchRow>(toggle).value, isTrue);
      expect(reporter.running, isTrue);
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchRow>(toggle).value, isFalse);
      expect(reporter.running, isFalse);
      expect(await db.preference(Preference.crashReports), 'off');
    });

    testWidgets('in Bangla at text scale 2.0', (tester) async {
      tester.view.physicalSize = const Size(360, 690);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.runAsync(loadRealFonts); // whether the row is whole on screen depends on the glyphs' real widths
      await app(tester, locale: const Locale('bn'), textScale: 2);
      await openSettings(tester, bn: true);
      final row = find.text('সমস্যার রিপোর্ট');
      await show(tester, row);
      expect(tester.takeException(), isNull);
      final toggle = find.ancestor(of: row, matching: find.byType(SwitchRow));
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      // the whole row on screen, its words and the switch inside it
      final screen = Offset.zero & tester.view.physicalSize;
      expect(
        screen.contains(tester.getRect(toggle).topLeft) && screen.contains(tester.getRect(toggle).bottomRight),
        isTrue,
      );
      expect(
        tester
            .getRect(toggle)
            .contains(tester.getRect(find.descendant(of: toggle, matching: find.byType(Switch))).center),
        isTrue,
      );
    });
  });
}
