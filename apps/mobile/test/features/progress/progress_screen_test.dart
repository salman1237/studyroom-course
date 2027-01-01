// F042: the Progress screen in EN and BN with fake courses and activity: a new student's first step, readiness (an
// estimate) and its inputs, the weakest subject only after 10 answers with Practise, accuracy by subject, each
// paper's mocks with best and last, offline, errors, loading, and text scale 2.0 on a 360×690 phone.
import 'dart:async';
import 'dart:ui' show AccessibilityFeatures;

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
import 'package:studyroom_course/core/widgets/fill_bar.dart';
import 'package:studyroom_course/core/widgets/pill_button.dart';
import 'package:studyroom_course/core/widgets/bubble_message.dart';
import 'package:studyroom_course/core/bubbles/bubble_field.dart';
import 'package:studyroom_course/app/theme/sheet.dart';
import 'package:studyroom_course/features/practice/presentation/practice_screen.dart';
import 'package:studyroom_course/features/progress/presentation/answer_calendar.dart';
import 'package:flutter/foundation.dart';
import 'package:studyroom_course/core/widgets/sheet_hero.dart';
import 'package:studyroom_course/core/widgets/status_chip.dart';
import 'package:studyroom_course/domain/exact.dart';
import 'package:studyroom_course/features/course_home/domain/home.dart';
import 'package:studyroom_course/features/leaderboard/presentation/leaderboard_screen.dart';
import 'package:studyroom_course/features/onboarding/presentation/target_screen.dart';
import 'package:studyroom_course/features/reminders/data/streak_data.dart';
import 'package:studyroom_course/features/reminders/domain/streak.dart';
import 'package:studyroom_course/features/result/presentation/result_screen.dart';

import '../../helpers/activity_fakes.dart';
import '../../helpers/app_harness.dart';
import '../../helpers/papers_fakes.dart';

MockRecord mock(String noteCode, int day, String percent, String mark, {String? id}) => MockRecord(
  attemptId: id ?? '$noteCode-$day',
  noteCode: noteCode,
  percent: Exact.tryParse(percent)!,
  mark: Exact.tryParse(mark),
  submittedAt: DateTime.utc(2026, 12, day),
);

/// 3 mocks (60, 70, 65 → A 65.0), coverage 40, 150 minutes: 0.6·65 + 0.3·40 + 0.1·50 = 56.
/// Physics 4 of 10 right (the weakest), chemistry 9 of 12, biology 1 of 2 (too few answers to be named).
CourseActivity activityWithMocks() => CourseActivity(
  mocks: [
    mock('DU_A_2025-26', 1, '60.0', '36.00'),
    mock('DU_A_2025-26', 2, '70.0', '42.00', id: 'best'),
    mock('DU_A_2024-25', 3, '65.0', '-2.50', id: 'older-last'),
  ],
  coveragePercent: Exact.integer(40),
  minutesLast7Days: 150,
  subjects: const [
    SubjectTally(subject: 'biology', right: 1, wrong: 1),
    SubjectTally(subject: 'chemistry', right: 9, wrong: 3),
    SubjectTally(subject: 'physics', right: 4, wrong: 6),
  ],
);

/// Text with a Latin digit, the brand name "Campus365" apart.
final latinDigits = find.byWidgetPredicate(
  (w) => w is Text && RegExp('[0-9]').hasMatch((w.data ?? '').replaceAll('Campus365', '')),
);

