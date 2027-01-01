// F095: the review in Redesign 2.0 (D-078): subject chip, number and outcome on one line; your answer and the correct
// one marked with colour, an icon and words on their own tint; the explanation on its violet tint; Report centred.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/router.dart';
import 'package:studyroom_course/app/theme/icons.dart';
import 'package:studyroom_course/app/theme/tokens.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/subjects/subject_look.dart';
import 'package:studyroom_course/core/widgets/answer_parts.dart';
import 'package:studyroom_course/core/widgets/option_bubble.dart';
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

  /// The part of the page with question [title] ("Question 2").
  Finder card(String title) => find.byKey(ValueKey('review-question-${title.split(' ').last}'));

  testWidgets("the number in a bubble of its outcome's colour, the subject in its own, the outcome at the end", (
    tester,
  ) async {
    await open(tester);
    await reveal(tester, card('Question 2'));
    final box = tester.getRect(card('Question 2'));
    final number = find.descendant(
      of: card('Question 2'),
      matching: find.byWidgetPredicate((w) => w is OptionBubble && w.label == '2'),
    );
    final subject = find.descendant(of: card('Question 2'), matching: find.text('Physics'));
    final outcome = tester.getRect(find.descendant(of: card('Question 2'), matching: find.byType(StatusChip)));
    expect(tester.widget<OptionBubble>(number).fill, AnswerColors.light.wrongFill);
    expect(tester.getRect(number).right, lessThan(tester.getRect(subject).left));
    expect(outcome.right, closeTo(box.right, 1));
    expect(outcome.center.dy, closeTo(tester.getRect(number).center.dy, 4), reason: 'one line');
    expect(tester.widget<Text>(subject).style?.color, SubjectLook.physics.colors(tester.element(subject)).text);
  });

  testWidgets('your wrong answer: red with a cross and its words; the correct one green with a tick', (tester) async {
    await open(tester);
    await reveal(tester, find.descendant(of: card('Question 2'), matching: find.text('Correct answer')));
    const colors = AnswerColors.light;
    for (final (words, icon, color, soft) in [
      ('Your answer', AppIcons.close, colors.wrong, colors.wrongSoft),
      ('Correct answer', AppIcons.check, colors.correct, colors.correctSoft),
    ]) {
      final text = find.descendant(of: card('Question 2'), matching: find.text(words));
      expect(tester.widget<Text>(text).style?.color, color, reason: words);
      final option = find.ancestor(of: text, matching: find.byType(AnswerOption));
      expect(
        find.descendant(of: option, matching: find.byIcon(icon)),
        findsOneWidget,
        reason: words,
      );
      final ground = tester.widget<Material>(find.descendant(of: option, matching: find.byType(Material)).first);
      expect(ground.color, soft, reason: '$words on its soft ground');
    }
  });

  testWidgets("the explanation sits on its subject's soft colour", (tester) async {
    await open(tester);
    final box = find.descendant(of: card('Question 1'), matching: find.byKey(const ValueKey('explanation-box')));
    await reveal(tester, box);
    final decoration = tester.widget<DecoratedBox>(box).decoration as BoxDecoration;
    expect(decoration.color, SubjectLook.physics.colors(tester.element(box)).soft);
    expect(find.descendant(of: box, matching: find.text('Because A.')), findsOneWidget);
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
        const last = 'Question 5';
        await reveal(tester, card(last));
        expect(tester.takeException(), isNull);
        final outcome = find.descendant(of: card(last), matching: find.byType(StatusChip));
        expect(tester.getRect(outcome).right, lessThanOrEqualTo(360));
      });
    }
  }
}
