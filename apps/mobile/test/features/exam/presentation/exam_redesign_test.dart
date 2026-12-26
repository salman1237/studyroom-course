// F094: Redesign 2.0 exam and answer sheet, in the whole app (router, the real exam controller over an in-memory
// database, a fake clock): the header and bottom row, the flag pill, Clear my answer, the chosen card's lift; the
// answer sheet's counts, subject tabs, grid (the current question ringed), blank note and Submit exam. EN and BN,
// light and dark, text scale 2.0. Exam behaviour is covered by exam_screens_test.dart and is unchanged.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show AccessibilityFeatures;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/semantics.dart' show SemanticsNode;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/router.dart';
import 'package:studyroom_course/app/routes.dart';
import 'package:studyroom_course/app/theme/tokens.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/db/exam_store.dart';
import 'package:studyroom_course/features/exam/presentation/answer_sheet_screen.dart';
import 'package:studyroom_course/features/exam/presentation/exam_screen.dart';
import 'package:studyroom_course/features/result/presentation/result_screen.dart';

import '../../../helpers/app_harness.dart';
import '../../../helpers/exam_fakes.dart';
import '../../../helpers/papers_fakes.dart';

final now = DateTime.utc(2026, 12, 23, 10);

void main() {
  late FakePapersRepository papers;
  late AppDatabase db;
  late FakeExamClock clock;

  setUp(() {
    // The 5-question test paper: q1, q2 physics; q3, q4 chemistry; q5 math (45 minutes).
    papers = FakePapersRepository()..bundles['DU_A_2025-26'] = paperText(noteCode: 'DU_A_2025-26', language: 'bn');
    clock = FakeExamClock(now);
  });

  GoRouter router(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).read(routerProvider);

  Future<void> pump(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    double textScale = 1,
    bool demo = false,
  }) async {
    await tester.pumpWidget(const SizedBox());
    db = memoryDatabase();
    await pumpApp(
      tester,
      token: demo ? null : 'test-token',
      locale: locale,
      textScale: textScale,
      papers: papers,
      database: db,
      examClock: clock,
    );
  }

  Finder vertical() => find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first;

  Future<void> reveal(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(finder, 100, scrollable: vertical());
    await tester.pumpAndSettle();
  }

  Future<void> start(WidgetTester tester) async {
    router(tester).push(Routes.startPaper('DU_A_2025-26'));
    await tester.pumpAndSettle();
    final button = find.byType(FilledButton);
    await reveal(tester, button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.byType(ExamScreen), findsOneWidget);
  }

  Future<String> attemptId(WidgetTester tester) async =>
      (await tester.runAsync(() => ExamStore(db).running()))!.attemptId;

  Future<Map<String, (String?, bool)>> saved(WidgetTester tester) async {
    final id = await attemptId(tester);
    final rows = await tester.runAsync(() => ExamStore(db).answers(id));
    return {for (final a in rows!) a.questionId: (a.choice, a.flagged)};
  }

  // An option reads its letter (", chosen" when chosen), then its text; in either app language.
  Finder option(String letter) => find.bySemanticsLabel(RegExp('^(Option|অপশন) $letter[,\n]'));

  Future<void> choose(WidgetTester tester, String letter) async {
    await reveal(tester, option(letter));
    await tester.tap(option(letter));
    await tester.pumpAndSettle();
  }

  Future<void> next(WidgetTester tester) async {
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
  }

  Future<void> openSheet(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('exam-sheet')));
    await tester.pumpAndSettle();
    expect(find.byType(AnswerSheetScreen), findsOneWidget);
  }

  group('exam', () {
    testWidgets('header: Leave, the time, Submit and "0 / 5" (read as words); bottom: Previous, the sheet, Next', (
      tester,
    ) async {
      await pump(tester);
      await start(tester);
      final header = find.byKey(const Key('exam-header'));
      expect(find.descendant(of: header, matching: find.byTooltip('Leave')), findsOneWidget);
      expect(find.descendant(of: header, matching: find.text('45:00')), findsOneWidget);
      expect(find.descendant(of: header, matching: find.byKey(const ValueKey('exam-submit'))), findsOneWidget);
      expect(find.descendant(of: header, matching: find.text('0 / 5')), findsOneWidget);
      expect(find.descendant(of: header, matching: find.bySemanticsLabel('0 of 5 answered')), findsOneWidget);
      final footer = find.byKey(const Key('exam-footer'));
      for (final f in [find.text('Previous'), find.byTooltip('Answer sheet'), find.text('Next')]) {
        expect(find.descendant(of: footer, matching: f), findsOneWidget);
      }
      // The header's Submit is a full 48 dp target, and asks first.
      expect(tester.getSize(find.byKey(const ValueKey('exam-submit'))).height, greaterThanOrEqualTo(48));
      await tester.tap(find.byKey(const ValueKey('exam-submit')));
      await tester.pumpAndSettle();
      expect(find.text('Submit your answers?'), findsOneWidget);
      await tester.tap(find.text('Keep answering'));
      await tester.pumpAndSettle();
      await choose(tester, 'খ');
      expect(find.text('1 / 5'), findsOneWidget);
      expect(find.bySemanticsLabel('1 of 5 answered'), findsOneWidget);
    });

    testWidgets('the flag pill: plain "Flag for later", then amber "Flagged" with a filled flag, saved', (
      tester,
    ) async {
      await pump(tester);
      await start(tester);
      final flag = find.byKey(const ValueKey('exam-flag'));
      expect(find.descendant(of: flag, matching: find.byIcon(Icons.outlined_flag_rounded)), findsOneWidget);
      expect(tester.getSize(flag).height, greaterThanOrEqualTo(48));
      await tester.tap(flag);
      await tester.pumpAndSettle();
      expect(find.descendant(of: flag, matching: find.text('Flagged')), findsOneWidget);
      expect(find.descendant(of: flag, matching: find.byIcon(Icons.flag_rounded)), findsOneWidget);
      // Amber (the theme's "held" colour), in the icon and the words, never colour alone.
      final held = (Theme.of(tester.element(flag)).extension<AnswerColors>() ?? AnswerColors.light).held;
      Color? ink(Finder f) =>
          tester.widget<RichText>(find.descendant(of: f, matching: find.byType(RichText)).first).text.style?.color;
      expect(ink(find.byIcon(Icons.flag_rounded)), held);
      expect(ink(find.descendant(of: flag, matching: find.text('Flagged'))), held);
      expect((await saved(tester))['q1'], (null, true));
    });

    testWidgets('Clear my answer: only once answered; one tap leaves it blank (saved), the flag stays', (tester) async {
      await pump(tester);
      await start(tester);
      expect(find.byKey(const ValueKey('exam-clear')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('exam-flag')));
      await tester.pumpAndSettle();
      await choose(tester, 'গ');
      expect((await saved(tester))['q1'], ('C', true));
      await reveal(tester, find.byKey(const ValueKey('exam-clear')));
      expect(find.text('Clear my answer'), findsOneWidget);
      expect(tester.getSize(find.byKey(const ValueKey('exam-clear'))).height, greaterThanOrEqualTo(48));
      await tester.tap(find.byKey(const ValueKey('exam-clear')));
      await tester.pumpAndSettle();
      expect((await saved(tester))['q1'], (null, true));
      expect(find.bySemanticsLabel(RegExp('^Option গ, chosen')), findsNothing);
      expect(find.byKey(const ValueKey('exam-clear')), findsNothing);
      expect(find.bySemanticsLabel('0 of 5 answered'), findsOneWidget);
    });

    for (final reduced in [false, true]) {
      testWidgets(
        reduced
            ? 'Reduce Motion: the chosen card is lifted at once'
            : 'the chosen card lifts a little on a spring; the others stay flat',
        (tester) async {
          if (reduced) {
            tester.platformDispatcher.accessibilityFeaturesTestValue = _ReducedMotion();
            addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
          }
          await pump(tester);
          await start(tester);
          AnimatedScale scale(String choice) =>
              tester.widget<AnimatedScale>(find.byKey(ValueKey('option-scale-$choice')));
          await reveal(tester, option('ঘ'));
          expect([for (final c in 'ABCD'.split('')) scale(c).scale], [1, 1, 1, 1]);
          await choose(tester, 'খ');
          expect(scale('B').scale, 1.015);
          expect([scale('A').scale, scale('C').scale, scale('D').scale], [1, 1, 1]);
          expect(scale('B').duration, reduced ? Duration.zero : const Duration(milliseconds: 360));
        },
      );
    }

    testWidgets('demo mode: the Demo badge on the exam and on the answer sheet (FR-1.2)', (tester) async {
      await pump(tester, demo: true);
      await reveal(tester, find.text('Try the demo'));
      await tester.tap(find.text('Try the demo'));
      await tester.pumpAndSettle();
      await start(tester);
      expect(find.text('Demo'), findsOneWidget);
      await openSheet(tester);
      expect(find.text('Demo'), findsOneWidget);
    });
  });

  group('answer sheet', () {
    /// q1 answered (B), q2 flagged and blank, q3 answered (A) and flagged; the exam left on q3.
    Future<void> answerSome(WidgetTester tester) async {
      await choose(tester, 'খ');
      await next(tester);
      await tester.tap(find.byKey(const ValueKey('exam-flag')));
      await tester.pumpAndSettle();
      await next(tester);
      await choose(tester, 'ক');
      await tester.tap(find.byKey(const ValueKey('exam-flag')));
      await tester.pumpAndSettle();
    }

    testWidgets('the time; the three counts from the exam; the current question ringed and selected', (tester) async {
      await pump(tester);
      await start(tester);
      await answerSome(tester);
      clock.advance(const Duration(minutes: 10));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      await openSheet(tester);
      expect(find.bySemanticsLabel('Time left: 35:00'), findsOneWidget);
      expect(find.text('35:00'), findsOneWidget);
      for (final (key, text, label) in [
        ('omr-count-answered', '2', '2 Answered'),
        ('omr-count-flagged', '2', '2 Flagged'),
        ('omr-count-blank', '3', '3 Not answered'),
      ]) {
        expect(
          find.descendant(of: find.byKey(Key(key)), matching: find.text(text)),
          findsOneWidget,
          reason: key,
        );
        expect(find.bySemanticsLabel(label), findsOneWidget);
      }
      // q3 is where the exam is: ringed (the only ring), and TalkBack hears it as selected.
      final current = find.byKey(const ValueKey('omr-current'));
      expect(current, findsOneWidget);
      expect(
        find.ancestor(of: current, matching: find.bySemanticsLabel('Question 3, answered, flagged')),
        findsOneWidget,
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Question 3, answered, flagged')),
        isSemantics(isSelected: true),
      );
      expect(tester.getSemantics(find.bySemanticsLabel('Question 1, answered')), isSemantics(isSelected: false));
      // Flagged questions carry the amber dot: q2 and q3.
      expect(find.byKey(const ValueKey('omr-flag-dot')), findsNWidgets(2));
      expect(find.text('3 questions are still blank. A blank answer loses no marks.'), findsOneWidget);
    });

    testWidgets('cells fill their column, all the same width, at least 48 dp', (tester) async {
      await pump(tester);
      await start(tester);
      await openSheet(tester);
      final cells = find.bySemanticsLabel(RegExp(r'^Question \d,'));
      expect(cells, findsNWidgets(5));
      final widths = {for (final e in cells.evaluate()) (e.renderObject! as RenderBox).size.width.round()};
      expect(widths, hasLength(1));
      expect(widths.single, greaterThan(48)); // never shrunk to its number
      // The number and the dash fill the cell: the cell's Material is as wide as its column (less the ring).
      final material = find.descendant(of: cells.first, matching: find.byType(Material)).first;
      expect(tester.getSize(material).width, closeTo(widths.single - 8, 1));
    });

    testWidgets('subject tabs: one selected; a tab narrows the grid; All subjects brings back all', (tester) async {
      await pump(tester);
      await start(tester);
      await openSheet(tester);
      SemanticsNode tab(String key) => tester.getSemantics(find.byKey(ValueKey('omr-tab-$key')));
      expect(tab('all'), isSemantics(isSelected: true, isButton: true));
      expect(tab('physics'), isSemantics(isSelected: false, isButton: true));
      expect(tester.getSize(find.byKey(const ValueKey('omr-tab-chemistry'))).height, greaterThanOrEqualTo(48));
      await tester.tap(find.text('Chemistry'));
      await tester.pumpAndSettle();
      expect(tab('chemistry'), isSemantics(isSelected: true, isButton: true));
      expect(find.bySemanticsLabel(RegExp(r'^Question [34],')), findsNWidgets(2));
      expect(find.bySemanticsLabel(RegExp(r'^Question [125],')), findsNothing);
      await tester.tap(find.text('All subjects'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp(r'^Question \d,')), findsNWidgets(5));
    });

    testWidgets('on a 360 dp phone the tabs are one row; a tab cut off at the edge scrolls into view when tapped', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 690);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pump(tester);
      await start(tester);
      await openSheet(tester);
      final track = tester.getRect(find.byKey(const ValueKey('omr-tabs')));
      final keys = ['all', 'physics', 'chemistry', 'math'];
      final tops = {for (final k in keys) tester.getRect(find.byKey(ValueKey('omr-tab-$k'))).top.round()};
      expect(tops, hasLength(1), reason: 'one row');
      final cut = keys.firstWhere((k) => tester.getRect(find.byKey(ValueKey('omr-tab-$k'))).right > track.right + 0.5);
      var before = tester.getRect(find.byKey(ValueKey('omr-tab-$cut')));
      if (before.left > track.right - 30) {
        // Wholly past the edge: drag it half into view first.
        await tester.drag(find.byKey(const ValueKey('omr-tabs')), Offset(-(before.left - track.right + 40), 0));
        await tester.pumpAndSettle();
        before = tester.getRect(find.byKey(ValueKey('omr-tab-$cut')));
      }
      expect(before.left, lessThan(track.right - 10));
      expect(before.right, greaterThan(track.right + 0.5), reason: 'still cut off at the end');
      final listTop = tester.getRect(find.byKey(const Key('omr-count-answered'))).top;
      await tester.tapAt(Offset(before.left + 10, before.center.dy)); // its visible part
      await tester.pumpAndSettle();
      final after = tester.getRect(find.byKey(ValueKey('omr-tab-$cut')));
      expect(after.right, lessThanOrEqualTo(track.right + 0.5), reason: '$cut fully in view');
      expect(tester.getSemantics(find.byKey(ValueKey('omr-tab-$cut'))), isSemantics(isSelected: true, isButton: true));
      expect(tester.getRect(find.byKey(const Key('omr-count-answered'))).top, listTop, reason: 'the page did not jump');
      expect(tester.takeException(), isNull);
    });

    testWidgets('on a 360 dp phone a tab cut off at the start (the row scrolled to its end) scrolls back into view', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 690);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pump(tester);
      await start(tester);
      await openSheet(tester);
      final row = find.byKey(const ValueKey('omr-tabs'));
      final track = tester.getRect(row);
      await tester.drag(row, const Offset(-2000, 0)); // to the row's end
      await tester.pumpAndSettle();
      final keys = ['all', 'physics', 'chemistry', 'math'];
      final cut = keys.lastWhere((k) => tester.getRect(find.byKey(ValueKey('omr-tab-$k'))).left < track.left - 0.5);
      var before = tester.getRect(find.byKey(ValueKey('omr-tab-$cut')));
      if (before.right < track.left + 30) {
        // Wholly past the start: drag it half into view first.
        await tester.drag(row, Offset(track.left - before.right + 40, 0));
        await tester.pumpAndSettle();
        before = tester.getRect(find.byKey(ValueKey('omr-tab-$cut')));
      }
      expect(before.right, greaterThan(track.left + 10));
      expect(before.left, lessThan(track.left - 0.5), reason: 'still cut off at the start');
      final listTop = tester.getRect(find.byKey(const Key('omr-count-answered'))).top;
      await tester.tapAt(Offset(before.right - 10, before.center.dy)); // its visible part
      await tester.pumpAndSettle();
      final after = tester.getRect(find.byKey(ValueKey('omr-tab-$cut')));
      expect(after.left, greaterThanOrEqualTo(track.left - 0.5), reason: '$cut fully in view');
      expect(after.right, lessThanOrEqualTo(track.right + 0.5));
      expect(tester.getRect(find.byKey(const Key('omr-count-answered'))).top, listTop, reason: 'the page did not move');
      expect(tester.takeException(), isNull);
    });

    testWidgets('Submit exam asks first: Keep answering stays on the exam; Submit hands in and opens the result', (
      tester,
    ) async {
      await pump(tester);
      await start(tester);
      await choose(tester, 'খ');
      await openSheet(tester);
      await tester.tap(find.byKey(const ValueKey('omr-submit')));
      await tester.pumpAndSettle();
      expect(find.text('Submit your answers?'), findsOneWidget);
      expect(find.text('4 questions are not answered.'), findsOneWidget);
      await tester.tap(find.text('Keep answering'));
      await tester.pumpAndSettle();
      expect(find.byType(ExamScreen), findsOneWidget);
      expect(await tester.runAsync(() => ExamStore(db).running()), isNotNull);
      await openSheet(tester);
      await tester.tap(find.byKey(const ValueKey('omr-submit')));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.byType(FilledButton)));
      await tester.pumpAndSettle();
      expect(find.byType(ResultScreen), findsOneWidget);
      expect(await tester.runAsync(() => ExamStore(db).running()), isNull);
    });

    testWidgets('every question answered: the note says so; back returns to the same question', (tester) async {
      await pump(tester);
      await start(tester);
      for (var i = 0; i < 5; i++) {
        await choose(tester, 'ক');
        if (i < 4) await next(tester);
      }
      await openSheet(tester);
      expect(find.text('Every question is answered.'), findsOneWidget);
      expect(find.bySemanticsLabel('0 Not answered'), findsOneWidget);
      await tester.tap(find.byTooltip('Back to the question'));
      await tester.pumpAndSettle();
      expect(find.text('Question 5 of 5'), findsOneWidget);
    });

    testWidgets('the last 5 minutes: the time turns red here too', (tester) async {
      await pump(tester);
      await start(tester);
      clock.advance(const Duration(minutes: 41));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      await openSheet(tester);
      final time = tester.widget<Text>(find.text('04:00'));
      expect(time.style?.color, Theme.of(tester.element(find.text('04:00'))).colorScheme.error);
      expect(
        find.descendant(of: find.byKey(const ValueKey('omr-timer')), matching: find.byIcon(Icons.timer_rounded)),
        findsOneWidget,
      );
    });

    testWidgets('in Bangla: digits, names and the note', (tester) async {
      await pump(tester, locale: const Locale('bn'));
      await start(tester);
      await choose(tester, 'খ');
      await tester.tap(find.byKey(const ValueKey('exam-sheet')));
      await tester.pumpAndSettle();
      expect(find.text('উত্তরপত্র'), findsOneWidget);
      expect(find.text('৪৫:০০'), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('omr-count-blank')), matching: find.text('৪')), findsOneWidget);
      expect(find.text('৪টি প্রশ্নের উত্তর এখনও দেওয়া হয়নি। উত্তর না দিলে কোনো নম্বর কাটা যায় না।'), findsOneWidget);
      expect(find.text('এই প্রশ্ন'), findsOneWidget);
      expect(find.text('পরীক্ষা জমা দিন'), findsOneWidget);
    });
  });

  group('what the sheet says is true', () {
    test('"A blank answer loses no marks" holds for the rules the app grades with (a rule change breaks this)', () {
      final rules = jsonDecode(File('assets/grading/rules.json').readAsStringSync()) as Map<String, Object?>;
      expect(rules['blank_mark'], '0', reason: 'change omrBlankNote in both ARB files with the rule');
      final en = jsonDecode(File('lib/l10n/app_en.arb').readAsStringSync()) as Map<String, Object?>;
      expect(en['omrBlankNote'], contains('A blank answer loses no marks.'));
    });

    testWidgets('dark: an answered cell and the Answered tile are in the theme\'s ink for the primary colour', (
      tester,
    ) async {
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await pump(tester);
      await start(tester);
      await choose(tester, 'খ');
      await openSheet(tester);
      final scheme = Theme.of(tester.element(find.byType(AnswerSheetScreen))).colorScheme;
      final cell = find.bySemanticsLabel('Question 1, answered');
      for (final text in ['1', 'খ']) {
        expect(
          tester.widget<Text>(find.descendant(of: cell, matching: find.text(text))).style?.color,
          scheme.onPrimary,
        );
      }
      final tile = find.byKey(const Key('omr-count-answered'));
      expect(tester.widget<Text>(find.descendant(of: tile, matching: find.text('1'))).style?.color, scheme.onPrimary);
      expect(scheme.onPrimary, isNot(Colors.white), reason: 'white on the dark theme\'s indigo is 2.98:1');
    });
  });

  group('long papers', () {
    /// The test paper renumbered 118-122, as the end of a 120-question paper.
    void renumber() {
      final paper = jsonDecode(papers.bundles['DU_A_2025-26']!) as Map<String, Object?>;
      for (final (i, q) in (paper['questions'] as List).cast<Map<String, Object?>>().indexed) {
        q['num'] = 118 + i;
      }
      papers.bundles['DU_A_2025-26'] = jsonEncode(paper);
    }

    for (final locale in const [Locale('en'), Locale('bn')]) {
      testWidgets('three-digit numbers stay on one line in their cells at text scale 2.0 (${locale.languageCode})', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(360, 690);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        renumber();
        await pump(tester, locale: locale, textScale: 2);
        await start(tester);
        await choose(tester, 'খ');
        await tester.tap(find.byKey(const ValueKey('exam-sheet')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final bn = locale.languageCode == 'bn';
        for (final n in ['118', '122']) {
          final number = find.text(bn ? n.split('').map((d) => '০১২৩৪৫৬৭৮৯'[int.parse(d)]).join() : n);
          await reveal(tester, number);
          final paragraph = tester.renderObject<RenderParagraph>(number);
          final lines = paragraph.getBoxesForSelection(
            TextSelection(baseOffset: 0, extentOffset: paragraph.text.toPlainText().length),
          );
          expect({for (final box in lines) box.top.round()}, hasLength(1), reason: '$n on one line');
          expect(paragraph.didExceedMaxLines, isFalse);
          // Shown whole: laid out as wide as the number needs (never clipped by its one-line setting).
          expect(
            paragraph.size.width,
            greaterThanOrEqualTo(paragraph.getMaxIntrinsicWidth(double.infinity) - 0.5),
            reason: '$n whole',
          );
          // And inside its cell, never spilling past the edge.
          final cell = find.ancestor(of: number, matching: find.byType(Material)).first;
          final inside = tester.getRect(cell);
          final drawn = tester.getRect(number);
          expect(drawn.left, greaterThanOrEqualTo(inside.left), reason: n);
          expect(drawn.right, lessThanOrEqualTo(inside.right), reason: n);
        }
      });
    }

    testWidgets('Bangla at text scale 1.5: the long flag label wraps onto its own line, nothing overflows', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 690);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pump(tester, locale: const Locale('bn'), textScale: 1.5);
      await start(tester);
      expect(tester.takeException(), isNull);
      final flag = find.byKey(const ValueKey('exam-flag'));
      expect(flag.hitTestable(), findsOneWidget);
      expect(tester.getRect(flag).right, lessThanOrEqualTo(360));
      await tester.tap(flag);
      await tester.pumpAndSettle();
      expect(find.text('চিহ্নিত'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('the bottom row on real phone widths', () {
    // Tests lay text out in the test font (every glyph one em wide), not the phone's fonts, so the widths below are
    // not the phone's: "Previous" needs 176 dp beside its arrow and padding, "আগের" 116 dp at text 1.0. These pin which
    // way each case goes, so the measuring can't silently always pick the arrow (or never).
    for (final (width, bn, scale, word) in const [
      (800.0, false, 1.0, true),
      (360.0, false, 1.0, false),
      (392.0, true, 1.0, true),
      (360.0, true, 1.3, false),
    ]) {
      testWidgets('Previous is the word $word at $width dp (${bn ? 'bn' : 'en'}, $scale)', (tester) async {
        tester.view.physicalSize = Size(width, 780);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await pump(tester, locale: Locale(bn ? 'bn' : 'en'), textScale: scale);
        await start(tester);
        final footer = find.byKey(const Key('exam-footer'));
        final label = bn ? 'আগের' : 'Previous';
        expect(find.descendant(of: footer, matching: find.text(label)), word ? findsOneWidget : findsNothing);
        expect(find.descendant(of: footer, matching: find.byTooltip(label)), word ? findsNothing : findsOneWidget);
      });
    }

    for (final width in [360.0, 392.0, 411.0]) {
      for (final locale in const [Locale('en'), Locale('bn')]) {
        for (final scale in [1.0, 1.15, 1.3]) {
          testWidgets(
            'Previous is one whole word or the round arrow, never split ($width dp, ${locale.languageCode}, $scale)',
            (tester) async {
              tester.view.physicalSize = Size(width, 780);
              tester.view.devicePixelRatio = 1;
              addTearDown(tester.view.reset);
              final bn = locale.languageCode == 'bn';
              await pump(tester, locale: locale, textScale: scale);
              await start(tester);
              await tester.tap(find.text(bn ? 'পরের' : 'Next')); // Previous on
              await tester.pumpAndSettle();
              final footer = find.byKey(const Key('exam-footer'));
              final word = find.descendant(of: footer, matching: find.text(bn ? 'আগের' : 'Previous'));
              if (word.evaluate().isEmpty) {
                expect(find.descendant(of: footer, matching: find.byTooltip(bn ? 'আগের' : 'Previous')), findsOneWidget);
              } else {
                final paragraph = tester.renderObject<RenderParagraph>(word);
                final lines = paragraph.getBoxesForSelection(
                  TextSelection(baseOffset: 0, extentOffset: paragraph.text.toPlainText().length),
                );
                expect({for (final box in lines) box.top.round()}, hasLength(1), reason: 'one line');
              }
              for (final label in [bn ? 'পরের' : 'Next']) {
                final paragraph = tester.renderObject<RenderParagraph>(
                  find.descendant(of: footer, matching: find.text(label)),
                );
                final lines = paragraph.getBoxesForSelection(
                  TextSelection(baseOffset: 0, extentOffset: paragraph.text.toPlainText().length),
                );
                expect({for (final box in lines) box.top.round()}, hasLength(1), reason: '$label on one line');
              }
              // The last question: Submit takes Next's place, on one line too.
              for (var i = 0; i < 3; i++) {
                await tester.tap(find.text(bn ? 'পরের' : 'Next'));
                await tester.pumpAndSettle();
              }
              final submit = tester.renderObject<RenderParagraph>(
                find.descendant(of: footer, matching: find.text(bn ? 'জমা দিন' : 'Submit')),
              );
              final submitLines = submit.getBoxesForSelection(
                TextSelection(baseOffset: 0, extentOffset: submit.text.toPlainText().length),
              );
              expect({for (final box in submitLines) box.top.round()}, hasLength(1), reason: 'Submit on one line');
              expect(tester.takeException(), isNull);
            },
          );
        }
      }
    }
  });

  group('text scale 2.0 on a 360×690 phone', () {
    for (final locale in const [Locale('en'), Locale('bn')]) {
      for (final brightness in Brightness.values) {
        testWidgets('the exam and the answer sheet are whole (${locale.languageCode}, ${brightness.name})', (
          tester,
        ) async {
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
          tester.view.physicalSize = const Size(360, 690);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final bn = locale.languageCode == 'bn';
          await pump(tester, locale: locale, textScale: 2);
          await start(tester);
          expect(tester.takeException(), isNull);
          await choose(tester, 'খ'); // a Bangla paper: its letters in either app language
          await reveal(tester, find.byKey(const ValueKey('exam-clear')));
          expect(find.byKey(const ValueKey('exam-clear')).hitTestable(), findsOneWidget);
          await reveal(tester, find.byKey(const ValueKey('exam-flag')));
          expect(find.byKey(const ValueKey('exam-flag')).hitTestable(), findsOneWidget);
          expect(find.byKey(const ValueKey('exam-sheet')).hitTestable(), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.tap(find.byKey(const ValueKey('exam-sheet')));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          // The counts stack (no word split), the title is whole, the time and Submit exam are in reach.
          final answered = tester.getRect(find.byKey(const Key('omr-count-answered')));
          final blank = tester.getRect(find.byKey(const Key('omr-count-blank')));
          expect(blank.top, greaterThan(answered.bottom - 1), reason: 'one under another at 2.0');
          expect(find.text(bn ? 'উত্তরপত্র' : 'Answer sheet').hitTestable(), findsOneWidget);
          expect(find.text(bn ? '৪৫:০০' : '45:00').hitTestable(), findsOneWidget);
          expect(find.byKey(const ValueKey('omr-submit')).hitTestable(), findsOneWidget);
          final last = find.bySemanticsLabel(RegExp(bn ? '^প্রশ্ন ৫' : r'^Question 5,'));
          await reveal(tester, last);
          expect(last.hitTestable(), findsOneWidget);
          await reveal(tester, find.text(bn ? 'এই প্রশ্ন' : 'This question'));
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}

class _ReducedMotion implements AccessibilityFeatures {
  @override
  bool get disableAnimations => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => false;
}