void main() {
  late FakePapersRepository papers;
  late FakeActivity activity;

  setUp(() {
    papers = FakePapersRepository();
    activity = FakeActivity(activityWithMocks());
  });

  Future<void> open(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    double textScale = 1,
    DateTime Function()? clock,
    List<Override> overrides = const [],
  }) async {
    await tester.pumpWidget(const SizedBox()); // a fresh app when a test opens it again
    await pumpApp(
      tester,
      locale: locale,
      textScale: textScale,
      papers: papers,
      activity: activity,
      clock: clock,
      overrides: overrides,
    );
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).read(routerProvider).go(Routes.progress);
    await tester.pumpAndSettle();
  }

  String location(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(Scaffold).first))
          .read(routerProvider)
          .routerDelegate
          .currentConfiguration
          .uri
          .toString();

  /// [text] written in bubbles on the sheet.
  Finder written(String text) => find.byWidgetPredicate(
    (w) => w is BubbleField && listEquals(w.rows, writeBubbles(text, width: 20)),
    description: '"$text" in bubbles',
  );

  Future<void> reveal(WidgetTester tester, Finder finder) async {
    final down = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);
    for (var i = 0; i < 40 && finder.evaluate().isEmpty; i++) {
      await tester.drag(down.last, const Offset(0, -200));
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(finder.first);
    await tester.pumpAndSettle();
  }

  group('a new student (FR-7.4)', () {
    testWidgets('the first step on an empty sheet, not empty charts; Take your first mock opens Past papers', (
      tester,
    ) async {
      activity.value = CourseActivity.none;
      await open(tester);
      expect(find.text('Your sheet fills up here'), findsOneWidget);
      expect(find.textContaining('After one mock you see how ready you are'), findsOneWidget);
      expect(find.text('By subject'), findsNothing);
      expect(find.byType(AnswerCalendar), findsNothing);
      expect(find.byKey(const Key('readiness-inputs')), findsNothing);
      await tester.tap(find.text('Take your first mock'));
      await tester.pumpAndSettle();
      expect(location(tester), Routes.papers);
    });
  });

  group('with mocks and answers', () {
    testWidgets('readiness is an estimate, with its inputs (FR-7.2)', (tester) async {
      await open(tester);
      expect(written('56'), findsOneWidget);
      expect(find.bySemanticsLabel('Readiness estimate: 56 out of 100'), findsOneWidget);
      expect(find.text('ready, out of 100'), findsOneWidget);
      expect(find.bySemanticsLabel('65.0%, average of the last 3 mocks'), findsOneWidget);
      expect(find.bySemanticsLabel('40.0%, questions right at least once'), findsOneWidget);
      expect(find.bySemanticsLabel('150, minutes in 7 days'), findsOneWidget);
      expect(find.textContaining('An estimate from your own mocks'), findsOneWidget);
      expect(find.textContaining('Not a forecast of your admission result.'), findsOneWidget);
    });

    testWidgets('the weakest subject after 10 answers; a tap practises it (FR-7.3)', (tester) async {
      await open(tester);
      final card = find.byKey(const Key('weakest-card'));
      await reveal(tester, card);
      expect(find.text('Your weakest'), findsOneWidget);
      expect(find.descendant(of: card, matching: find.text('Physics')), findsOneWidget);
      expect(find.descendant(of: card, matching: find.text('40.0% right of 10 answers')), findsOneWidget);
      await tester.tap(card);
      await tester.pumpAndSettle();
      expect(find.byType(PracticeScreen), findsOneWidget);
    });

    testWidgets('no subject with 10 answers yet: says when it will be named', (tester) async {
      activity.value = CourseActivity(
        mocks: [mock('DU_A_2025-26', 1, '60.0', '36.00')],
        subjects: const [SubjectTally(subject: 'physics', right: 0, wrong: 9)],
      );
      await open(tester);
      await reveal(tester, find.text('Your weakest subject is shown here once a subject has 10 answers.'));
      expect(find.byKey(const Key('weakest-card')), findsNothing);
    });

    testWidgets('accuracy by subject (FR-7.1)', (tester) async {
      await open(tester);
      await reveal(tester, find.text('By subject'));
      await reveal(tester, find.text('9 right of 12 answers'));
      final subjects = find.byKey(const Key('subjects-card'));
      expect(find.descendant(of: subjects, matching: find.text('Chemistry')), findsOneWidget);
      expect(find.text('1 right of 2 answers'), findsOneWidget); // biology: listed, never named weakest
      expect(find.text('4 right of 10 answers'), findsOneWidget);
      expect(tester.widget<Text>(find.byKey(const Key('progress-percent-chemistry'))).data, '75.0%');
      expect(tester.widget<Text>(find.byKey(const Key('progress-percent-biology'))).data, '50.0%');
      expect(tester.widget<Text>(find.byKey(const Key('progress-percent-physics'))).data, '40.0%');
      expect(find.bySemanticsLabel(RegExp(r'^Chemistry\n75\.0%\n9 right of 12 answers$')), findsOneWidget);
    });

    testWidgets('mocks: the count, each paper with its best and last, the latest paper first (FR-7.1)', (tester) async {
      await open(tester);
      await reveal(tester, find.text('3 mocks'));
      expect(find.bySemanticsLabel('Your last 3 mocks, oldest first: 60.0%, 70.0%, 65.0%'), findsOneWidget);
      await reveal(tester, find.text('Last: 42.00 (70.0%)'));
      final older = find.text('2024–25 admission test');
      final newer = find.text('2025–26 admission test');
      expect(tester.getTopLeft(older).dy, lessThan(tester.getTopLeft(newer).dy)); // mocked most recently first
      expect(find.text('Bangla version · 2 mocks'), findsOneWidget);
      expect(find.text('Best: 42.00 (70.0%)'), findsOneWidget);
      expect(find.text('Best: \u22122.50 (65.0%)'), findsOneWidget); // a real minus sign
      expect(find.text('Last: \u22122.50 (65.0%)'), findsOneWidget);
    });

    testWidgets("a paper's row opens its latest mock, not its best, and says so", (tester) async {
      final semantics = tester.ensureSemantics();
      activity.value = CourseActivity(
        mocks: [
          mock('DU_A_2025-26', 1, '70.0', '42.00', id: 'best'),
          mock('DU_A_2025-26', 2, '50.0', '30.00', id: 'last'),
        ],
      );
      await open(tester);
      final row = find.byKey(const ValueKey('progress-set-DU_A_2025-26'));
      await reveal(tester, row);
      expect(tester.getSemantics(row), isSemantics(hint: 'See the last result', isButton: true, hasTapAction: true));
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(find.byType(ResultScreen), findsOneWidget);
      expect(tester.widget<ResultScreen>(find.byType(ResultScreen)).attemptId, 'last');
      semantics.dispose();
    });

    testWidgets('practice answers but no mock yet: no readiness (an empty sheet), the subjects, no papers', (
      tester,
    ) async {
      activity.value = CourseActivity(
        coveragePercent: Exact.integer(5),
        subjects: const [SubjectTally(subject: 'physics', right: 3, wrong: 1)],
      );
      await open(tester);
      expect(written(''), findsOneWidget);
      expect(find.text('Shown after your first mock.'), findsOneWidget);
      expect(find.bySemanticsLabel('Readiness estimate: not yet. It appears after your first mock.'), findsOneWidget);
      expect(find.textContaining('average of the last'), findsNothing);
      await reveal(tester, find.text('No mocks yet. Your readiness estimate starts from your first mock.'));
      await reveal(tester, find.text('3 right of 4 answers'));
      expect(find.byKey(const Key('mocks-chart')), findsNothing);
    });
  });

  testWidgets('mocks with no answer that counts: the subjects say so', (tester) async {
    activity.value = CourseActivity(mocks: [mock('DU_A_2025-26', 1, '0.0', '0.00')]);
    await open(tester);
    await reveal(tester, find.text('No answers yet: only blanks or questions under review so far.'));
  });

  group('the course list', () {
    testWidgets('offline: the stored course, said so', (tester) async {
      papers.offline = true;
      await open(tester);
      expect(find.text("You're offline. This is the course saved on this phone."), findsOneWidget);
      expect(written('56'), findsOneWidget);
    });

    testWidgets('loading, then the progress', (tester) async {
      papers.detailPending = Completer<void>();
      await pumpApp(tester, papers: papers, activity: activity, settle: false);
      for (var i = 0; i < 20 && find.byType(Scaffold).evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).read(routerProvider).go(Routes.progress);
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.bySemanticsLabel('Loading your progress'), findsOneWidget);
      papers.detailPending!.complete();
      await tester.pumpAndSettle();
      expect(written('56'), findsOneWidget);
    });

    testWidgets("can't be read: said, with Try again", (tester) async {
      papers.courseFailWith = const CourseApiUnavailable('course');
      await open(tester);
      expect(find.text("Your course needs internet the first time. Connect and try again."), findsOneWidget);
      papers.courseFailWith = null;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(written('56'), findsOneWidget);
    });

    testWidgets('a target no longer served: choose another', (tester) async {
      papers.courseFailWith = const CourseApiNotFound('course');
      await open(tester);
      expect(find.text('Your target is no longer offered. Choose another one.'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Choose a target'));
      await tester.pumpAndSettle();
      expect(find.byType(TargetScreen), findsOneWidget);
    });
  });

  testWidgets('in Bangla: Bangla digits and words', (tester) async {
    await open(tester, locale: const Locale('bn'));
    expect(written('৫৬'), findsOneWidget); // the readiness number in Bangla digits
    expect(find.text('প্রস্তুতি, ১০০-তে'), findsOneWidget);
    expect(find.bySemanticsLabel('৪০.০%, প্রশ্ন অন্তত একবার ঠিক'), findsOneWidget);
    expect(find.bySemanticsLabel('৬৫.০%, শেষ ৩টা মকের গড়'), findsOneWidget);
    expect(find.bySemanticsLabel('১৫০, মিনিট, ৭ দিনে'), findsOneWidget);
    expect(latinDigits, findsNothing);
    await reveal(tester, find.text('১০টা উত্তরে ৪০.০% সঠিক'));
    await reveal(tester, find.text('৩টা মক'));
    await reveal(tester, find.text('সেরা: \u2212২.৫০ (৬৫.০%)'));
    expect(latinDigits, findsNothing); // never a Latin digit
  });

  for (final language in ['en', 'bn']) {
    testWidgets('text scale 2.0 on 360×690 ($language): nothing overflows', (tester) async {
      tester.view.physicalSize = const Size(360, 690);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await open(tester, locale: Locale(language), textScale: 2);
      final down = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);
      for (var i = 0; i < 30; i++) {
        await tester.drag(down.last, const Offset(0, -300));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      activity.value = CourseActivity.none;
      await open(tester, locale: Locale(language), textScale: 2);
      expect(tester.takeException(), isNull);
    });
  }
  group('the look (F109)', () {
    double fill(WidgetTester tester, String subject) => tester
        .widget<FillBarTrack>(
          find.descendant(of: find.byKey(Key('progress-bar-$subject')), matching: find.byType(FillBarTrack)),
        )
        .value;

    for (final brightness in Brightness.values) {
      testWidgets("readiness on the student's sheet, its words in the sheet's ink (${brightness.name})", (
        tester,
      ) async {
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        await open(tester);
        final sheet = find.byKey(const Key('readiness-card'));
        expect(tester.widget(sheet), isA<SheetHero>());
        final ink = SheetColors.of(brightness, SheetColor.pencil).onHero;
        for (final words in ['Progress', 'ready, out of 100']) {
          final paragraph = tester.renderObject<RenderParagraph>(
            find.descendant(of: sheet, matching: find.text(words)),
          );
          expect(paragraph.text.style?.color, ink, reason: words);
        }
      });
    }

    testWidgets('subject bars: each filled to its share right (right of answered)', (tester) async {
      await open(tester);
      await reveal(tester, find.byKey(const Key('progress-bar-physics')));
      expect(fill(tester, 'physics'), closeTo(0.4, 1e-9));
      await reveal(tester, find.byKey(const Key('progress-bar-chemistry')));
      expect(fill(tester, 'chemistry'), closeTo(0.75, 1e-9));
    });

    testWidgets('a bar fills from empty once when shown; at once under Reduce Motion', (tester) async {
      Future<void> show() => tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: const [BrandColors.light]),
          home: const Scaffold(body: FillBar(value: 0.4)),
        ),
      );
      await show();
      expect(tester.widget<FillBarTrack>(find.byType(FillBarTrack)).value, 0);
      await tester.pump(const Duration(milliseconds: 300));
      final half = tester.widget<FillBarTrack>(find.byType(FillBarTrack)).value;
      expect(half, inExclusiveRange(0, 0.4));
      await tester.pumpAndSettle();
      expect(tester.widget<FillBarTrack>(find.byType(FillBarTrack)).value, closeTo(0.4, 1e-9));

      await tester.pumpWidget(const SizedBox());
      tester.platformDispatcher.accessibilityFeaturesTestValue = _ReducedMotion();
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await show();
      await tester.pump();
      expect(tester.widget<FillBarTrack>(find.byType(FillBarTrack)).value, closeTo(0.4, 1e-9));
    });

    testWidgets('signed in: the leaderboard is a button beside the title that opens it', (tester) async {
      await open(tester);
      final link = find.byKey(const Key('leaderboard-link'));
      expect(find.byTooltip('Leaderboard'), findsOneWidget);
      expect(tester.getSize(link).shortestSide, greaterThanOrEqualTo(AppSizes.minTapTarget));
      await tester.tap(link);
      await tester.pumpAndSettle();
      expect(find.byType(LeaderboardScreen), findsOneWidget);
    });

    testWidgets("can't be read: said in words with Try again", (tester) async {
      papers.courseFailWith = const CourseApiUnavailable('course');
      await open(tester);
      expect(find.byType(BubbleMessage), findsOneWidget);
      expect(find.widgetWithText(PillButton, 'Try again'), findsOneWidget);
    });

    for (final language in ['en', 'bn']) {
      testWidgets('dark mode at text scale 2.0 on 360×690 ($language): nothing overflows', (tester) async {
        tester.view.physicalSize = const Size(360, 690);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        await open(tester, locale: Locale(language), textScale: 2);
        expect(tester.takeException(), isNull);
        final down = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);
        for (var i = 0; i < 25; i++) {
          await tester.drag(down.last, const Offset(0, -300));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
      });
    }
  });

  group('seven weeks of answers (F109)', () {
    final now = DateTime(2026, 12, 26, 12); // a Saturday: the last week has one day
    DateTime clock() => now;
    CourseActivity charted() => CourseActivity(
      mocks: activityWithMocks().mocks,
      subjects: activityWithMocks().subjects,
      answeredBy: [
        (at: DateTime(2026, 12, 26, 9), count: 12),
        (at: DateTime(2026, 12, 24, 18), count: 30),
        (at: DateTime(2026, 12, 20, 8), count: 8),
        (at: DateTime(2026, 12, 19, 20), count: 100),
      ],
    );
    final bubbles = find.byKey(const Key('answer-calendar-bubbles'));
    CalendarPainter painter(WidgetTester tester) => tester.widget<CustomPaint>(bubbles).painter! as CalendarPainter;
    String chosen(WidgetTester tester) => tester.widget<Text>(find.byKey(const Key('answer-calendar-day'))).data!;

    /// Taps the bubble of [day] (0 Saturday to 6 Friday) in [week] (0 the oldest).
    Future<void> tapDay(WidgetTester tester, int week, int day) async {
      final field = tester.getRect(bubbles);
      final cell = field.height / 7;
      await tester.tapAt(field.topLeft + Offset((week + 0.5) * cell, (day + 0.5) * cell));
      await tester.pumpAndSettle();
    }

    testWidgets('a bubble a day; today chosen with its count; a tap chooses another', (tester) async {
      activity.value = charted();
      await open(tester, clock: clock);
      await reveal(tester, bubbles);
      final counts = painter(tester).counts;
      expect(counts, hasLength(43));
      expect(
        {
          for (final (i, c) in counts.indexed)
            if (c > 0) i: c,
        },
        {42: 12, 40: 30, 36: 8, 35: 100},
      );
      expect(painter(tester).chosen, 42);
      expect(chosen(tester), 'Saturday, December 26: 12 questions answered');
      await tapDay(tester, 5, 5);
      expect(chosen(tester), 'Thursday, December 24: 30 questions answered');
      await tapDay(tester, 5, 6);
      expect(chosen(tester), 'Friday, December 25: 0 questions answered');
      await tapDay(tester, 6, 3); // a day that hasn't come: nothing changes
      expect(chosen(tester), 'Friday, December 25: 0 questions answered');
      expect(find.textContaining('One bubble is one day.'), findsOneWidget);
    });

    testWidgets('TalkBack: one control that says the day and moves a day with a swipe up or down', (tester) async {
      final handle = tester.ensureSemantics();
      activity.value = charted();
      await open(tester, clock: clock);
      final calendar = find.byKey(const Key('answer-calendar'));
      await reveal(tester, calendar);
      expect(
        tester.getSemantics(calendar),
        isSemantics(
          label: '7 weeks',
          value: 'Saturday, December 26: 12 questions answered',
          decreasedValue: 'Friday, December 25: 0 questions answered',
          hasDecreaseAction: true,
          hasIncreaseAction: false,
        ),
      );
      tester.semantics.decrease(find.semantics.byValue('Saturday, December 26: 12 questions answered'));
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(calendar),
        isSemantics(
          value: 'Friday, December 25: 0 questions answered',
          increasedValue: 'Saturday, December 26: 12 questions answered',
          decreasedValue: 'Thursday, December 24: 30 questions answered',
          hasIncreaseAction: true,
        ),
      );
      handle.dispose();
    });

    testWidgets('nothing answered: every bubble empty', (tester) async {
      await open(tester, clock: clock); // activityWithMocks: no answers handed in with a time
      await reveal(tester, bubbles);
      expect(painter(tester).counts, everyElement(0));
      expect(chosen(tester), 'Saturday, December 26: 0 questions answered');
    });

    testWidgets('in Bangla: Bangla day names and digits, never a Latin digit', (tester) async {
      activity.value = charted();
      await open(tester, locale: const Locale('bn'), clock: clock);
      await reveal(tester, bubbles);
      expect(chosen(tester), contains('১২টা প্রশ্নের উত্তর'));
      expect(chosen(tester), contains('শনিবার'));
      expect(latinDigits, findsNothing);
    });

    for (final language in ['en', 'bn']) {
      testWidgets('text scale 2.0 on 360×690 ($language): the calendar fits with its day names', (tester) async {
        tester.view.physicalSize = const Size(360, 690);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        activity.value = charted();
        await open(tester, locale: Locale(language), textScale: 2, clock: clock);
        await reveal(tester, bubbles);
        final field = tester.getRect(bubbles);
        expect(field.left, greaterThan(20));
        expect(field.right, lessThanOrEqualTo(340.5));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('the streak beside the seven weeks as a chip with words; none at 0', (tester) async {
      await open(
        tester,
        overrides: [streakProvider.overrideWith((ref) => Stream.value(const Streak(days: 6, studiedToday: true)))],
      );
      final chip = find.byKey(const Key('progress-streak'));
      expect(tester.widget<StatusChip>(chip).label, '6 days in a row');
      expect(tester.widget<StatusChip>(chip).icon, AppIcons.streak);
      expect(tester.widget<StatusChip>(chip).tone, ChipTone.warning);
      await open(tester, overrides: [streakProvider.overrideWith((ref) => Stream.value(Streak.none))]);
      expect(find.byKey(const Key('progress-streak')), findsNothing);
    });
  });
}

class _ReducedMotion implements AccessibilityFeatures {
  @override
  bool get disableAnimations => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => false;
}
