// F092 (Redesign 2.0): Course home's username greeting, the stat tiles (streak, answered, mocks), today's mission,
// "See why" on the readiness hero and the quick links (weakest subject, next admission date), every number from what
// the phone already has; EN and BN, light and dark, text scale 2.0 on a 360 dp phone, Reduce Motion.

import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/core/subjects/subject_tile.dart';
import 'package:studyroom_course/domain/exact.dart';
import 'package:studyroom_course/features/course_home/domain/home.dart';
import 'package:studyroom_course/features/exam/presentation/start_sheet_screen.dart';
import 'package:studyroom_course/features/practice/presentation/practice_screen.dart';
import 'package:studyroom_course/features/progress/presentation/progress_screen.dart';
import 'package:studyroom_course/features/reminders/data/streak_data.dart';
import 'package:studyroom_course/features/reminders/domain/streak.dart';
import 'package:studyroom_course/features/universities/presentation/guide_text.dart';
import 'package:studyroom_course/features/universities/presentation/universities_screen.dart';
import 'package:studyroom_course/features/universities/presentation/university_screen.dart';

import '../../helpers/activity_fakes.dart';
import '../../helpers/app_harness.dart';
import '../../helpers/guide_fakes.dart';
import '../../helpers/papers_fakes.dart';

/// The phone's local time (the app reads local dates): the same test on a phone in Dhaka or New York.
final now = DateTime(2026, 12, 23, 10);

class _ReducedMotion implements AccessibilityFeatures {
  @override
  bool get disableAnimations => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => false;
}

MockRecord _mock(String noteCode, String percent, DateTime at) => MockRecord(
  attemptId: 'attempt-$noteCode-${at.toIso8601String()}',
  noteCode: noteCode,
  percent: Exact.tryParse(percent)!,
  submittedAt: at,
);

/// Two mocks (one today, just after midnight), 42 answers over three subjects (physics the weakest with 12), a drill
/// [drillToday] or late yesterday.
CourseActivity busy({bool drillToday = false}) => CourseActivity(
  mocks: [
    _mock('DU_A_2025-26', '60', DateTime(2026, 12, 20, 9)),
    _mock('DU_A_2025-26', '70', DateTime(2026, 12, 23, 0, 5)),
  ],
  coveragePercent: Exact.integer(40),
  minutesLast7Days: 150,
  subjects: const [
    SubjectTally(subject: 'chemistry', right: 12, wrong: 3),
    SubjectTally(subject: 'math', right: 10, wrong: 5),
    SubjectTally(subject: 'physics', right: 4, wrong: 8),
  ],
  drillsSubmittedAt: [if (drillToday) DateTime(2026, 12, 23, 9) else DateTime(2026, 12, 22, 23, 55)],
);

/// The guide: DU's Unit A opens applications on 5 January 2027 and JU's exam is on 28 December 2026 (sooner).
/// [duExam]: also the date of DU Unit A's exam (the test target's own).
FakeGuideRepository guide({String? duExam}) => FakeGuideRepository.of(
  guideJson([
    university(
      'DU',
      extra: {
        'sources': [source('s1'), source('circ')],
        'units': [
          {
            'id': 'A',
            'name': {'en': 'Unit A', 'bn': 'ইউনিট A'},
            'session': '2026-27',
            'application_opens': '2027-01-05',
            'exam_date': ?duExam,
            'sources': ['circ'],
          },
        ],
      },
    ),
    university(
      'JU',
      extra: {
        'sources': [source('s1'), source('circ')],
        'units': [
          {
            'id': 'A',
            'name': {'en': 'Unit A', 'bn': 'ইউনিট A'},
            'session': '2026-27',
            'exam_date': '2026-12-28',
            'sources': ['circ'],
          },
        ],
      },
    ),
  ]),
);

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(360, 690);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.dragUntilVisible(finder, find.byType(Scrollable).first, const Offset(0, -150));
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

