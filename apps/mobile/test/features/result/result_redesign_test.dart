// F095, F109: the look of the result: a new personal best in words, the mark in bubbles on the sheet (whole at a large
// text size), the sheet's strip behind the status bar, every question as a bubble, the subjects and the way on.

import 'dart:convert';

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/core/bubbles/bubble_field.dart';
import 'package:studyroom_course/core/widgets/option_bubble.dart';
import 'package:studyroom_course/app/theme/sheet.dart';
import 'package:studyroom_course/app/router.dart';
import 'package:studyroom_course/app/routes.dart';
import 'package:studyroom_course/app/theme/icons.dart';
import 'package:studyroom_course/app/theme/tokens.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/db/exam_store.dart';
import 'package:studyroom_course/features/result/data/attempt_sync.dart';
import 'package:studyroom_course/features/review/domain/review.dart';
import 'package:studyroom_course/features/review/presentation/review_screen.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/auth_fakes.dart';
import '../../helpers/exam_fakes.dart';
import '../../helpers/sync_fakes.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 20, 9);
  late AppDatabase db;

  Future<void> open(
    WidgetTester tester,
    Future<void> Function() seed, {
    Locale locale = const Locale('en'),
    double textScale = 1,
    bool demo = false,
  }) async {
    db = memoryDatabase();
    await tester.runAsync(seed);
    await pumpApp(
      tester,
      locale: locale,
      textScale: textScale,
      database: db,
      token: demo ? null : 'test-token',
      courseApi: FakeCourseApi()..onSubmit = (_) async => throw const CourseApiUnavailable('attempts'),
    );
    if (demo) {
      final tryDemo = find.text(locale.languageCode == 'bn' ? 'আগে একটু ঘুরে দেখি' : 'Look around first');
      await tester.ensureVisible(tryDemo);
      await tester.tap(tryDemo);
      await tester.pumpAndSettle();
    }
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).read(routerProvider).go(Routes.result('a2'));
    await tester.pumpAndSettle();
  }

  Future<void> reveal(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      100,
      scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first,
    );
    await tester.pumpAndSettle();
  }

  /// Earlier attempts of the same paper with [marks], then this one (a2: 61.75), then a later one with 80.
  Future<void> Function() history(List<String> marks, {String now = '61.75', bool demo = false}) => () async {
    for (final (i, mark) in marks.indexed) {
      await seedSubmittedExam(
        db,
        attemptId: 'a0$i',
        startedAt: t0.subtract(Duration(days: marks.length - i)),
        result: resultText(mark: mark, percent: '50.0'),
        demo: demo,
      );
    }
    // Another paper's higher mark: not this paper's best.
    await seedSubmittedExam(
      db,
      attemptId: 'x',
      noteCode: 'DU_A_2024-25',
      startedAt: t0.subtract(const Duration(hours: 5)),
      result: resultText(mark: '89.00', percent: '98.9'),
      demo: demo,
    );
    await seedSubmittedExam(
      db,
      attemptId: 'a2',
      startedAt: t0,
      result: resultText(mark: now),
      demo: demo,
    );
    // A later attempt (higher) is not "earlier": it doesn't take this one's best away.
    await seedSubmittedExam(
      db,
      attemptId: 'a3',
      startedAt: t0.add(const Duration(days: 1)),
      result: resultText(mark: '80.00', percent: '88.9'),
      demo: demo,
    );
  };

  final best = find.byKey(const ValueKey('result-best'));

  group('a new personal best', () {
    testWidgets('beats every earlier attempt of the paper: said in words beside the title', (tester) async {
      await open(tester, history(['50.00', '58.00']));
      expect(best, findsOneWidget);
      expect(find.descendant(of: best, matching: find.text('New best')), findsOneWidget);
    });

    for (final (what, marks) in [
      ('the first attempt', <String>[]),
      ('a tie with an earlier one', ['50.00', '61.75']),
      ('lower than an earlier one (not the last)', ['63.00', '58.00']),
    ]) {
      testWidgets('not on $what', (tester) async {
        await open(tester, history(marks));
        expect(best, findsNothing);
        expect(find.text('New best'), findsNothing);
      });
    }

    for (final (what, earlier, isBest) in [
      ('an earlier higher mark on another release (the paper corrected since): no best', '63.00', false),
      ('an earlier lower mark on another release: still a best', '50.00', true),
    ]) {
      testWidgets('any release counts: $what', (tester) async {
        await open(tester, () async {
          await seedSubmittedExam(
            db,
            attemptId: 'a1',
            release: 'v0-old',
            startedAt: t0.subtract(const Duration(days: 1)),
            result: resultText(mark: earlier, percent: '50.0'),
          );
          await seedSubmittedExam(db, attemptId: 'a2', startedAt: t0, result: resultText());
        });
        expect(best, isBest ? findsOneWidget : findsNothing);
      });
    }

    testWidgets('not while an earlier attempt of the paper has no mark yet (it could turn out higher)', (tester) async {
      await open(tester, () async {
        await seedSubmittedExam(
          db,
          attemptId: 'a0',
          startedAt: t0.subtract(const Duration(days: 2)),
          result: resultText(mark: '40.00', percent: '44.4'),
        );
        await seedSubmittedExam(db, attemptId: 'a1', startedAt: t0.subtract(const Duration(days: 1)), result: null);
        await seedSubmittedExam(db, attemptId: 'a2', startedAt: t0, result: resultText());
      });
      expect(best, findsNothing);
      expect(find.text('Last time: 40.00 (44.4%)'), findsOneWidget, reason: 'the last one with a mark, as before');
    });

    testWidgets('a negative mark that beats an earlier lower one is still a best (marks compared exactly)', (
      tester,
    ) async {
      await open(tester, history(['-3.50'], now: '-1.25'));
      expect(best, findsOneWidget);
    });
  });

  group('the mark on the sheet', () {
    testWidgets('a mark below 0 keeps its minus in the bubbles', (tester) async {
      await open(
        tester,
        () => seedSubmittedExam(
          db,
          attemptId: 'a2',
          startedAt: t0,
          result: resultText(mark: '-2.00', percent: '0.0'),
        ),
      );
      final mark = tester.widget<BubbleField>(find.byKey(const ValueKey('result-mark')));
      expect(mark.rows, writeBubbles('\u22122.00', width: 20));
      expect(mark.rows, isNot(writeBubbles('2.00', width: 20)));
      expect(find.textContaining('\u22122.00 out of 90'), findsOneWidget);
    });

    for (final locale in const [Locale('en'), Locale('bn')]) {
      testWidgets(
        'at text scale 2.0 on 360 dp the mark is as wide as the phone, its words whole (${locale.languageCode})',
        (tester) async {
          tester.view.physicalSize = const Size(360, 690);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await open(tester, history([]), locale: locale, textScale: 2);
          expect(tester.takeException(), isNull);
          final mark = tester.getRect(find.byKey(const ValueKey('result-mark')));
          expect((mark.left, mark.right), (0, 360));
          final words = find.textContaining(locale.languageCode == 'bn' ? '৬১.৭৫' : '61.75');
          await reveal(tester, words);
          expect(tester.renderObject<RenderParagraph>(words).didExceedMaxLines, isFalse);
          expect(tester.getRect(words).right, lessThanOrEqualTo(360));
        },
      );
    }
  });

  group('the status bar', () {
    /// The bar style that wins at the status bar (the deepest region under its middle), as the system reads it.
    SystemUiOverlayStyle? barStyle(WidgetTester tester) =>
        tester.binding.renderViews.first.debugLayer!.find<SystemUiOverlayStyle>(const Offset(200, 20));

    for (final brightness in Brightness.values) {
      testWidgets("a strip in the sheet's colour stays behind it, also when scrolled, with icons that read on it "
          '(${brightness.name})', (tester) async {
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        tester.view.physicalSize = const Size(400, 500); // short, so the page scrolls well past the sheet
        tester.view.devicePixelRatio = 1;
        tester.view.padding = const FakeViewPadding(top: 40);
        addTearDown(tester.view.reset);
        await open(tester, history([]));
        final strip = find.byKey(const ValueKey('sheet-status-strip'));
        final icons = brightness == Brightness.dark ? Brightness.light : Brightness.dark;
        void expectStrip(String when) {
          expect(tester.getRect(strip), const Rect.fromLTWH(0, 0, 400, 40), reason: when);
          expect(
            tester.widget<ColoredBox>(strip).color,
            SheetColors.of(brightness, SheetColor.pencil).hero,
            reason: when,
          );
          expect(barStyle(tester)?.statusBarIconBrightness, icons, reason: when);
        }

        expectStrip('at the top');
        await tester.drag(find.byType(ListView), const Offset(0, -2000));
        await tester.pumpAndSettle();
        expectStrip('scrolled past the sheet');
        expect(
          barStyle(tester)?.systemNavigationBarColor,
          Theme.of(tester.element(find.byType(ListView))).scaffoldBackgroundColor,
        );
      });
    }
  });

  group('question by question', () {
    Future<void> Function() answered() =>
        () => seedSubmittedExam(
          db,
          attemptId: 'a2',
          startedAt: t0,
          answers: const {'q1': 'A', 'q2': 'C', 'q4': 'D'},
          result: resultText(),
        );

    testWidgets('a bubble for each: its state in words, its colour the state\'s; a tap opens that question\'s answer', (
      tester,
    ) async {
      await open(tester, answered());
      await reveal(tester, find.byKey(const ValueKey('result-map-5')));
      for (final said in [
        'Question 1: Right',
        'Question 2: Wrong',
        'Question 3: Blank',
        'Question 4: Not scored',
        'Question 5: Bonus',
      ]) {
        expect(find.bySemanticsLabel(said), findsOneWidget, reason: said);
      }
      OptionBubble bubble(int n) => tester.widget<OptionBubble>(
        find.descendant(of: find.byKey(ValueKey('result-map-$n')), matching: find.byType(OptionBubble)),
      );
      final colors = AnswerColors.light;
      expect((bubble(1).fill, bubble(2).fill, bubble(3).filled), (colors.correctFill, colors.wrongFill, false));
      // never colour alone: what isn't plainly right or blank has its own sign
      for (final (n, sign) in [(1, null), (2, AppIcons.close), (3, null), (4, AppIcons.info), (5, AppIcons.gift)]) {
        final signs = tester.widgetList<Icon>(
          find.descendant(of: find.byKey(ValueKey('result-map-$n')), matching: find.byType(Icon)),
        );
        expect([for (final icon in signs) icon.icon], [?sign], reason: 'question $n');
      }
      expect((bubble(4).fill, bubble(5).fill), (colors.heldSoft, colors.correctSoft));
      for (var n = 1; n <= 5; n++) {
        expect(tester.getSize(find.byKey(ValueKey('result-map-$n'))).shortestSide, greaterThanOrEqualTo(48));
      }
      await tester.tap(find.byKey(const ValueKey('result-map-4')));
      await tester.pumpAndSettle();
      expect(tester.widget<ReviewScreen>(find.byType(ReviewScreen)).question, 4);
    });

    testWidgets('a bonus question with a key, answered wrongly, still gave the mark: never shown as wrong', (
      tester,
    ) async {
      final paper = jsonDecode(paperText()) as Map<String, Object?>;
      ((paper['questions']! as List)[1] as Map<String, Object?>)['bonus_reason'] = 'two right options'; // q2: key B
      await open(
        tester,
        () => seedSubmittedExam(
          db,
          attemptId: 'a2',
          startedAt: t0,
          answers: const {'q2': 'C'},
          result: resultText(),
          bundle: jsonEncode(paper),
        ),
      );
      await reveal(tester, find.byKey(const ValueKey('result-map-2')));
      expect(find.bySemanticsLabel('Question 2: Bonus'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('result-map-2')));
      await tester.pumpAndSettle();
      final card = find.byKey(const ValueKey('review-question-2'));
      final number = tester.widget<OptionBubble>(
        find.descendant(of: card, matching: find.byWidgetPredicate((w) => w is OptionBubble && w.label == '2')),
      );
      expect(number.filled, isFalse, reason: 'neither green nor red');
      expect(find.descendant(of: card, matching: find.text('Bonus: everyone gets the mark')), findsOneWidget);
    });
  });

  testWidgets(
    'a correction that arrives while the result is open: the questions and the answers change with the mark',
    (tester) async {
      await open(
        tester,
        () => seedSubmittedExam(
          db,
          attemptId: 'a2',
          startedAt: t0,
          answers: const {'q1': 'A'},
          ownerUid: testUid,
          source: 'server',
          result: resultText(),
        ),
      );
      await reveal(tester, find.byKey(const ValueKey('result-map-1')));
      expect(find.bySemanticsLabel('Question 1: Right'), findsOneWidget);
      final corrected = jsonDecode(paperText(release: 'v2-test')) as Map<String, Object?>;
      ((corrected['questions']! as List).first as Map<String, Object?>)['answer'] = 'C';
      final applied = await tester.runAsync(
        () => ExamStore(db).applyCorrection(
          attemptId: 'a2',
          uid: testUid,
          noteCode: 'DU_A_2025-26',
          release: 'v2-test',
          bundleJson: jsonEncode(corrected),
          resultJson: resultText(mark: '60.50'),
          at: t0,
        ),
      );
      expect(applied, isTrue);
      final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
      container.read(syncRevisionProvider.notifier).bump();
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Question 1: Wrong'), findsOneWidget);
      expect(find.bySemanticsLabel('Question 1: Right'), findsNothing);
    },
  );

  group('subjects and the way on', () {
    testWidgets('each subject: name, mark, a bar of its right answers, the counts in words', (tester) async {
      await open(tester, history([]));
      await reveal(tester, find.byKey(const ValueKey('subject-mark-chemistry')));
      expect(tester.widget<Text>(find.byKey(const ValueKey('subject-mark-physics'))).data, '11.50');
      expect(find.text('12 right, 2 wrong, 1 blank'), findsOneWidget);
      expect(find.byKey(const ValueKey('subject-bar-physics')), findsOneWidget);
    });

    testWidgets('with wrong answers the way on is those; without any, all of them', (tester) async {
      await open(tester, history([]));
      await tester.tap(find.text('See what went wrong'));
      await tester.pumpAndSettle();
      expect(tester.widget<ReviewScreen>(find.byType(ReviewScreen)).filter, ReviewFilter.wrong);
      await tester.pumpWidget(const SizedBox());
      await open(
        tester,
        () => seedSubmittedExam(db, attemptId: 'a2', startedAt: t0, result: resultText(wrong: 0, blank: 24)),
      );
      expect(find.text('See what went wrong'), findsNothing);
      await tester.tap(find.text('See the answers'));
      await tester.pumpAndSettle();
      expect(tester.widget<ReviewScreen>(find.byType(ReviewScreen)).filter, ReviewFilter.all);
    });

    for (final locale in const [Locale('en'), Locale('bn')]) {
      for (final brightness in Brightness.values) {
        testWidgets('360×690 at text 2.0 (${locale.languageCode}, ${brightness.name}): whole, the way on in reach', (
          tester,
        ) async {
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
          tester.view.physicalSize = const Size(360, 690);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final bn = locale.languageCode == 'bn';
          await open(tester, history(['50.00'], demo: true), locale: locale, textScale: 2, demo: true);
          expect(tester.takeException(), isNull);
          expect(find.text(bn ? 'ডেমো' : 'Demo'), findsOneWidget); // on the hero (FR-1.2)
          expect(find.text(bn ? 'নতুন সেরা' : 'New best'), findsOneWidget);
          expect(find.text(bn ? 'ভুলগুলো দেখো' : 'See what went wrong').hitTestable(), findsOneWidget);
          expect(find.byTooltip(bn ? 'হোমে যাও' : 'Go to Home').hitTestable(), findsOneWidget);
          await reveal(tester, find.byKey(const ValueKey('subject-bar-chemistry')));
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
