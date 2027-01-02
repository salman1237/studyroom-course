// F040: the review screen (FR-5.2, FR-5.3, Rule E5).
import 'dart:convert';

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/router.dart';
import 'package:studyroom_course/app/routes.dart';
import 'package:studyroom_course/app/theme/icons.dart';
import 'package:studyroom_course/app/theme/tokens.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/content/rules_asset.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/widgets/answer_parts.dart';
import 'package:studyroom_course/core/widgets/option_bubble.dart';
import 'package:studyroom_course/core/widgets/rich_question.dart';
import 'package:studyroom_course/core/widgets/status_chip.dart';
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
      final tryDemo = find.text(locale.languageCode == 'bn' ? 'আগে একটু ঘুরে দেখি' : 'Look around first');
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
      maxScrolls: 80, // at text scale 2.0 the page is long
    );
    await tester.pumpAndSettle();
  }

  /// A semantics label that is [text], or starts with it followed by the content it labels (an option's text).
  Finder label(String text) => find.bySemanticsLabel(RegExp('^${RegExp.escape(text)}(\$|\n)'));

  /// [finder] within question [number]'s own card.
  Finder inQuestion(int number, Finder finder) =>
      find.descendant(of: find.byKey(ValueKey('review-question-$number')), matching: finder);

  group('every question', () {
    testWidgets('right: "Right" with its colour and icon; its option is both your answer and the correct one', (
      tester,
    ) async {
      await open(tester);
      expect(find.text('Your answers'), findsOneWidget);
      expect(find.text(practiceNoteEn), findsOneWidget); // D-095
      await reveal(tester, find.byKey(const ValueKey('review-question-1')));
      expect(find.bySemanticsLabel('Question 1'), findsOneWidget);
      expect(label('Right'), findsOneWidget); // the result screen's word
      expect(find.byIcon(AppIcons.checkCircle), findsWidgets);
      expect(label('Option A, Your answer, Correct answer'), findsOneWidget);
      expect(find.text('Because A.'), findsOneWidget);
    });

    testWidgets('wrong: "Wrong", your option and the correct one both marked, the explanation, and the flag', (
      tester,
    ) async {
      await open(tester);
      await reveal(tester, find.byKey(const ValueKey('review-question-2')));
      await reveal(tester, label('Option B, Correct answer'));
      expect(label('Wrong'), findsOneWidget);
      expect(label('Option C, Your answer'), findsOneWidget);
      expect(label('You flagged this question'), findsOneWidget);
      await reveal(tester, find.textContaining('B is right because of'));
    });

    testWidgets("blank: \"Not answered\", the correct option shown, and no explanation said so", (tester) async {
      await open(tester);
      await reveal(tester, find.byKey(const ValueKey('review-question-3')));
      await reveal(tester, find.text("You left this one blank."));
      expect(label('Blank'), findsWidgets);
      expect(label('Option C, Correct answer'), findsOneWidget);
      expect(find.text('There is no explanation for this question.'), findsWidgets);
    });

    testWidgets('held: "Under review, not scored", your answer shown, no option marked correct, explanation hidden', (
      tester,
    ) async {
      await open(tester);
      await reveal(tester, find.byKey(const ValueKey('review-question-4')));
      await reveal(tester, find.text('No answer is shown as correct until the check is done.'));
      await reveal(tester, find.text('The explanation is hidden until the check is done.'));
      expect(find.textContaining('the printed option is the only one'), findsNothing); // could name the disputed key
      expect(label('Under review, not scored'), findsOneWidget);
      expect(label('Option D, Your answer'), findsOneWidget); // its key is D, but it is held: never shown as correct
      expect(label('Option D, Your answer, Correct answer'), findsNothing);
    });

    testWidgets('bonus: everyone gets the mark, with the reason; no option marked correct', (tester) async {
      await open(tester);
      await reveal(tester, find.byKey(const ValueKey('review-question-5')));
      await reveal(tester, find.text('Why: no correct option'));
      expect(inQuestion(5, label('Bonus: everyone gets the mark')), findsOneWidget);
      expect(inQuestion(5, label('Option A, Your answer')), findsOneWidget);
      expect(inQuestion(5, find.textContaining('Correct answer')), findsNothing);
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
    await reveal(tester, find.byKey(const ValueKey('review-question-2')));
    await reveal(tester, find.text('The explanation is hidden until the check is done.'));
    expect(label('Under review, not scored'), findsOneWidget);
    expect(label('Blank'), findsNothing);
    expect(find.text("You left this one blank."), findsNothing);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 5000));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ChoiceChip, 'Blank (0)'), findsOneWidget);
  });

  testWidgets('a key naming several options: each is marked correct, and the pick among them is right (F104)', (
    tester,
  ) async {
    final paper = jsonDecode(paperText()) as Map<String, Object?>;
    ((paper['questions']! as List)[1] as Map<String, Object?>)['accepted'] = ['B', 'C']; // q2: key B, picked C
    await open(tester, seeding: () => seed(bundle: jsonEncode(paper)));
    await reveal(tester, find.byKey(const ValueKey('review-question-2')));
    await reveal(tester, label('Option C, Your answer, Correct answer'));
    expect(label('Option B, Correct answer'), findsOneWidget);
    expect(label('Wrong'), findsNothing);
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('a five-option question: its E (ঙ on a Bangla paper) is the key and your answer; a four-option one '
        'shows no ঙ (F105, scale $scale)', (tester) async {
      final paper = jsonDecode(paperText(noteCode: 'DU_A_2025-26', language: 'bn')) as Map<String, Object?>;
      final q1 = (paper['questions']! as List).first as Map<String, Object?>;
      final options = q1['options']! as Map<String, Object?>;
      options['E'] = options['A'];
      q1['answer'] = 'E';
      await open(
        tester,
        textScale: scale,
        seeding: () => seedSubmittedExam(
          db,
          attemptId: 'a2',
          startedAt: t0,
          answers: const {'q1': 'E', 'q2': 'C'},
          flags: const {},
          result: resultText(),
          bundle: jsonEncode(paper),
        ),
      );
      await reveal(tester, find.byKey(const ValueKey('review-question-1')));
      await reveal(tester, label('Option ঙ, Your answer, Correct answer'));
      expect(inQuestion(1, label('Option ঘ')), findsOneWidget);
      await reveal(tester, find.byKey(const ValueKey('review-question-2')));
      await reveal(tester, inQuestion(2, label('Option ঘ')));
      // only question 1 has a fifth option
      expect(inQuestion(2, find.bySemanticsLabel(RegExp('^Option ঙ'))), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  for (final (locale, chip, note) in [
    (
      const Locale('en'),
      'Not scored',
      'Figure not available: the figure is only in the original paper, so this '
          'question is not scored.',
    ),
    (
      const Locale('bn'),
      'নম্বর গোনা হয় না',
      'চিত্র নেই: চিত্রটি শুধু মূল প্রশ্নপত্রে আছে, তাই এই প্রশ্নের নম্বর গোনা হয় না।',
    ),
  ]) {
    testWidgets(
      'a question not scored says why, shows no key and hides its explanation (F106, ${locale.languageCode})',
      (tester) async {
        final paper = jsonDecode(paperText(noteCode: 'DU_A_2025-26')) as Map<String, Object?>;
        ((paper['questions']! as List).first as Map<String, Object?>)['not_scored'] = 'figure_missing';
        await open(
          tester,
          locale: locale,
          seeding: () => seed(bundle: jsonEncode(paper)),
        );
        await reveal(tester, find.text(note));
        expect(label(chip), findsOneWidget);
        expect(find.text('Because A.'), findsNothing); // q1's explanation stays hidden
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets("an explanation this build can't read is said so, never \"no explanation\"", (tester) async {
    final paper = jsonDecode(paperText()) as Map<String, Object?>;
    ((paper['questions']! as List).first as Map<String, Object?>)['explanation'] = 42;
    await open(tester, seeding: () => seed(bundle: jsonEncode(paper)));
    await reveal(tester, find.text("This explanation can't be shown in this version of the app."));
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 5000));
    await tester.pumpAndSettle();
    await reveal(tester, find.byKey(const ValueKey('review-question-1')));
    expect(find.byKey(const ValueKey('review-question-1')), findsOneWidget);
  });

  group('filters (FR-5.3)', () {
    testWidgets('all / wrong / not answered / flagged, with their counts; a held question is neither wrong nor blank', (
      tester,
    ) async {
      await open(tester);
      // Wrong: q2 only; the bonus pick (q5, no answer key) is bonus only, never wrong (Q-14, F078).
      for (final chip in ['All (5)', 'Wrong (1)', 'Blank (1)', 'Flagged (1)']) {
        expect(find.widgetWithText(ChoiceChip, chip), findsOneWidget, reason: chip);
      }
      await tester.tap(find.widgetWithText(ChoiceChip, 'Wrong (1)'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('review-question-1')), findsNothing);
      expect(find.byKey(const ValueKey('review-question-2')), findsOneWidget);
      expect(find.byKey(const ValueKey('review-question-4')), findsNothing);
      expect(find.byKey(const ValueKey('review-question-5')), findsNothing); // bonus only: not wrong
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 5000)); // back up to the filters
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Blank (1)'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('review-question-3')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('review-question-4')),
        findsNothing,
      ); // held, though answered: not "not answered"
      await tester.tap(find.widgetWithText(ChoiceChip, 'Flagged (1)'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('review-question-2')), findsOneWidget);
      expect(find.byKey(const ValueKey('review-question-3')), findsNothing);
    });

    testWidgets('by subject, counts within it, together with the outcome filter', (tester) async {
      await open(tester);
      await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Chemistry')); // the subjects scroll sideways
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Chemistry'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ChoiceChip, 'All (2)'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Wrong (0)'), findsOneWidget);
      expect(find.byKey(const ValueKey('review-question-3')), findsOneWidget);
      expect(find.byKey(const ValueKey('review-question-1')), findsNothing);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Wrong (0)'));
      await tester.pumpAndSettle();
      expect(find.text('No question falls into this part.'), findsOneWidget);
      await tester.tap(find.text('See all questions'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ChoiceChip, 'All (5)'), findsOneWidget);
      expect(find.byKey(const ValueKey('review-question-1')), findsOneWidget);
    });

    testWidgets('?subject=physics opens on that subject', (tester) async {
      await open(tester, location: Routes.review('a2', subject: 'physics'));
      expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Physics')).selected, isTrue);
      expect(find.widgetWithText(ChoiceChip, 'All (2)'), findsOneWidget);
      await reveal(tester, find.byKey(const ValueKey('review-question-2')));
      expect(find.byKey(const ValueKey('review-question-3')), findsNothing);
    });

    testWidgets('a filter change goes back to the top of the list', (tester) async {
      usePhone(tester, height: 700);
      await open(tester);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -15)); // the filters still show
      await tester.pumpAndSettle();
      expect(tester.state<ScrollableState>(find.byType(Scrollable).first).position.pixels, greaterThan(0));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Flagged (1)'));
      await tester.pumpAndSettle();
      expect(tester.state<ScrollableState>(find.byType(Scrollable).first).position.pixels, 0);
    });

    testWidgets('?filter=wrong opens it filtered; an unknown filter or subject shows everything', (tester) async {
      await open(tester, location: Routes.review('a2', filter: 'wrong'));
      expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Wrong (1)')).selected, isTrue);
      expect(find.byKey(const ValueKey('review-question-1')), findsNothing);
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
      expect(find.text('উত্তর দেখা'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'সব (৫)'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'ভুল (১)'), findsOneWidget);
      await reveal(tester, find.byKey(const ValueKey('review-question-1')));
      expect(find.bySemanticsLabel('প্রশ্ন ১'), findsOneWidget);
      expect(label('সঠিক'), findsOneWidget);
      expect(label('অপশন ক, তোমার উত্তর, সঠিক উত্তর'), findsOneWidget);
    });
  });

  group('states and ways in', () {
    testWidgets('from the result screen: "See what went wrong" opens the wrong ones, and back', (tester) async {
      await open(tester, location: Routes.result('a2'));
      await tester.tap(find.text('See what went wrong'));
      await tester.pumpAndSettle();
      expect(find.byType(ReviewScreen), findsOneWidget);
      expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Wrong (1)')).selected, isTrue);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(ResultScreen), findsOneWidget);
    });

    testWidgets('?question=4 opens at that question, with the earlier ones above it', (tester) async {
      await open(tester, location: Routes.review('a2', question: 4));
      final fourth = find.byKey(const ValueKey('review-question-4'));
      final top = tester.getTopLeft(find.byType(CustomScrollView)).dy;
      expect(tester.getTopLeft(fourth).dy, closeTo(top, 1), reason: 'at the top of the list');
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 5000));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ChoiceChip, 'All (5)'), findsOneWidget, reason: 'the filters are above');
      expect(find.byKey(const ValueKey('review-question-1')), findsOneWidget);
      await reveal(tester, find.byKey(const ValueKey('review-question-5')));
      await open(tester, location: '/review/a2?question=99'); // not in this paper: from the top
      expect(find.widgetWithText(ChoiceChip, 'All (5)'), findsOneWidget);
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
      expect(find.text('See the answers'), findsNothing);
      expect(find.text('See what went wrong'), findsNothing);
      // With nothing to review, the way home is the main button.
      await reveal(tester, find.widgetWithText(FilledButton, 'Go to Home'));
      expect(find.widgetWithText(OutlinedButton, 'Go to Home'), findsNothing);
    });

    testWidgets('no such attempt: said, with a way home', (tester) async {
      await open(tester, location: '/review/nope');
      expect(find.text("This result isn't on this phone."), findsOneWidget);
      expect(find.text('Go to Home'), findsOneWidget);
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
        final title = find.text(locale.languageCode == 'bn' ? 'উত্তর দেখা' : 'Your answers');
        expect(tester.renderObject<RenderParagraph>(title).didExceedMaxLines, isFalse);
        expect(find.text(locale.languageCode == 'bn' ? 'ডেমো' : 'Demo'), findsOneWidget);
        await reveal(tester, find.byKey(const ValueKey('review-question-5')));
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('the new look (F069)', () {
    /// The part of the page with question [title] ("Question 2").
    Finder card(String title) => find.byKey(ValueKey('review-question-${title.split(' ').last}'));

    /// The bubble with [letter] among [title]'s options.
    OptionBubble bubble(WidgetTester tester, String title, String letter) => tester.widget<OptionBubble>(
      find.descendant(
        of: find.descendant(of: card(title), matching: find.byType(AnswerOption)),
        matching: find.byWidgetPredicate((w) => w is OptionBubble && w.label == letter),
      ),
    );

    double contrast(Color a, Color b) {
      final (l1, l2) = (a.computeLuminance(), b.computeLuminance());
      return (l1 > l2 ? l1 + 0.05 : l2 + 0.05) / (l1 > l2 ? l2 + 0.05 : l1 + 0.05);
    }

    for (final brightness in Brightness.values) {
      testWidgets(
        'letters: your wrong answer filled red, the correct one green, the rest outlined (${brightness.name})',
        (tester) async {
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
          await open(tester);
          await reveal(tester, find.descendant(of: card('Question 2'), matching: find.text('D')));
          final colors = brightness == Brightness.dark ? AnswerColors.dark : AnswerColors.light;
          expect(bubble(tester, 'Question 2', 'C').fill, colors.wrongFill); // yours
          expect(bubble(tester, 'Question 2', 'B').fill, colors.correctFill);
          expect(bubble(tester, 'Question 2', 'A').filled, isFalse);
          // The letter reads on its filled bubble (NFR-A3).
          for (final letter in ['B', 'C']) {
            final b = bubble(tester, 'Question 2', letter);
            expect(contrast(b.onFill!, b.fill!), greaterThanOrEqualTo(4.5), reason: letter);
          }
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets('the outcome is a chip with its icon and words; held is amber, your flag grey, never the same', (
      tester,
    ) async {
      await open(tester);
      await reveal(tester, find.byKey(const ValueKey('review-question-2')));
      final wrong = tester.widget<StatusChip>(
        find.descendant(of: card('Question 2'), matching: find.byType(StatusChip)),
      );
      expect((wrong.label, wrong.tone, wrong.icon), ('Wrong', ChipTone.danger, AppIcons.wrongCircle));
      final flag = tester.widget<Icon>(find.descendant(of: card('Question 2'), matching: find.byIcon(AppIcons.flag)));
      await reveal(tester, find.byKey(const ValueKey('review-question-4')));
      final held = tester.widget<StatusChip>(
        find.descendant(of: card('Question 4'), matching: find.byType(StatusChip)),
      );
      expect((held.tone, held.icon), (ChipTone.warning, AppIcons.info));
      expect(flag.color, isNot(AnswerColors.light.held));
      expect(flag.color, AppPalette.mutedLight);
    });

    testWidgets('no question text is bold: bold maths could read as a vector', (tester) async {
      await open(tester);
      await reveal(tester, find.text('Because A.'));
      final texts = tester.widgetList<RichQuestion>(
        find.descendant(of: card('Question 1'), matching: find.byType(RichQuestion)),
      );
      expect(texts, isNotEmpty);
      for (final text in texts) {
        expect((text.style?.fontWeight ?? FontWeight.normal).value, lessThanOrEqualTo(FontWeight.w500.value));
      }
    });

    testWidgets('the explanation sits in its own tinted box with its heading', (tester) async {
      await open(tester);
      await reveal(tester, find.text('Because A.'));
      final box = find.ancestor(of: find.text('Because A.'), matching: find.byKey(const ValueKey('explanation-box')));
      expect(box, findsOneWidget);
      expect(find.descendant(of: box, matching: find.text('Explanation')), findsOneWidget);
      expect(find.descendant(of: box, matching: find.byIcon(AppIcons.lightbulb)), findsOneWidget);
    });

    testWidgets('filters are pills: the chosen one filled with the primary colour, no tick', (tester) async {
      await open(tester);
      final all = tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'All (5)'));
      final wrong = tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Wrong (1)'));
      final primary = Theme.of(tester.element(find.byType(ReviewScreen))).colorScheme.primary;
      expect(all.selected, isTrue);
      expect(all.showCheckmark, isFalse);
      expect(all.color!.resolve({WidgetState.selected}), primary);
      expect(wrong.selected, isFalse);
      expect(wrong.color!.resolve({}), isNot(primary));
      // At least 48 dp to tap.
      expect(tester.getSize(find.widgetWithText(ChoiceChip, 'Wrong (1)')).height, greaterThanOrEqualTo(48));
    });

    testWidgets('at text scale 2.0 the letter and the tag icons grow with the words', (tester) async {
      tester.view.physicalSize = const Size(360, 690);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await open(tester, textScale: 2);
      final letter = find.descendant(of: card('Question 2'), matching: find.text('B'));
      await reveal(tester, letter);
      final circle = tester.getSize(find.ancestor(of: letter, matching: find.byType(OptionBubble)).first);
      expect(circle.width, 92); // 46, doubled
      expect(tester.getSize(letter).height, greaterThan(circle.height / 3)); // not a speck in a big ring
      final tick = find.descendant(of: card('Question 2'), matching: find.byIcon(AppIcons.check));
      expect(tester.getSize(tick).height, 32); // the tag's 16 dp icon (F095), doubled
    });

    testWidgets('dark mode at text scale 2.0: nothing overflows', (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      tester.view.physicalSize = const Size(360, 690);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await open(tester, textScale: 2);
      await reveal(tester, find.byKey(const ValueKey('review-question-5')));
      expect(tester.takeException(), isNull);
    });
  });
}