void main() {
  late FakeActivity activity;

  setUp(() => activity = FakeActivity());

  Future<void> pumpHome(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    double textScale = 1,
    Streak streak = const Streak(days: 6, studiedToday: true),
    String? token = 'test-token',
    String? duExam,
    DateTime? today,
  }) => pumpApp(
    tester,
    locale: locale,
    textScale: textScale,
    token: token,
    papers: FakePapersRepository(),
    activity: activity,
    clock: () => now,
    guide: guide(duExam: duExam),
    overrides: <Override>[
      streakProvider.overrideWith((ref) => Stream.value(streak)),
      guideClockProvider.overrideWithValue(() => today ?? DateTime(2026, 12, 23, 10)),
    ],
  );

  final exam = find.byKey(const Key('home-figure'));

  group('the number on the sheet', () {
    testWidgets('with no exam date for the target: the readiness, and nothing to switch', (tester) async {
      activity.value = busy();
      await pumpHome(tester); // the guide has only DU Unit A's application date
      expect(find.bySemanticsLabel('Readiness estimate: 56 out of 100'), findsOneWidget);
      expect(exam, findsNothing);
    });

    for (final locale in const [Locale('en'), Locale('bn')]) {
      testWidgets("the days to the target's exam first; a tap shows the readiness, another the days "
          '(${locale.languageCode})', (tester) async {
        final bn = locale.languageCode == 'bn';
        activity.value = busy();
        await pumpHome(tester, locale: locale, duExam: '2026-12-28');
        expect(find.bySemanticsLabel(RegExp(bn ? 'পরীক্ষার আর ৫ দিন' : '5 days to the exam')), findsOneWidget);
        expect(find.text(bn ? 'DU A ইউনিট · ২৮ ডিসেম্বর ২০২৬' : 'DU Unit A · 28 December 2026'), findsOneWidget);
        await tester.tap(exam);
        await tester.pumpAndSettle();
        expect(
          find.bySemanticsLabel(
            RegExp(bn ? 'প্রস্তুতির অনুমান: ১০০-এর মধ্যে ৫৬' : 'Readiness estimate: 56 out of 100'),
          ),
          findsOneWidget,
        );
        expect(find.byKey(const Key('home-see-why')), findsOneWidget);
        await tester.tap(exam);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('home-see-why')), findsNothing);
      });
    }

    testWidgets("an exam date that has passed isn't counted", (tester) async {
      activity.value = busy();
      await pumpHome(tester, duExam: '2026-12-28', today: DateTime(2026, 12, 29, 10));
      expect(exam, findsNothing);
      expect(find.bySemanticsLabel('Readiness estimate: 56 out of 100'), findsOneWidget);
    });

    testWidgets('on the day itself: the exam is today', (tester) async {
      activity.value = busy();
      await pumpHome(tester, duExam: '2026-12-28', today: DateTime(2026, 12, 28, 7));
      expect(find.text('The exam is today'), findsOneWidget);
    });
  });

  group('the streak in the header', () {
    testWidgets('with its days, and it opens Progress; none at 0 or when it cannot be read', (tester) async {
      await pumpHome(tester, streak: Streak.none);
      expect(find.byKey(const Key('home-streak')), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await pumpApp(
        tester,
        papers: FakePapersRepository(),
        activity: activity,
        clock: () => now,
        guide: guide(),
        overrides: [streakProvider.overrideWith((ref) => Stream<Streak>.error(StateError('unreadable')))],
      );
      expect(find.byKey(const Key('home-streak')), findsNothing);
      expect(find.byKey(const Key('home-next')), findsOneWidget, reason: 'the page is there all the same');
      await tester.pumpWidget(const SizedBox());
      await pumpHome(tester);
      expect(find.bySemanticsLabel('6 days in a row'), findsOneWidget);
      await tester.tap(find.byKey(const Key('home-streak')));
      await tester.pumpAndSettle();
      expect(find.byType(ProgressScreen), findsOneWidget);
    });

    testWidgets('Bangla: Bangla digits and words', (tester) async {
      await pumpHome(tester, locale: const Locale('bn'));
      expect(find.bySemanticsLabel('টানা ৬ দিন'), findsOneWidget);
    });
  });

  group("today's mission", () {
    Finder item(String text) => find.bySemanticsLabel(text);

    testWidgets('nothing today: 0 of 3; answering opens Practice', (tester) async {
      await pumpHome(tester, streak: Streak.none);
      await _scrollTo(tester, find.byKey(const Key('home-mission')));
      expect(find.text('0 of 3 done'), findsOneWidget);
      expect(item('Answer a question: not yet'), findsOneWidget);
      expect(item('Take a timed mock: not yet'), findsOneWidget);
      expect(item('Drill a subject: not yet'), findsOneWidget);
      await tester.tap(item('Answer a question: not yet'));
      await tester.pumpAndSettle();
      expect(find.byType(PracticeScreen), findsOneWidget);
    });

    testWidgets('answered today, no mock yet: 1 of 3; the mock opens the next paper', (tester) async {
      activity.value = CourseActivity(
        mocks: [_mock('DU_A_2025-26', '60', DateTime(2026, 12, 20, 9))],
        subjects: const [SubjectTally(subject: 'physics', right: 3, wrong: 1)],
      );
      await pumpHome(tester);
      await _scrollTo(tester, find.byKey(const Key('home-mission')));
      expect(find.text('1 of 3 done'), findsOneWidget);
      expect(item('Answer a question: done'), findsOneWidget);
      expect(item('Take a timed mock: not yet'), findsOneWidget);
      await tester.tap(item('Take a timed mock: not yet'));
      await tester.pumpAndSettle();
      expect(find.byType(StartSheetScreen), findsOneWidget);
      // the paper Continue suggests (the newest one without a mock), not another
      final expected = nextStep(FakePapersRepository().sets['DU-A-bn']!, activity.value) as NextPaper;
      expect(tester.widget<StartSheetScreen>(find.byType(StartSheetScreen)).noteCode, expected.set.noteCode);
      expect(expected.set.noteCode, isNot('DU_A_2025-26')); // the one already taken
    });

    testWidgets('a mock today, the drill left: 2 of 3; the drill opens Practice', (tester) async {
      activity.value = busy();
      await pumpHome(tester);
      await _scrollTo(tester, find.byKey(const Key('home-mission')));
      expect(find.text('2 of 3 done'), findsOneWidget);
      expect(item('Take a timed mock: done'), findsOneWidget);
      expect(item('Drill a subject: not yet'), findsOneWidget); // yesterday's drill doesn't count today
      await tester.tap(item('Drill a subject: not yet'));
      await tester.pumpAndSettle();
      expect(find.byType(PracticeScreen), findsOneWidget);
    });

    testWidgets('all three: well done', (tester) async {
      activity.value = busy(drillToday: true);
      await pumpHome(tester);
      await _scrollTo(tester, find.byKey(const Key('home-mission')));
      expect(find.text('3 of 3 done'), findsOneWidget);
      expect(find.text('All done for today. Well done!'), findsOneWidget);
    });

    testWidgets('Bangla: the count with Bangla digits', (tester) async {
      activity.value = busy();
      await pumpHome(tester, locale: const Locale('bn'));
      await _scrollTo(tester, find.byKey(const Key('home-mission')));
      expect(find.text('৩টার মধ্যে ২টা শেষ'), findsOneWidget);
      expect(item('সময় ধরে একটা মক দাও: শেষ'), findsOneWidget);
    });
  });

  group('hero and quick links', () {
    testWidgets('See why appears with an estimate and opens Progress; not before the first mock', (tester) async {
      await pumpHome(tester, streak: Streak.none);
      expect(find.byKey(const Key('home-see-why')), findsNothing);
      activity.value = busy();
      await pumpHome(tester);
      expect(find.byKey(const Key('home-see-why')), findsOneWidget);
      await tester.tap(find.byKey(const Key('home-see-why')));
      await tester.pumpAndSettle();
      expect(find.byType(ProgressScreen), findsOneWidget);
    });

    testWidgets('the subjects answered so far, the weakest first, each with its share; a tap opens Practice on it', (
      tester,
    ) async {
      activity.value = busy();
      await pumpHome(tester);
      final subjects = find.byKey(const Key('home-subjects'));
      await _scrollTo(tester, subjects);
      final tiles = tester.widgetList<SubjectTile>(find.descendant(of: subjects, matching: find.byType(SubjectTile)));
      expect(
        [for (final t in tiles) (t.subject, t.line)],
        [('physics', '33% right'), ('math', '67% right'), ('chemistry', '80% right')],
      );
      await tester.tap(find.descendant(of: subjects, matching: find.text('Physics')));
      await tester.pumpAndSettle();
      expect(find.byType(PracticeScreen), findsOneWidget);
    });

    testWidgets('nothing answered yet: no subjects', (tester) async {
      await pumpHome(tester, streak: Streak.none);
      await _scrollTo(tester, find.byKey(const Key('home-link-dates')));
      expect(find.byKey(const Key('home-subjects')), findsNothing);
    });

    testWidgets("the next date of the target's university first (DU); it opens the university, All dates the list", (
      tester,
    ) async {
      await pumpHome(tester, streak: Streak.none);
      final dates = find.byKey(const Key('home-link-dates'));
      await _scrollTo(tester, dates);
      // JU's exam is sooner, but the target is DU's Unit A
      final du = find.descendant(of: dates, matching: find.text('Applications open: DU'));
      final ju = find.descendant(of: dates, matching: find.text('Exam: JU'));
      expect(tester.getTopLeft(du).dy, lessThan(tester.getTopLeft(ju).dy));
      expect(find.descendant(of: dates, matching: find.text('5 January 2027 · in 13 days')), findsOneWidget);
      await tester.tap(du);
      await tester.pumpAndSettle();
      expect(tester.widget<UniversityScreen>(find.byType(UniversityScreen)).universityId, 'DU');
      await tester.pumpWidget(const SizedBox());
      await pumpHome(tester, streak: Streak.none);
      await _scrollTo(tester, find.byKey(const Key('home-all-dates')));
      await tester.tap(find.byKey(const Key('home-all-dates')));
      await tester.pumpAndSettle();
      expect(find.byType(UniversitiesScreen), findsOneWidget);
    });

    testWidgets('a day the GST universities share is named after the test, not after one of them', (tester) async {
      await pumpApp(
        tester,
        papers: FakePapersRepository(),
        activity: activity,
        clock: () => now,
        guide: FakeGuideRepository.of(
          guideJson([
            for (final id in ['BU', 'IU'])
              university(
                id,
                extra: {
                  'profile': {
                    'ownership': 'public',
                    'category': 'general',
                    'admission_test': 'gst',
                    'sources': ['s1'],
                  },
                  'sources': [source('s1'), source('circ')],
                  'units': [unit('A', exam: '2027-03-27')],
                },
              ),
          ]),
        ),
      );
      final dates = find.byKey(const Key('home-link-dates'));
      await _scrollTo(tester, dates);
      expect(find.descendant(of: dates, matching: find.text('Exam: GST cluster test')), findsOneWidget);
    });

    testWidgets("a university's units that share a day are one line, so two different dates are shown", (tester) async {
      await pumpApp(
        tester,
        papers: FakePapersRepository(),
        activity: activity,
        clock: () => now,
        guide: FakeGuideRepository.of(
          guideJson([
            university(
              'BUP',
              extra: {
                'sources': [source('s1'), source('circ')],
                'units': [
                  for (final id in ['A', 'B', 'C']) unit(id, closes: '2027-01-05', exam: '2027-01-16'),
                ],
              },
            ),
          ]),
        ),
        overrides: [
          streakProvider.overrideWith((ref) => Stream.value(Streak.none)),
          guideClockProvider.overrideWithValue(() => DateTime(2026, 12, 23, 10)),
        ],
      );
      final dates = find.byKey(const Key('home-link-dates'));
      await _scrollTo(tester, dates);
      expect(find.descendant(of: dates, matching: find.text('Last day to apply: BUP')), findsOneWidget);
      expect(find.descendant(of: dates, matching: find.text('Exam: BUP')), findsOneWidget);
    });

    testWidgets('Bangla: the date in Bangla', (tester) async {
      await pumpHome(tester, locale: const Locale('bn'), streak: Streak.none);
      final dates = find.byKey(const Key('home-link-dates'));
      await _scrollTo(tester, dates);
      expect(find.descendant(of: dates, matching: find.textContaining('৫ জানুয়ারী ২০২৭ · ১৩ দিন পর')), findsOneWidget);
    });

    testWidgets('no upcoming date (or no guide yet): the link still leads to the dates', (tester) async {
      await pumpApp(
        tester,
        papers: FakePapersRepository(),
        activity: activity,
        clock: () => now,
        overrides: [streakProvider.overrideWith((ref) => Stream.value(Streak.none))],
      );
      final dates = find.byKey(const Key('home-link-dates'));
      await _scrollTo(tester, dates);
      expect(
        find.descendant(of: dates, matching: find.text('Application and exam dates for every university')),
        findsOneWidget,
      );
    });
  });

  testWidgets('TalkBack can use the target, the streak and the big number: each one button with its own words', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    activity.value = busy();
    await pumpHome(tester, duExam: '2027-01-02');
    for (final (key, label) in [
      ('home-target', 'DU Unit-A (Science), Bangla version. Change your target'),
      ('home-streak', '6 days in a row'),
      ('home-figure', '10 days to the exam'),
    ]) {
      final node = tester.getSemantics(find.byKey(Key(key)));
      expect(node, isSemantics(label: label, isButton: true, hasTapAction: true), reason: key);
    }
    tester.semantics.tap(find.semantics.byLabel('10 days to the exam'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('^Readiness estimate: ')), findsOneWidget);
    semantics.dispose();
  });

  for (final locale in const [Locale('en'), Locale('bn')]) {
    for (final brightness in Brightness.values) {
      testWidgets(
        '${brightness.name}, text scale 2.0 on 360 dp (${locale.languageCode}): the whole page, no overflow',
        (tester) async {
          _phone(tester);
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
          activity.value = busy();
          await pumpHome(tester, locale: locale, textScale: 2);
          for (final key in const ['home-mission', 'home-link-dates', 'home-all-dates']) {
            await _scrollTo(tester, find.byKey(Key(key)));
            expect(tester.takeException(), isNull, reason: key);
            final rect = tester.getRect(find.byKey(Key(key)));
            expect(rect.left >= 0 && rect.right <= 360, isTrue, reason: '$key $rect');
          }
          expect(Theme.of(tester.element(find.byKey(const Key('home-link-dates')))).brightness, brightness);
        },
      );
    }
  }

  testWidgets("Reduce Motion: the mission's ticks change without animating", (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = _ReducedMotion();
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    activity.value = busy();
    await pumpHome(tester);
    await _scrollTo(tester, find.byKey(const Key('home-mission')));
    for (final bubble in tester.widgetList<AnimatedContainer>(
      find.descendant(of: find.byKey(const Key('home-mission')), matching: find.byType(AnimatedContainer)),
    )) {
      expect(bubble.duration, Duration.zero);
    }
  });
}
