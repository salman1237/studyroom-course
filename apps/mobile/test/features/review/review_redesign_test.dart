// F095: the review in Redesign 2.0 (D-078): subject chip, number and outcome on one line; your answer and the correct
// one marked with colour, an icon and words on their own tint; the explanation on its violet tint; Report centred.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/router.dart';
import 'package:studyroom_course/app/theme/tokens.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/widgets/app_card.dart';
import 'package:studyroom_course/core/widgets/status_chip.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/exam_fakes.dart';
import '../../helpers/sync_fakes.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 20, 9);
  late AppDatabase db;

  // paperText(): q1 A, q2 B (physics); q3 C, q4 D held (chemistry); q5 bonus, no key (math).
  const answers = {'q1': 'A', 'q2': 'C', 'q4': 'D', 'q5': 'A'};

  Future<void> open(WidgetTester tester, {Locale locale = const Locale('en'), double textScale = 1}) async {
    db = memoryDatabase();
    await tester.runAsync(
      () => seedSubmittedExam(
        db,
        attemptId: 'a2',
        startedAt: t0,
        answers: answers,
        flags: const {'q2'},
        result: resultText(),
        bundle: paperText(
          noteCode: 'DU_A_2025-26',
          language: locale.languageCode,
          explanations: const {'q1': 'Because A.', 'q2': 'B is right because of <b>this</b>.'},
        ),
      ),
    );
    await pumpApp(
      tester,
      locale: locale,
      textScale: textScale,
      database: db,
      token: 'test-token',
      courseApi: FakeCourseApi()..onSubmit = (_) async => throw const CourseApiUnavailable('attempts'),
    );
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).read(routerProvider).go('/review/a2');
    await tester.pumpAndSettle();
  }

  Future<void> reveal(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      150,
      scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first,
    );
    await tester.pumpAndSettle();
  }

  Finder card(String title) => find.ancestor(of: find.text(title), matching: find.byType(AppCard));

  testWidgets('the subject chip and number start the line, the outcome ends it', (tester) async {
    await open(tester);
    await reveal(tester, find.text('Question 2'));
    final box = tester.getRect(card('Question 2'));
    final number = tester.getRect(find.text('Question 2'));
    final subject = find.descendant(of: card('Question 2'), matching: find.text('Physics'));
    final outcome = tester.getRect(find.descendant(of: card('Question 2'), matching: find.byType(StatusChip)));
    expect(tester.getRect(subject).left, lessThan(number.left));
    expect(outcome.right, closeTo(box.right - AppSpacing.lg, 1));
    expect(outcome.center.dy, closeTo(number.center.dy, 4), reason: 'one line');
    // The subject's words in indigo, as in the exam.
    final context = tester.element(subject);
    expect(tester.widget<Text>(subject).style?.color, Theme.of(context).colorScheme.primary);
  });

  testWidgets('your wrong answer: a red tag with a cross and its words; the correct one green with a tick', (
    tester,
  ) async {
    await open(tester);
    await reveal(tester, find.descendant(of: card('Question 2'), matching: find.text('Correct answer')));
    final context = tester.element(find.text('Question 2'));
    final colors = Theme.of(context).extension<AnswerColors>()!;
    final brand = BrandColors.of(context);
    for (final (words, icon, color) in [
      ('Your answer', Icons.close, colors.wrong),
      ('Correct answer', Icons.check, colors.correct),
    ]) {
      final text = find.descendant(of: card('Question 2'), matching: find.text(words));
      expect(tester.widget<Text>(text).style?.color, color, reason: words);
      final tag = find.ancestor(of: text, matching: find.byType(DecoratedBox)).first;
      expect(
        find.descendant(of: tag, matching: find.byIcon(icon)),
        findsOneWidget,
        reason: words,
      );
      final fill = (tester.widget<DecoratedBox>(tag).decoration as BoxDecoration).color;
      expect(fill, Color.alphaBlend(color.withValues(alpha: 0.12), brand.card), reason: '$words on its own tint');
    }
  });

  testWidgets('the explanation sits on its violet-to-indigo tint with an edge; Report is centred', (tester) async {
    await open(tester);
    final box = find.descendant(of: card('Question 1'), matching: find.byKey(const ValueKey('explanation-box')));
    await reveal(tester, box);
    final decoration = tester.widget<DecoratedBox>(box).decoration as BoxDecoration;
    expect(decoration.gradient, isA<LinearGradient>());
    expect(decoration.border, isNotNull);
    expect(find.descendant(of: box, matching: find.text('Because A.')), findsOneWidget);
    final report = find.descendant(of: card('Question 1'), matching: find.byType(TextButton));
    await reveal(tester, report);
    expect(tester.getRect(report).center.dx, closeTo(tester.getRect(card('Question 1')).center.dx, 1));
  });

  for (final locale in const [Locale('en'), Locale('bn')]) {
    for (final brightness in Brightness.values) {
      testWidgets('360×690 at text 2.0 (${locale.languageCode}, ${brightness.name}): every card is whole', (
        tester,
      ) async {
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        tester.view.physicalSize = const Size(360, 690);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await open(tester, locale: locale, textScale: 2);
        final last = locale.languageCode == 'bn' ? 'প্রশ্ন ৫' : 'Question 5';
        await reveal(tester, find.text(last));
        expect(tester.takeException(), isNull);
        final outcome = find.descendant(of: card(last), matching: find.byType(StatusChip));
        expect(tester.getRect(outcome).right, lessThanOrEqualTo(360));
      });
    }
  }
}
