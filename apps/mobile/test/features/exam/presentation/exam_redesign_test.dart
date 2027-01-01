// F094, F109: the look of the exam and the answer sheet, in the whole app (router, the real exam controller over an
// in-memory database, a fake clock): the header, the question numbers and the bottom row, the flag, Clear my answer,
// the bubble that fills; the answer sheet as printed (counts, rows in two columns, the current question) and Hand in.
// EN and BN, light and dark, text scale 2.0. Exam behaviour is covered by exam_screens_test.dart and is unchanged.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show AccessibilityFeatures;

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/router.dart';
import 'package:studyroom_course/app/routes.dart';
import 'package:studyroom_course/app/theme/icons.dart';
import 'package:studyroom_course/app/theme/sheet.dart';
import 'package:studyroom_course/app/theme/tokens.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/db/exam_store.dart';
import 'package:studyroom_course/core/l10n/digits.dart';
import 'package:studyroom_course/core/widgets/option_bubble.dart';
import 'package:studyroom_course/features/exam/presentation/answer_sheet_screen.dart';
import 'package:studyroom_course/features/exam/presentation/exam_screen.dart';
import 'package:studyroom_course/features/result/presentation/result_screen.dart';

import '../../../helpers/app_harness.dart';
import '../../../helpers/exam_fakes.dart';
import '../../../helpers/papers_fakes.dart';
import '../../../helpers/real_fonts.dart';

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
  const letters = ['ক', 'খ', 'গ', 'ঘ'];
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
    testWidgets('header: Leave, the time and Hand in over the question numbers; bottom: Previous, the sheet, Next', (
      tester,
    ) async {
      await pump(tester);
      await start(tester);
      final header = find.byKey(const Key('exam-header'));
      expect(find.descendant(of: header, matching: find.byTooltip('Leave')), findsOneWidget);
      expect(find.descendant(of: header, matching: find.text('45:00')), findsOneWidget);
      expect(find.descendant(of: header, matching: find.byKey(const ValueKey('exam-submit'))), findsOneWidget);
      final footer = find.byKey(const Key('exam-footer'));
      for (final f in [find.byTooltip('Previous'), find.byTooltip('Answer sheet'), find.text('Next')]) {
        expect(find.descendant(of: footer, matching: f), findsOneWidget);
      }
      // The header's Hand in is a full 48 dp target, and asks first.
      expect(tester.getSize(find.byKey(const ValueKey('exam-submit'))).height, greaterThanOrEqualTo(48));
      await tester.tap(find.byKey(const ValueKey('exam-submit')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('exam-submit-confirm')), findsOneWidget);
      expect(await tester.runAsync(() => ExamStore(db).running()), isNotNull);
      await tester.tapAt(const Offset(200, 20)); // beside the sheet: back to the exam, nothing handed in
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('exam-submit-confirm')), findsNothing);
      expect(await tester.runAsync(() => ExamStore(db).running()), isNotNull);
    });

    testWidgets('the question numbers: filled once answered, a dot when flagged, the one on screen selected', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pump(tester);
      await start(tester);
      Finder number(int i) =>
          find.descendant(of: find.byKey(ValueKey('exam-number-$i')), matching: find.byType(OptionBubble));
      bool filled(int i) => tester.widget<OptionBubble>(number(i)).filled;
      expect([for (var i = 0; i < 5; i++) filled(i)], [false, false, false, false, false]);
      await choose(tester, 'খ');
      expect([for (var i = 0; i < 5; i++) filled(i)], [true, false, false, false, false]);
      await tester.tap(find.byKey(const ValueKey('exam-flag')));
      await tester.pumpAndSettle();
      await next(tester);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Question 1, answered, flagged')),
        isSemantics(isSelected: false, isButton: true),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Question 2, not answered')),
        isSemantics(isSelected: true, isButton: true),
      );
      for (var i = 0; i < 5; i++) {
        expect(tester.getSize(find.byKey(ValueKey('exam-number-$i'))).shortestSide, greaterThanOrEqualTo(48));
      }
      semantics.dispose();
    });

    testWidgets('how many are answered, in words, as they are answered and cleared (FR-4.2)', (tester) async {
      await pump(tester);
      await start(tester);
      expect(find.text('0 of 5 answered'), findsOneWidget);
      await choose(tester, 'খ');
      expect(find.text('1 of 5 answered'), findsOneWidget);
      await next(tester);
      expect(find.text('1 of 5 answered'), findsOneWidget);
      await pump(tester, locale: const Locale('bn'));
      await start(tester);
      expect(find.text('৫টার মধ্যে ০টার উত্তর দিয়েছো'), findsOneWidget);
    });

    testWidgets('the flag pill: plain "Flag", then amber "Flagged" with a filled flag, saved', (tester) async {
      await pump(tester);
      await start(tester);
      final flag = find.byKey(const ValueKey('exam-flag'));
      expect(find.descendant(of: flag, matching: find.byIcon(AppIcons.flag)), findsOneWidget);
      expect(tester.getSize(flag).height, greaterThanOrEqualTo(48));
      await tester.tap(flag);
      await tester.pumpAndSettle();
      expect(find.descendant(of: flag, matching: find.text('Flagged')), findsOneWidget);
      expect(find.descendant(of: flag, matching: find.byIcon(AppIcons.flag)), findsOneWidget);
      // Amber (the theme's "held" colour), in the icon and the words, never colour alone.
      final held = (Theme.of(tester.element(flag)).extension<AnswerColors>() ?? AnswerColors.light).held;
      Color? ink(Finder f) =>
          tester.widget<RichText>(find.descendant(of: f, matching: find.byType(RichText)).first).text.style?.color;
      expect(ink(find.byIcon(AppIcons.flag)), held);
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
      expect(find.bySemanticsLabel('Question 1, not answered, flagged'), findsOneWidget);
    });

    for (final reduced in [false, true]) {
      testWidgets(
        reduced
            ? 'Reduce Motion: the chosen bubble is full at once'
            : 'the chosen bubble fills from its middle, in 200 ms',
        (tester) async {
          if (reduced) {
            tester.platformDispatcher.accessibilityFeaturesTestValue = _ReducedMotion();
            addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
          }
          await pump(tester);
          await start(tester);
          AnimatedScale fill(String letter) => tester.widget<AnimatedScale>(
            find.descendant(
              of: find.descendant(of: option(letter), matching: find.byType(OptionBubble)),
              matching: find.byType(AnimatedScale),
            ),
          );
          await reveal(tester, option('ঘ'));
          expect([for (final l in letters) fill(l).scale], [0, 0, 0, 0]);
          await choose(tester, 'খ');
          expect([for (final l in letters) fill(l).scale], [0, 1, 0, 0]);
          expect(fill('খ').duration, reduced ? Duration.zero : const Duration(milliseconds: 200));
        },
      );
    }

    testWidgets('demo mode: the Demo badge on the exam and on the answer sheet (FR-1.2)', (tester) async {
      await pump(tester, demo: true);
      await reveal(tester, find.text('Look around first'));
      await tester.tap(find.text('Look around first'));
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

    Finder row(int number) => find.byKey(ValueKey('omr-row-$number'));

    testWidgets('the time; the counts from the exam; the current question on light ground and selected', (
      tester,
    ) async {
      await pump(tester);
      await start(tester);
      await answerSome(tester);
      clock.advance(const Duration(minutes: 10));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      await openSheet(tester);
      expect(find.bySemanticsLabel('Time left: 35:00'), findsOneWidget);
      expect(find.text('35:00'), findsOneWidget);
      expect(find.text('2 filled, 3 empty, 2 flagged'), findsOneWidget);
      // q3 is where the exam is: the only row on light ground, and TalkBack hears it as selected.
      final current = find.byKey(const ValueKey('omr-current'));
      expect(current, findsOneWidget);
      expect(find.descendant(of: current, matching: row(3)), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Question 3, answered, flagged')),
        isSemantics(isSelected: true),
      );
      expect(tester.getSemantics(find.bySemanticsLabel('Question 1, answered')), isSemantics(isSelected: false));
      // Flagged questions carry the dot: q2 and q3.
      expect(find.byKey(const ValueKey('omr-flag-dot')), findsNWidgets(2));
      for (final n in [2, 3]) {
        expect(find.descendant(of: row(n), matching: find.byKey(const ValueKey('omr-flag-dot'))), findsOneWidget);
      }
      expect(find.text('A blank costs nothing'), findsOneWidget);
    });

    testWidgets('as printed: each row its number and its bubbles, the chosen one filled and without its letter', (
      tester,
    ) async {
      await pump(tester);
      await start(tester);
      await answerSome(tester);
      await openSheet(tester);
      Finder on(int n, String text) => find.descendant(of: row(n), matching: find.text(text));
      for (final (n, chosen) in [(1, 'খ'), (2, null), (3, 'ক'), (4, null), (5, null)]) {
        expect(on(n, '$n'), findsOneWidget);
        for (final letter in letters) {
          expect(on(n, letter), letter == chosen ? findsNothing : findsOneWidget, reason: '$n $letter');
        }
      }
    });

    testWidgets('two columns on a phone, the first half of the paper in the left one; every row at least 48 dp', (
      tester,
    ) async {
      await pump(tester);
      await start(tester);
      await openSheet(tester);
      final rects = [for (var n = 1; n <= 5; n++) tester.getRect(row(n))];
      expect({for (final r in rects) r.width.round()}, hasLength(1));
      for (final r in rects) {
        expect(r.height, greaterThanOrEqualTo(48));
      }
      expect([rects[1].left, rects[2].left], [rects[0].left, rects[0].left], reason: '1 to 3 on the left');
      expect(rects[3].left, greaterThan(rects[0].right), reason: '4 and 5 on the right');
      expect(rects[4].left, rects[3].left);
      expect(rects[3].top, rects[0].top);
    });

    testWidgets('Hand in asks first: the empty ones can be looked at; Hand in hands in and opens the result', (
      tester,
    ) async {
      await pump(tester);
      await start(tester);
      await choose(tester, 'খ');
      await openSheet(tester);
      await tester.tap(find.byKey(const ValueKey('omr-submit')));
      await tester.pumpAndSettle();
      expect(find.text('questions still empty'), findsOneWidget);
      expect(find.bySemanticsLabel('4 questions are not answered.'), findsOneWidget);
      expect(find.text("After handing in you can't change anything."), findsOneWidget);
      await tester.tap(find.text('Show me the empty ones'));
      await tester.pumpAndSettle();
      expect(find.byType(AnswerSheetScreen), findsOneWidget);
      expect(await tester.runAsync(() => ExamStore(db).running()), isNotNull);
      await tester.tap(find.byKey(const ValueKey('omr-submit')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('exam-submit-confirm')));
      await tester.pumpAndSettle();
      expect(find.byType(ResultScreen), findsOneWidget);
      expect(await tester.runAsync(() => ExamStore(db).running()), isNull);
    });

    testWidgets('every question answered: no word about blanks; back returns to the same question', (tester) async {
      await pump(tester);
      await start(tester);
      for (var i = 0; i < 5; i++) {
        await choose(tester, 'ক');
        if (i < 4) await next(tester);
      }
      await openSheet(tester);
      expect(find.text('5 filled, 0 empty, 0 flagged'), findsOneWidget);
      expect(find.text('A blank costs nothing'), findsNothing);
      await tester.tap(find.byTooltip('Back to the question'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Mathematics, Question 5 of 5'), findsOneWidget);
    });

    testWidgets('the last 5 minutes: the time turns red here too', (tester) async {
      await pump(tester);
      await start(tester);
      clock.advance(const Duration(minutes: 41));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      await openSheet(tester);
      final time = tester.widget<Text>(find.text('04:00'));
      expect(time.style?.color, AnswerColors.light.wrong, reason: 'on its own white ground, in either theme');
      expect(
        find.descendant(of: find.byKey(const ValueKey('omr-timer')), matching: find.byIcon(AppIcons.timer)),
        findsOneWidget,
      );
    });

    testWidgets('in Bangla: digits, counts and the note', (tester) async {
      await pump(tester, locale: const Locale('bn'));
      await start(tester);
      await choose(tester, 'খ');
      await tester.tap(find.byKey(const ValueKey('exam-sheet')));
      await tester.pumpAndSettle();
      expect(find.text('উত্তরপত্র'), findsOneWidget);
      expect(find.text('৪৫:০০'), findsOneWidget);
      expect(find.text('১টা ভরাট, ৪টা খালি, ০টায় চিহ্ন'), findsOneWidget);
      expect(find.text('খালি রাখলে নম্বর কাটে না'), findsOneWidget);
      expect(find.descendant(of: row(4), matching: find.text('৪')), findsOneWidget);
      expect(find.text('জমা দাও'), findsOneWidget);
    });
  });

  group('what the sheet says is true', () {
    test('"A blank costs nothing" holds for the rules the app grades with (a rule change breaks this)', () {
      final rules = jsonDecode(File('assets/grading/rules.json').readAsStringSync()) as Map<String, Object?>;
      expect(rules['blank_mark'], '0', reason: 'change omrBlankFree in both ARB files with the rule');
      final en = jsonDecode(File('lib/l10n/app_en.arb').readAsStringSync()) as Map<String, Object?>;
      expect(en['omrBlankFree'], 'A blank costs nothing');
    });

    testWidgets("dark: a filled bubble is the sheet's own colour, the empty ones' letters white", (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await pump(tester);
      await start(tester);
      await choose(tester, 'খ');
      await openSheet(tester);
      final row = find.byKey(const ValueKey('omr-row-1'));
      final bubbles = tester
          .widgetList<Container>(find.descendant(of: row, matching: find.byType(Container)))
          .map((c) => c.decoration)
          .whereType<BoxDecoration>();
      expect([for (final b in bubbles) b.color], [null, SheetColor.pencil.color, null, null]);
      for (final letter in ['ক', 'গ', 'ঘ']) {
        expect(tester.widget<Text>(find.descendant(of: row, matching: find.text(letter))).style?.color, Colors.white);
      }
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
        await tester.runAsync(loadRealFonts); // whether a number fits its room depends on the glyphs' real widths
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

    for (final locale in const [Locale('en'), Locale('bn')]) {
      for (final scale in const [1.0, 1.15, 1.3, 2.0]) {
        testWidgets('every number up to 180 is whole beside its bubbles (${locale.languageCode}, text x$scale)', (
          tester,
        ) async {
          await tester.runAsync(loadRealFonts);
          tester.view.physicalSize = const Size(360, 9000); // every row built at once
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final paper = jsonDecode(papers.bundles['DU_A_2025-26']!) as Map<String, Object?>;
          final questions = (paper['questions'] as List).cast<Map<String, Object?>>();
          paper['questions'] = [
            for (var n = 1; n <= 180; n++) {...questions[(n - 1) % 5], 'id': 'n$n', 'num': n},
          ];
          papers.bundles['DU_A_2025-26'] = jsonEncode(paper);
          await pump(tester, locale: locale, textScale: scale);
          await start(tester);
          await tester.tap(find.byKey(const ValueKey('exam-sheet')));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          for (var n = 1; n <= 180; n++) {
            final row = find.byKey(ValueKey('omr-row-$n'));
            final number = tester.renderObject<RenderParagraph>(
              find.descendant(of: row, matching: find.byType(RichText)).first,
            );
            final text = locale.languageCode == 'bn' ? localDigits('$n', 'bn') : '$n';
            expect(number.text.toPlainText(), text);
            expect(
              number.size.width,
              greaterThanOrEqualTo(number.getMaxIntrinsicWidth(double.infinity)),
              reason: '$text is cut',
            );
          }
          // two columns as printed on the narrowest phone, at the usual text size
          final columns = {
            for (final n in [1, 180]) tester.getTopLeft(find.byKey(ValueKey('omr-row-$n'))).dx,
          };
          if (scale == 1.0) expect(columns, hasLength(2));
        });
      }
    }

    for (final width in const [320.0, 360.0, 393.0]) {
      testWidgets('five options at text scale 2.0 on a $width dp phone: every bubble whole (F105)', (tester) async {
        tester.view.physicalSize = Size(width, 690);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final paper = jsonDecode(papers.bundles['DU_A_2025-26']!) as Map<String, Object?>;
        final options = ((paper['questions'] as List).first as Map<String, Object?>)['options'] as Map<String, Object?>;
        options['E'] = options['A'];
        papers.bundles['DU_A_2025-26'] = jsonEncode(paper);
        await pump(tester, locale: const Locale('bn'), textScale: 2);
        await start(tester);
        await tester.tap(find.byKey(const ValueKey('exam-sheet')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final last = find.descendant(of: find.byKey(const ValueKey('omr-row-1')), matching: find.text('ঙ'));
        await reveal(tester, last);
        expect(tester.getRect(last).right, lessThan(width));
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
      expect(find.text('পরে দেখবো'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('the bottom row on real phone widths', () {
    for (final width in [360.0, 392.0, 411.0]) {
      for (final locale in const [Locale('en'), Locale('bn')]) {
        for (final scale in [1.0, 1.15, 1.3]) {
          testWidgets(
            'Previous is the round arrow; Next and Hand in stay on one line ($width dp, ${locale.languageCode}, $scale)',
            (tester) async {
              tester.view.physicalSize = Size(width, 780);
              tester.view.devicePixelRatio = 1;
              addTearDown(tester.view.reset);
              final bn = locale.languageCode == 'bn';
              await pump(tester, locale: locale, textScale: scale);
              await start(tester);
              await tester.tap(find.text(bn ? 'পরেরটা' : 'Next')); // Previous on
              await tester.pumpAndSettle();
              final footer = find.byKey(const Key('exam-footer'));
              expect(find.descendant(of: footer, matching: find.byTooltip(bn ? 'আগেরটা' : 'Previous')), findsOneWidget);
              for (final label in [bn ? 'পরেরটা' : 'Next']) {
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
                await tester.tap(find.text(bn ? 'পরেরটা' : 'Next'));
                await tester.pumpAndSettle();
              }
              final submit = tester.renderObject<RenderParagraph>(
                find.descendant(of: footer, matching: find.text(bn ? 'জমা দাও' : 'Hand in')),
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
          // One column at this size; the title is whole, the time and Hand in are in reach.
          final first = tester.getRect(find.byKey(const ValueKey('omr-row-1')));
          expect(tester.getRect(find.byKey(const ValueKey('omr-row-5'))).left, first.left);
          expect(find.text(bn ? 'উত্তরপত্র' : 'Answer sheet').hitTestable(), findsOneWidget);
          expect(find.text(bn ? '৪৫:০০' : '45:00').hitTestable(), findsOneWidget);
          expect(find.byKey(const ValueKey('omr-submit')).hitTestable(), findsOneWidget);
          final last = find.bySemanticsLabel(RegExp(bn ? '^প্রশ্ন ৫' : r'^Question 5,'));
          await reveal(tester, last);
          expect(last.hitTestable(), findsOneWidget);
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
