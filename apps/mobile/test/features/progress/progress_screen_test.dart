// F042: the Progress screen in EN and BN with fake courses and activity: a new student's first step, readiness (an
// estimate) and its inputs, the weakest subject only after 10 answers with Practise, accuracy by subject, each
// paper's mocks with best and last, offline, errors, loading, and text scale 2.0 on a 360×690 phone.
import 'dart:async';
import 'dart:ui' show AccessibilityFeatures;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/router.dart';
import 'package:studyroom_course/app/routes.dart';
import 'package:studyroom_course/app/theme/tokens.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/widgets/app_card.dart';
import 'package:studyroom_course/core/widgets/fill_bar.dart';
import 'package:studyroom_course/core/widgets/gradient_hero.dart';
import 'package:studyroom_course/core/widgets/pill_button.dart';
import 'package:studyroom_course/core/widgets/readiness_ring.dart';
import 'package:studyroom_course/core/widgets/status_chip.dart';
import 'package:studyroom_course/features/leaderboard/presentation/leaderboard_screen.dart';
import 'package:studyroom_course/domain/exact.dart';
import 'package:studyroom_course/features/course_home/domain/home.dart';
import 'package:studyroom_course/features/onboarding/presentation/target_screen.dart';
import 'package:studyroom_course/features/progress/presentation/progress_screen.dart';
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
    testWidgets('the first step, not empty charts; Go to Past papers', (tester) async {
      activity.value = CourseActivity.none;
      await open(tester);
      expect(find.text('Take your first mock'), findsOneWidget);
      expect(find.textContaining('After your first mock or practice'), findsOneWidget);
      expect(find.text('Accuracy by subject'), findsNothing);
      expect(find.textContaining('Readiness'), findsNothing);
      await reveal(tester, find.text('Go to Past papers'));
      await tester.tap(find.text('Go to Past papers'));
      await tester.pumpAndSettle();
      expect(location(tester), Routes.papers);
    });
  });

  group('with mocks and answers', () {
    testWidgets('readiness is an estimate, with its inputs (FR-7.2)', (tester) async {
      await open(tester);
      expect(find.text('DU Unit-A (Science), Bangla version'), findsOneWidget);
      expect(find.text('Readiness (estimate)'), findsOneWidget);
      expect(find.bySemanticsLabel('Readiness estimate: 56 out of 100'), findsOneWidget);
      expect(find.text('Mock average (latest 3): 65.0%'), findsOneWidget);
      expect(find.text('Questions answered right at least once: 40.0%'), findsOneWidget);
      expect(find.text('Minutes studied in the last 7 days: 150'), findsOneWidget);
      expect(find.textContaining('It does not predict your admission result.'), findsOneWidget);
    });

    testWidgets('the weakest subject after 10 answers, with Practise (FR-7.3)', (tester) async {
      await open(tester);
      await reveal(tester, find.text('Physics is your weakest subject so far: 40.0% right of 10 answers.'));
      await reveal(tester, find.text('Practise Physics'));
      await tester.tap(find.text('Practise Physics'));
      await tester.pumpAndSettle();
      expect(location(tester), Routes.practiceIn('physics'));
    });

    testWidgets('no subject with 10 answers yet: says when it will be named', (tester) async {
      activity.value = CourseActivity(
        mocks: [mock('DU_A_2025-26', 1, '60.0', '36.00')],
        subjects: const [SubjectTally(subject: 'physics', right: 0, wrong: 9)],
      );
      await open(tester);
      await reveal(tester, find.text('Your weakest subject is shown here once a subject has 10 answers.'));
      expect(find.textContaining('weakest subject so far'), findsNothing);
      expect(find.textContaining('Practise '), findsNothing);
    });

    testWidgets('accuracy by subject (FR-7.1)', (tester) async {
      await open(tester);
      await reveal(tester, find.text('Accuracy by subject'));
      await reveal(tester, find.text('9 right of 12 answers'));
      expect(find.text('Chemistry'), findsOneWidget);
      expect(find.text('1 right of 2 answers'), findsOneWidget); // biology: listed, never named weakest
      expect(find.text('4 right of 10 answers'), findsOneWidget);
      expect(tester.widget<Text>(find.byKey(const Key('progress-percent-chemistry'))).data, '75.0%');
      expect(tester.widget<Text>(find.byKey(const Key('progress-percent-biology'))).data, '50.0%');
      expect(tester.widget<Text>(find.byKey(const Key('progress-percent-physics'))).data, '40.0%');
      expect(find.bySemanticsLabel(RegExp(r'^Chemistry\n75\.0%\n9 right of 12 answers$')), findsOneWidget);
    });

    testWidgets('mocks: the count, each paper with its best and last, the latest paper first (FR-7.1)', (tester) async {
      await open(tester);
      await reveal(tester, find.text('3 mocks taken'));
      await reveal(tester, find.text('Last: 42.00 (70.0%)'));
      final older = find.text('2024–25 admission test');
      final newer = find.text('2025–26 admission test');
      expect(tester.getTopLeft(older).dy, lessThan(tester.getTopLeft(newer).dy)); // mocked most recently first
      expect(find.text('2 mocks taken'), findsOneWidget);
      expect(find.text('Best: 42.00 (70.0%)'), findsOneWidget);
      expect(find.text('Best: \u22122.50 (65.0%)'), findsOneWidget); // a real minus sign
      expect(find.text('Last: \u22122.50 (65.0%)'), findsOneWidget);
    });

    testWidgets('See last result opens the paper\'s latest mock, not its best', (tester) async {
      activity.value = CourseActivity(
        mocks: [
          mock('DU_A_2025-26', 1, '70.0', '42.00', id: 'best'),
          mock('DU_A_2025-26', 2, '50.0', '30.00', id: 'last'),
        ],
      );
      await open(tester);
      final see = find.text('See last result');
      await reveal(tester, see);
      await tester.tap(see.first);
      await tester.pumpAndSettle();
      expect(find.byType(ResultScreen), findsOneWidget);
      expect(tester.widget<ResultScreen>(find.byType(ResultScreen)).attemptId, 'last');
    });

    testWidgets('practice answers but no mock yet: no readiness ("—"), the subjects, no papers', (tester) async {
      activity.value = CourseActivity(
        coveragePercent: Exact.integer(5),
        subjects: const [SubjectTally(subject: 'physics', right: 3, wrong: 1)],
      );
      await open(tester);
      expect(find.text('—'), findsOneWidget);
      expect(find.text('Appears after your first mock.'), findsOneWidget);
      expect(find.bySemanticsLabel('Readiness estimate: not yet. It appears after your first mock.'), findsOneWidget);
      expect(find.textContaining('Mock average'), findsNothing);
      await reveal(tester, find.text('No mocks yet. Your readiness estimate starts from your first mock.'));
      await reveal(tester, find.text('3 right of 4 answers'));
      expect(find.text('See last result'), findsNothing);
    });
  });

  testWidgets('mocks with no answer that counts: the subjects say so', (tester) async {
    activity.value = CourseActivity(mocks: [mock('DU_A_2025-26', 1, '0.0', '0.00')]);
    await open(tester);
    await reveal(tester, find.text('No answers yet: only questions not answered or under review so far.'));
  });

  group('the course list', () {
    testWidgets('offline: the stored course, said so', (tester) async {
      papers.offline = true;
      await open(tester);
      expect(find.text("You're offline. This is the course saved on this phone."), findsOneWidget);
      expect(find.text('Readiness (estimate)'), findsOneWidget);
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
      expect(find.text('Readiness (estimate)'), findsOneWidget);
    });

    testWidgets("can't be read: said, with Try again", (tester) async {
      papers.courseFailWith = const CourseApiUnavailable('course');
      await open(tester);
      expect(find.text("Can't load your course without internet. Connect and try again."), findsOneWidget);
      papers.courseFailWith = null;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Readiness (estimate)'), findsOneWidget);
    });

    testWidgets('a target no longer served: choose another', (tester) async {
      papers.courseFailWith = const CourseApiNotFound('course');
      await open(tester);
      expect(find.text('Your target is no longer offered. Please choose another.'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Choose a target'));
      await tester.pumpAndSettle();
      expect(find.byType(TargetScreen), findsOneWidget);
    });
  });

  testWidgets('in Bangla: Bangla digits and words', (tester) async {
    await open(tester, locale: const Locale('bn'));
    expect(find.text('৫৬'), findsOneWidget); // the readiness number in Bangla digits
    expect(find.text('অন্তত একবার সঠিক উত্তর দেওয়া প্রশ্ন: ৪০.০%'), findsOneWidget);
    expect(latinDigits, findsNothing);
    expect(find.text('মক টেস্টের গড় (সর্বশেষ ৩টি): ৬৫.০%'), findsOneWidget);
    expect(find.text('গত ৭ দিনে পড়ার সময়: ১৫০ মিনিট'), findsOneWidget);
    await reveal(
      tester,
      find.text('এখন পর্যন্ত পদার্থবিজ্ঞান আপনার সবচেয়ে দুর্বল বিষয়: ১০টি উত্তরের মধ্যে ৪০.০% সঠিক।'),
    );
    expect(
      find.text('এখন পর্যন্ত পদার্থবিজ্ঞান আপনার সবচেয়ে দুর্বল বিষয়: ১০টি উত্তরের মধ্যে ৪০.০% সঠিক।'),
      findsOneWidget,
    );
    expect(find.text('পদার্থবিজ্ঞান অনুশীলন করুন'), findsOneWidget);
    await reveal(tester, find.text('৩টি মক টেস্ট দেওয়া হয়েছে'));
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
  group('the new look (F071)', () {
    double contrast(Color a, Color b) {
      final (l1, l2) = (a.computeLuminance(), b.computeLuminance());
      return (l1 > l2 ? l1 + 0.05 : l2 + 0.05) / (l1 > l2 ? l2 + 0.05 : l1 + 0.05);
    }

    double fill(WidgetTester tester, String subject) => tester
        .widget<FillBarTrack>(
          find.descendant(of: find.byKey(Key('progress-bar-$subject')), matching: find.byType(FillBarTrack)),
        )
        .value;

    for (final brightness in Brightness.values) {
      testWidgets('readiness on a card (F097): the ring at 56 of 100 in the accent gradient over the border colour, '
          'the words readable on the card (${brightness.name})', (tester) async {
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        await open(tester);
        final card = find.byKey(const Key('readiness-card'));
        expect(tester.widget(card), isA<AppCard>());
        expect(find.byType(GradientHero), findsNothing);
        final brand = BrandColors.of(tester.element(card));
        for (final words in [
          'Readiness (estimate)',
          'Mock average (latest 3): 65.0%',
          'Minutes studied in the last 7 days: 150',
        ]) {
          expect(find.descendant(of: card, matching: find.text(words)), findsOneWidget);
        }
        final ring = find.descendant(of: card, matching: find.byKey(const Key('readiness-ring')));
        final painter = tester.widget<CustomPaint>(ring).painter! as ReadinessRingPainter;
        expect(painter.fraction, closeTo(0.56, 1e-9));
        expect((painter.track, painter.arc), (brand.border, brand.accentGradient));
        expect(find.bySemanticsLabel('Readiness estimate: 56 out of 100'), findsOneWidget); // said once, whole
        // every word on the card keeps 4.5:1 against it
        for (final element in find.descendant(of: card, matching: find.byType(RichText)).evaluate()) {
          final paragraph = element.renderObject! as RenderParagraph;
          final color = paragraph.text.style?.color ?? DefaultTextStyle.of(element).style.color!;
          expect(contrast(color, brand.card), greaterThanOrEqualTo(4.5), reason: paragraph.text.toPlainText());
        }
      });

      testWidgets('cards: weakest, subjects and each paper; muted words keep 4.5:1 on a card (${brightness.name})', (
        tester,
      ) async {
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        await open(tester);
        final brand = BrandColors.of(tester.element(find.byType(ProgressScreen)));
        await reveal(tester, find.byKey(const Key('weakest-card')));
        expect(tester.widget(find.byKey(const Key('weakest-card'))), isA<AppCard>());
        // the weakest subject's Practise is the main pill button (a FilledButton), with words
        expect(find.widgetWithText(FilledButton, 'Practise Physics'), findsOneWidget);
        await reveal(tester, find.byKey(const Key('subjects-card')));
        expect(tester.widget(find.byKey(const Key('subjects-card'))), isA<AppCard>());
        expect(contrast(brand.muted, brand.card), greaterThanOrEqualTo(4.5));
        await reveal(tester, find.text('Last: 42.00 (70.0%)'));
        // the paper's version and its mock count are chips (icon + words); See last result a second (outlined) pill
        final version = find.ancestor(of: find.text('Bangla version'), matching: find.byType(StatusChip));
        expect(version, findsWidgets);
        expect(find.ancestor(of: find.text('2 mocks taken'), matching: find.byType(StatusChip)), findsOneWidget);
        expect(find.widgetWithText(OutlinedButton, 'See last result'), findsWidgets);
      });

      testWidgets('a new student: the first step is a card with the main pill button (${brightness.name})', (
        tester,
      ) async {
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        activity.value = CourseActivity.none;
        await open(tester);
        final card = find.ancestor(of: find.text('Take your first mock'), matching: find.byType(AppCard));
        expect(card, findsOneWidget);
        expect(
          find.descendant(of: card, matching: find.widgetWithText(PillButton, 'Go to Past papers')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('readiness-card')), findsNothing); // no readiness before any activity
        expect(tester.takeException(), isNull);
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

    testWidgets('signed in: the leaderboard is one card, read as a button, that opens it', (tester) async {
      await open(tester);
      final link = find.byKey(const Key('leaderboard-link'));
      await reveal(tester, link);
      expect(tester.widget(link), isA<AppCard>());
      expect(
        tester.getSemantics(find.ancestor(of: link, matching: find.byType(MergeSemantics)).first),
        isSemantics(
          isButton: true,
          hasTapAction: true,
          label: 'Campus365 Study Room leaderboard\nSee where you stand among Campus365 Study Room students.',
        ),
      );
      await tester.tap(link);
      await tester.pumpAndSettle();
      expect(find.byType(LeaderboardScreen), findsOneWidget);
    });

    testWidgets("can't be read: the notice, and Try again as a pill button", (tester) async {
      papers.courseFailWith = const CourseApiUnavailable('course');
      await open(tester);
      expect(find.widgetWithText(PillButton, 'Try again'), findsOneWidget); // the new look, not a plain button
      expect(find.byIcon(Icons.error_outline), findsOneWidget);
    });

    for (final language in ['en', 'bn']) {
      testWidgets('dark mode at text scale 2.0 on 360×690 ($language): nothing overflows, the ring under the words', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(360, 690);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        await open(tester, locale: Locale(language), textScale: 2);
        expect(tester.takeException(), isNull);
        final ring = find.byType(ReadinessRing);
        final label = find.text(language == 'bn' ? 'প্রস্তুতি (আনুমানিক)' : 'Readiness (estimate)');
        expect(tester.getTopLeft(ring).dy, greaterThan(tester.getBottomLeft(label).dy));
        final down = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);
        for (var i = 0; i < 25; i++) {
          await tester.drag(down.last, const Offset(0, -300));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
      });
    }
  });

  group('the new look (F097)', () {
    final now = DateTime(2026, 12, 26, 12); // a Saturday
    DateTime clock() => now;
    // In the last 7 days: today 12, Thursday 30, Sunday 8; a week earlier 100 (in the 7 weeks only).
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
    double height(WidgetTester tester, int bar) =>
        tester.widget<FractionallySizedBox>(find.byKey(Key('answered-fill-$bar'))).heightFactor!;
    Finder inCard(String text) =>
        find.descendant(of: find.byKey(const Key('answered-card')), matching: find.text(text));
    String bubble(WidgetTester tester) => tester.widget<Text>(find.byKey(const Key('answered-bubble'))).data!;

    testWidgets('7 days: the total, a bar a day to its share of the tallest, today chosen with its count', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      activity.value = charted();
      await open(tester, clock: clock);
      final card = find.byKey(const Key('answered-card'));
      expect(tester.widget(card), isA<AppCard>());
      expect(inCard('Questions answered'), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('answered-total')), matching: find.text('50')), findsOneWidget);
      expect(inCard('in the last 7 days'), findsOneWidget);
      expect(find.byKey(const Key('answered-columns')), findsOneWidget);
      for (final (i, name) in ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'].indexed) {
        expect(
          find.descendant(of: find.byKey(Key('answered-bar-$i')), matching: find.text(name)),
          findsOneWidget,
          reason: name,
        );
      }
      expect([for (var i = 0; i < 7; i++) height(tester, i)], [8 / 30, 0, 0, 0, 1, 0, 12 / 30]);
      expect(bubble(tester), '12');
      BoxDecoration paint(int bar) =>
          tester
                  .widget<DecoratedBox>(
                    find.descendant(of: find.byKey(Key('answered-fill-$bar')), matching: find.byType(DecoratedBox)),
                  )
                  .decoration
              as BoxDecoration;
      expect((paint(6).gradient! as LinearGradient).colors, chosenBarColors(dark: false));
      final primary = Theme.of(tester.element(find.byKey(const Key('answered-card')))).colorScheme.primary;
      expect(paint(4).color, primary.withValues(alpha: otherBarAlpha));
      // one target for the whole chart: TalkBack reads the chosen bar and moves with a swipe up or down
      final chart = find.byKey(const Key('answered-chart'));
      expect(
        tester.getSemantics(chart),
        isSemantics(
          label: 'Questions answered',
          value: 'Saturday, December 26: 12 questions answered',
          decreasedValue: 'Friday, December 25: 0 questions answered',
          hasDecreaseAction: true,
          hasIncreaseAction: false,
        ),
      );
      expect(tester.getSize(chart).width, greaterThanOrEqualTo(AppSizes.minTapTarget));
      expect(tester.getSize(chart).height, greaterThanOrEqualTo(AppSizes.minTapTarget));
      // no bar is a button of its own (each would be under 48 dp wide on a 360 dp phone)
      expect(
        find.descendant(
          of: chart,
          matching: find.byWidgetPredicate((w) => w is InkWell || w is Semantics && w.properties.button == true),
        ),
        findsNothing,
      );
      await reveal(tester, find.byKey(const Key('answered-bar-4')));
      await tester.tap(find.byKey(const Key('answered-bar-4')));
      await tester.pumpAndSettle();
      expect(bubble(tester), '30');
      expect(
        tester.getSemantics(chart),
        isSemantics(value: 'Thursday, December 24: 30 questions answered', hasIncreaseAction: true),
      );
      tester.semantics.decrease(find.semantics.byValue('Thursday, December 24: 30 questions answered'));
      await tester.pumpAndSettle();
      expect(bubble(tester), '0');
      expect(tester.getSemantics(chart), isSemantics(value: 'Wednesday, December 23: 0 questions answered'));
      expect(find.textContaining('Each mock or practice counts on the day it was handed in.'), findsOneWidget);
      expect(find.byKey(const Key('answered-none')), findsNothing);
      handle.dispose();
    });

    testWidgets('7 weeks: 7 days a bar, the newest ending today; this week chosen again', (tester) async {
      final handle = tester.ensureSemantics();
      activity.value = charted();
      await open(tester, clock: clock);
      await reveal(tester, find.byKey(const Key('answered-bar-2')));
      await tester.tap(find.byKey(const Key('answered-bar-2')));
      await tester.pumpAndSettle();
      await reveal(tester, inCard('7 weeks'));
      await tester.tap(inCard('7 weeks'));
      await tester.pumpAndSettle();
      expect(find.descendant(of: find.byKey(const Key('answered-total')), matching: find.text('150')), findsOneWidget);
      expect(inCard('in the last 7 weeks'), findsOneWidget);
      expect([for (var i = 0; i < 7; i++) height(tester, i)], [0, 0, 0, 0, 0, 1, 0.5]);
      expect(bubble(tester), '50');
      expect(
        tester.getSemantics(find.byKey(const Key('answered-chart'))),
        isSemantics(
          value: 'Dec 20 to Dec 26: 50 questions answered',
          decreasedValue: 'Dec 13 to Dec 19: 100 questions answered',
        ),
      );
      // the week's first day under its bar
      expect(
        find.descendant(of: find.byKey(const Key('answered-bar-6')), matching: find.text('20\nDec')),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('nothing answered in the period: 0, every bar empty, and said so', (tester) async {
      await open(tester, clock: clock); // activityWithMocks: no answers handed in with a time
      expect(find.descendant(of: find.byKey(const Key('answered-total')), matching: find.text('0')), findsOneWidget);
      expect([for (var i = 0; i < 7; i++) height(tester, i)], List.filled(7, 0.0));
      expect(find.text('No questions answered in this time yet.'), findsOneWidget);
    });

    testWidgets('in Bangla: Bangla day names and digits, never a Latin digit', (tester) async {
      activity.value = charted();
      await open(tester, locale: const Locale('bn'), clock: clock);
      expect(find.descendant(of: find.byKey(const Key('answered-total')), matching: find.text('৫০')), findsOneWidget);
      expect(inCard('গত ৭ দিনে'), findsOneWidget);
      expect(bubble(tester), '১২');
      expect(find.descendant(of: find.byKey(const Key('answered-bar-6')), matching: find.text('শনি')), findsOneWidget);
      expect(latinDigits, findsNothing);
      await reveal(tester, inCard('৭ সপ্তাহ'));
      await tester.tap(inCard('৭ সপ্তাহ'));
      await tester.pumpAndSettle();
      expect(bubble(tester), '৫০');
      expect(latinDigits, findsNothing);
    });

    for (final language in ['en', 'bn']) {
      for (final weeks in [false, true]) {
        testWidgets('text scale 1.0 on 360×690 ($language, ${weeks ? 'weeks' : 'days'}): each label under its bar at '
            'its own size, or the bars in rows', (tester) async {
          tester.view.physicalSize = const Size(360, 690);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          activity.value = charted();
          await open(tester, locale: Locale(language), clock: clock);
          if (weeks) {
            final choice = inCard(language == 'bn' ? '৭ সপ্তাহ' : '7 weeks');
            await reveal(tester, choice);
            await tester.tap(choice);
            await tester.pumpAndSettle();
          }
          await reveal(tester, find.byKey(const Key('answered-total')));
          expect(tester.takeException(), isNull);
          // With the test font (glyphs 1 em wide): Bangla month names need rows, the rest fit under their bars
          // (Bangla days in their narrow form).
          final rows = language == 'bn' && weeks;
          expect(find.byKey(const Key('answered-rows')), rows ? findsOneWidget : findsNothing);
          if (rows) return; // each row is checked at text scale 2.0 below
          if (language == 'bn' && !weeks) {
            expect(
              find.descendant(of: find.byKey(const Key('answered-bar-6')), matching: find.text('শ')),
              findsOneWidget,
            );
          }
          for (var i = 0; i < 7; i++) {
            final bar = find.byKey(Key('answered-bar-$i'));
            final texts = find.descendant(of: bar, matching: find.byType(RichText));
            final label = texts.last; // under the bar (the count bubble is first)
            final paragraph = tester.renderObject<RenderParagraph>(label);
            expect(paragraph.didExceedMaxLines, isFalse);
            expect(paragraph.size.width, greaterThanOrEqualTo(paragraph.getMaxIntrinsicWidth(double.infinity) - 0.5));
            expect(tester.getRect(label).height, closeTo(paragraph.size.height, 0.5)); // not shrunk
            final shown = tester.getRect(label);
            expect(tester.getRect(bar).inflate(0.5).contains(shown.topLeft), isTrue);
            expect(tester.getRect(bar).inflate(0.5).contains(shown.bottomRight), isTrue);
          }
        });
      }
    }

    testWidgets('a day with answers is never drawn as empty, however small beside the tallest', (tester) async {
      activity.value = CourseActivity(
        subjects: activityWithMocks().subjects,
        answeredBy: [(at: DateTime(2026, 12, 26, 9), count: 400), (at: DateTime(2026, 12, 25, 9), count: 1)],
      );
      await open(tester, clock: clock);
      expect(height(tester, 5) * 120, greaterThanOrEqualTo(4));
      expect(height(tester, 4), 0);
      expect(height(tester, 6), 1);
    });

    testWidgets('Reduce Motion: the bars at their heights on the first frame', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = _ReducedMotion();
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      activity.value = charted();
      await tester.pumpWidget(const SizedBox());
      await pumpApp(tester, papers: papers, activity: activity, clock: clock);
      ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).read(routerProvider).go(Routes.progress);
      for (var i = 0; i < 20 && find.byKey(const Key('answered-fill-6')).evaluate().isEmpty; i++) {
        await tester.pump();
      }
      expect([for (var i = 0; i < 7; i++) height(tester, i)], [8 / 30, 0, 0, 0, 1, 0, 12 / 30]);
    });

    for (final language in ['en', 'bn']) {
      testWidgets('text scale 2.0 on 360×690 ($language): the bars lie in rows, each at least 48 dp, all words whole', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(360, 690);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        activity.value = charted();
        await open(tester, locale: Locale(language), textScale: 2, clock: clock);
        await reveal(tester, find.byKey(const Key('answered-rows')));
        expect(find.byKey(const Key('answered-columns')), findsNothing);
        for (var i = 0; i < 7; i++) {
          final bar = find.byKey(Key('answered-bar-$i'));
          await reveal(tester, bar);
          expect(tester.getSize(bar).height, greaterThanOrEqualTo(AppSizes.minTapTarget));
          final fill = tester.widget<FractionallySizedBox>(find.byKey(Key('answered-fill-$i')));
          expect(fill.widthFactor, [8 / 30, 0, 0, 0, 1, 0, 12 / 30][i]);
        }
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('bars move to a new period\'s heights over time; at once under Reduce Motion', (tester) async {
      activity.value = charted();
      await open(tester, clock: clock);
      await reveal(tester, inCard('7 weeks'));
      await tester.tap(inCard('7 weeks')); // another period: each bar moves to its new height over time
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      final early = height(tester, 5);
      expect(early, lessThan(1));
      await tester.pumpAndSettle();
      expect(height(tester, 5), 1);

      tester.platformDispatcher.accessibilityFeaturesTestValue = _ReducedMotion();
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await open(tester, clock: clock);
      await reveal(tester, inCard('7 weeks'));
      await tester.tap(inCard('7 weeks'));
      await tester.pump();
      expect(height(tester, 5), 1);
    });

    testWidgets('the streak beside the course as a chip with words; none at 0', (tester) async {
      await open(
        tester,
        overrides: [streakProvider.overrideWith((ref) => Stream.value(const Streak(days: 6, studiedToday: true)))],
      );
      final chip = find.byKey(const Key('progress-streak'));
      expect(tester.widget<StatusChip>(chip).label, '6-day streak');
      expect(tester.widget<StatusChip>(chip).icon, Icons.local_fire_department_rounded);
      expect(tester.widget<StatusChip>(chip).tone, ChipTone.warning);
      expect(find.descendant(of: find.byKey(const Key('progress-header')), matching: chip), findsOneWidget);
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
