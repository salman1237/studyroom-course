// F040: the review screen (FR-5.2, FR-5.3, Rule E5).
import 'dart:convert';

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/router.dart';
import 'package:studyroom_course/app/routes.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/content/rules_asset.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/domain/grading.dart' show GradingError;
import 'package:studyroom_course/features/result/presentation/result_screen.dart';
import 'package:studyroom_course/features/review/presentation/review_screen.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/exam_fakes.dart';
import '../../helpers/sync_fakes.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 20, 9);
  late AppDatabase db;

  // paperText(): q1 A, q2 B (physics); q3 C, q4 D held (chemistry); q5 bonus, no key (math).
  const answers = {'q1': 'A', 'q2': 'C', 'q4': 'D', 'q5': 'A'}; // right, wrong, (q3 blank), held, bonus
  const flags = {'q2'};

  Future<void> seed({String? bundle, String language = 'en'}) => seedSubmittedExam(
    db,
    attemptId: 'a2',
    startedAt: t0,
    answers: answers,
    flags: flags,
    result: resultText(),
    bundle:
        bundle ??
        paperText(
          noteCode: 'DU_A_2025-26',
          language: language,
          explanations: const {
            'q1': 'Because A.',
            'q2': 'B is right because of <b>this</b>.',
            'q4': 'D, because the printed option is the only one.',
          },
        ),
  );

  Future<void> open(
    WidgetTester tester, {
    String location = '/review/a2',
    Locale locale = const Locale('en'),
    double textScale = 1,
    bool demo = false,
    Future<void> Function()? seeding,
    List<Override> extra = const [],
  }) async {
    db = memoryDatabase();
    await tester.runAsync(seeding ?? seed);
    await pumpApp(
      tester,
      locale: locale,
      textScale: textScale,
      database: db,
      token: demo ? null : 'test-token',
      courseApi: FakeCourseApi()..onSubmit = (_) async => throw const CourseApiUnavailable('attempts'),
      overrides: extra,
    );
    if (demo) {
      final tryDemo = find.text(locale.languageCode == 'bn' ? 'ডেমো চালু করুন' : 'Try the demo');
      await tester.ensureVisible(tryDemo);
      await tester.tap(tryDemo);
      await tester.pumpAndSettle();
    }
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).read(routerProvider).go(location);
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

  /// A semantics label that is [text], or starts with it followed by the content it labels (an option's text).
  Finder label(String text) => find.bySemanticsLabel(RegExp('^${RegExp.escape(text)}(\$|\n)'));

  group('every question', () {
    testWidgets('right: "Right" with its colour and icon; its option is both your answer and the correct one', (
      tester,
    ) async {
      await open(tester);
      expect(find.text('Review answers'), findsOneWidget);
      expect(find.text('Test University admission test DU_A_2025-26'), findsOneWidget); // the source (Rule A4)
      await reveal(tester, find.text('Question 1'));
      expect(label('Right'), findsOneWidget); // the result screen's word
      expect(find.byIcon(Icons.check_circle), findsWidgets);
      expect(label('Option A, Your answer, Correct answer'), findsOneWidget);
      expect(find.text('Because A.'), findsOneWidget);
    });

    testWidgets('wrong: "Wrong", your option and the correct one both marked, the explanation, and the flag', (
      tester,
    ) async {
      await open(tester);
      await reveal(tester, find.text('Question 2'));
      await reveal(tester, label('Option B, Correct answer'));
      expect(label('Wrong'), findsOneWidget);
      expect(label('Option C, Your answer'), findsOneWidget);
      expect(label('You flagged this question'), findsOneWidget);
      await reveal(tester, find.textContaining('B is right because of'));
    });

    testWidgets("blank: \"Not answered\", the correct option shown, and no explanation said so", (tester) async {
      await open(tester);
      await reveal(tester, find.text('Question 3'));
      await reveal(tester, find.text("You didn't answer this question."));
      expect(label('Not answered'), findsWidgets);
      expect(label('Option C, Correct answer'), findsOneWidget);
      expect(find.text('There is no explanation for this question.'), findsWidgets);
    });

    testWidgets('held: "Under review, not scored", your answer shown, no option marked correct, explanation hidden', (
      tester,
    ) async {
      await open(tester);
      await reveal(tester, find.text('Question 4'));
      await reveal(tester, find.text('No answer is shown as correct while this question is under review.'));
      await reveal(tester, find.text('The explanation is hidden while this question is under review.'));
      expect(find.textContaining('the printed option is the only one'), findsNothing); // could name the disputed key
      expect(label('Under review, not scored'), findsOneWidget);
      expect(label('Option D, Your answer'), findsOneWidget); // its key is D, but it is held: never shown as correct
      expect(label('Option D, Your answer, Correct answer'), findsNothing);
    });

    testWidgets('bonus: everyone gets the mark, with the reason; no option marked correct', (tester) async {
      await open(tester);
      await reveal(tester, find.text('Question 5'));
      await reveal(tester, find.text('Why: no correct option'));
      expect(label('Bonus question: everyone gets the mark'), findsOneWidget);
      expect(label('Option A, Your answer'), findsOneWidget);
      expect(find.textContaining('Correct answer'), findsNothing);
    });
  });

  testWidgets("held and left blank: still \"Under review\", never \"Not answered\" or \"You didn't answer\"", (
    tester,
  ) async {
    await open(
      tester,
      seeding: () => seedSubmittedExam(
        db,
        attemptId: 'a2',
        startedAt: t0,
        answers: const {'q1': 'A'},
        result: resultText(),
        bundle: paperText(
          questions: const [('q1', 'physics', 'A', false, false), ('h1', 'physics', null, true, false)],
        ),
      ),
    );
    await reveal(tester, find.text('Question 2'));
    await reveal(tester, find.text('The explanation is hidden while this question is under review.'));
    expect(label('Under review, not scored'), findsOneWidget);
    expect(label('Not answered'), findsNothing);
    expect(find.text("You didn't answer this question."), findsNothing);
    await tester.drag(find.byType(ListView), const Offset(0, 5000));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ChoiceChip, 'Not answered (0)'), findsOneWidget);
  });

  testWidgets("an explanation this build can't read is said so, never \"no explanation\"", (tester) async {
    final paper = jsonDecode(paperText()) as Map<String, Object?>;
    ((paper['questions']! as List).first as Map<String, Object?>)['explanation'] = 42;
    await open(tester, seeding: () => seed(bundle: jsonEncode(paper)));
    await reveal(tester, find.text("This explanation can't be shown in this version of the app."));
    await tester.drag(find.byType(ListView), const Offset(0, 5000));
    await tester.pumpAndSettle();
    await reveal(tester, find.text('Question 1'));
    expect(find.text('Question 1'), findsOneWidget);
  });

  group('filters (FR-5.3)', () {
    testWidgets('all / wrong / not answered / flagged, with their counts; a held question is neither wrong nor blank', (
      tester,
    ) async {
      await open(tester);
      // Wrong: q2, and the bonus pick (counted wrong until Q-14 is answered, as on the result screen).
      for (final chip in ['All (5)', 'Wrong (2)', 'Not answered (1)', 'Flagged (1)']) {
        expect(find.widgetWithText(ChoiceChip, chip), findsOneWidget, reason: chip);
      }
      await tester.tap(find.widgetWithText(ChoiceChip, 'Wrong (2)'));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('Question 5'));
      expect(find.text('Question 1'), findsNothing);
      expect(find.text('Question 2'), findsOneWidget);
      expect(find.text('Question 4'), findsNothing);
      await tester.drag(find.byType(ListView), const Offset(0, 5000)); // back up to the filters
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Not answered (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Question 3'), findsOneWidget);
      expect(find.text('Question 4'), findsNothing); // held, though answered: not "not answered"
      await tester.tap(find.widgetWithText(ChoiceChip, 'Flagged (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Question 2'), findsOneWidget);
      expect(find.text('Question 3'), findsNothing);
    });

    testWidgets('by subject, counts within it, together with the outcome filter', (tester) async {
      await open(tester);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Chemistry'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ChoiceChip, 'All (2)'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Wrong (0)'), findsOneWidget);
      expect(find.text('Question 3'), findsOneWidget);
      expect(find.text('Question 1'), findsNothing);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Wrong (0)'));
      await tester.pumpAndSettle();
      expect(find.text('No questions match this filter.'), findsOneWidget);
      await tester.tap(find.text('Show all questions'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ChoiceChip, 'All (5)'), findsOneWidget);
      expect(find.text('Question 1'), findsOneWidget);
    });

    testWidgets('?subject=physics opens on that subject', (tester) async {
      await open(tester, location: Routes.review('a2', subject: 'physics'));
      expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Physics')).selected, isTrue);
      expect(find.widgetWithText(ChoiceChip, 'All (2)'), findsOneWidget);
      await reveal(tester, find.text('Question 2'));
      expect(find.text('Question 3'), findsNothing);
    });

    testWidgets('a filter change goes back to the top of the list', (tester) async {
      await open(tester);
      await tester.drag(find.byType(ListView), const Offset(0, -120));
      await tester.pumpAndSettle();
      expect(tester.state<ScrollableState>(find.byType(Scrollable).first).position.pixels, greaterThan(0));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Flagged (1)'));
      await tester.pumpAndSettle();
      expect(tester.state<ScrollableState>(find.byType(Scrollable).first).position.pixels, 0);
    });

    testWidgets('?filter=wrong opens it filtered; an unknown filter or subject shows everything', (tester) async {
      await open(tester, location: Routes.review('a2', filter: 'wrong'));
      expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Wrong (2)')).selected, isTrue);
      expect(find.text('Question 1'), findsNothing);
      await open(tester, location: '/review/a2?filter=nonsense&subject=astrology');
      expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'All (5)')).selected, isTrue);
      expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'All subjects')).selected, isTrue);
    });
  });

  group('in Bangla', () {
    testWidgets("the paper's letters, Bangla digits and words", (tester) async {
      await open(
        tester,
        locale: const Locale('bn'),
        seeding: () => seed(language: 'bn'),
      );
      expect(find.text('উত্তর পর্যালোচনা'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'সব (৫)'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'ভুল (২)'), findsOneWidget);
      await reveal(tester, find.text('প্রশ্ন ১'));
      expect(label('সঠিক'), findsOneWidget);
      expect(label('অপশন ক, আপনার উত্তর, সঠিক উত্তর'), findsOneWidget);
    });
  });

  group('states and ways in', () {
    testWidgets('from the result screen: "Review answers", and back to the result', (tester) async {
      await open(tester, location: Routes.result('a2'));
      await reveal(tester, find.text('Review answers'));
      await tester.tap(find.text('Review answers'));
      await tester.pumpAndSettle();
      expect(find.byType(ReviewScreen), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(ResultScreen), findsOneWidget);
    });

    testWidgets("a paper this build can't read: said, no retry, and the result has no review button", (tester) async {
      await open(tester, seeding: () => seed(bundle: '{"schema": 9}'));
      expect(find.text("This paper can't be shown on this phone."), findsOneWidget);
      expect(find.text('Try again'), findsNothing);
      await open(
        tester,
        location: Routes.result('a2'),
        seeding: () => seed(bundle: '{"schema": 9}'),
      );
      expect(find.text('Review answers'), findsNothing);
    });

    testWidgets('no such attempt: said, with a way home', (tester) async {
      await open(tester, location: '/review/nope');
      expect(find.text("This result isn't on this phone."), findsOneWidget);
      expect(find.text('Back to Course home'), findsOneWidget);
    });

    testWidgets("the engine refuses to grade it: said, no retry (trying again can't help)", (tester) async {
      await open(tester, extra: [gradingRulesProvider.overrideWith((ref) async => throw const GradingError('broken'))]);
      expect(find.text("This paper can't be shown on this phone."), findsOneWidget);
      expect(find.text('Try again'), findsNothing);
    });

    testWidgets("the rules can't be read: an error with Try again", (tester) async {
      await open(
        tester,
        extra: [gradingRulesProvider.overrideWith((ref) async => throw const FormatException('broken'))],
      );
      expect(find.text("The questions couldn't be shown. Try again."), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
    });

    for (final locale in const [Locale('en'), Locale('bn')]) {
      testWidgets('text scale 2.0 on 360×690 in the demo (${locale.languageCode}): nothing overflows, title whole, '
          'every question reachable', (tester) async {
        tester.view.physicalSize = const Size(360, 690);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await open(
          tester,
          locale: locale,
          textScale: 2,
          demo: true,
          seeding: () => seedSubmittedExam(
            db,
            attemptId: 'a2',
            startedAt: t0,
            demo: true,
            answers: answers,
            flags: flags,
            result: resultText(),
            bundle: paperText(noteCode: 'DU_A_2025-26', language: locale.languageCode),
          ),
        );
        expect(tester.takeException(), isNull);
        final title = find.text(locale.languageCode == 'bn' ? 'উত্তর পর্যালোচনা' : 'Review answers');
        expect(tester.renderObject<RenderParagraph>(title).didExceedMaxLines, isFalse);
        expect(find.text(locale.languageCode == 'bn' ? 'ডেমো' : 'Demo'), findsOneWidget);
        await reveal(tester, find.text(locale.languageCode == 'bn' ? 'প্রশ্ন ৫' : 'Question 5'));
        expect(tester.takeException(), isNull);
      });
    }
  });
}
