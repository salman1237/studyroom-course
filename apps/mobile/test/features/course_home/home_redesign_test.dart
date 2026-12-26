// F092 (Redesign 2.0): Course home's username greeting, the stat tiles (streak, answered, mocks), today's mission,
// "See why" on the readiness hero and the quick links (weakest subject, next admission date), every number from what
// the phone already has; EN and BN, light and dark, text scale 2.0 on a 360 dp phone, Reduce Motion.

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/routes.dart';
import 'package:studyroom_course/domain/exact.dart';
import 'package:studyroom_course/features/course_home/domain/home.dart';
import 'package:studyroom_course/features/exam/presentation/start_sheet_screen.dart';
import 'package:studyroom_course/features/practice/presentation/practice_screen.dart';
import 'package:studyroom_course/features/progress/presentation/progress_screen.dart';
import 'package:studyroom_course/features/reminders/data/streak_data.dart';
import 'package:studyroom_course/features/reminders/domain/streak.dart';
import 'package:studyroom_course/features/universities/presentation/guide_text.dart';
import 'package:studyroom_course/features/universities/presentation/universities_screen.dart';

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
FakeGuideRepository guide() => FakeGuideRepository.of(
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

String _location(WidgetTester tester) =>
    GoRouter.of(tester.element(find.byType(Scaffold).first)).routerDelegate.currentConfiguration.uri.toString();

void main() {
  late FakeActivity activity;

  setUp(() => activity = FakeActivity());

  Future<void> pumpHome(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    double textScale = 1,
    Streak streak = const Streak(days: 6, studiedToday: true),
    String? token = 'test-token',
  }) => pumpApp(
    tester,
    locale: locale,
    textScale: textScale,
    token: token,
    papers: FakePapersRepository(),
    activity: activity,
    clock: () => now,
    guide: guide(),
    overrides: <Override>[
      streakProvider.overrideWith((ref) => Stream.value(streak)),
      guideClockProvider.overrideWithValue(() => DateTime(2026, 12, 23, 10)),
    ],
  );

  group('stat tiles', () {
    testWidgets('a new student: no row of zeros, the first step says what to do', (tester) async {
      await pumpHome(tester, streak: Streak.none);
      expect(find.byKey(const Key('home-stat-answered')), findsNothing);
      expect(find.byKey(const Key('home-stat-mocks')), findsNothing);
      expect(find.byKey(const Key('home-stat-streak')), findsNothing);
      expect(find.text('Take your first mock'), findsOneWidget);
    });

    testWidgets('the streak, the answers in this course and the mocks taken, as stored', (tester) async {
      activity.value = busy();
      await pumpHome(tester);
      await _scrollTo(tester, find.byKey(const Key('home-stat-mocks')));
      expect(find.bySemanticsLabel('6, Day streak'), findsOneWidget);
      expect(find.bySemanticsLabel('42, Answered'), findsOneWidget); // 15 + 15 + 12, blanks and held not counted
      expect(find.bySemanticsLabel('2, Mocks taken'), findsOneWidget);
    });

    testWidgets('a streak that cannot be read leaves its tile away; the others stay', (tester) async {
      activity.value = busy();
      await pumpApp(
        tester,
        papers: FakePapersRepository(),
        activity: activity,
        clock: () => now,
        guide: guide(),
        overrides: [streakProvider.overrideWith((ref) => Stream<Streak>.error(StateError('unreadable')))],
      );
      await _scrollTo(tester, find.byKey(const Key('home-stat-mocks')));
      expect(find.byKey(const Key('home-stat-streak')), findsNothing);
      expect(find.byKey(const Key('home-stat-answered')), findsOneWidget);
    });

    testWidgets('Answered opens Progress', (tester) async {
      activity.value = busy();
      await pumpHome(tester);
      await _scrollTo(tester, find.byKey(const Key('home-stat-answered')));
      await tester.tap(find.byKey(const Key('home-stat-answered')));
      await tester.pumpAndSettle();
      expect(find.byType(ProgressScreen), findsOneWidget);
    });

    testWidgets('Bangla: Bangla digits and labels', (tester) async {
      activity.value = busy();
      await pumpHome(tester, locale: const Locale('bn'));
      await _scrollTo(tester, find.byKey(const Key('home-stat-mocks')));
      expect(find.bySemanticsLabel('৬, টানা দিন'), findsOneWidget);
      expect(find.bySemanticsLabel('৪২, উত্তর দেওয়া'), findsOneWidget);
      expect(find.bySemanticsLabel('২, দেওয়া মক'), findsOneWidget);
    });

    void expectNothingShrunk(WidgetTester tester) {
      for (final key in const ['home-stat-streak', 'home-stat-answered', 'home-stat-mocks']) {
        final texts = find.descendant(of: find.byKey(Key(key)), matching: find.byType(Text));
        expect(texts, findsNWidgets(2), reason: key);
        for (final text in texts.evaluate()) {
          final paragraph = text.renderObject! as RenderParagraph;
          final shown = tester.getRect(find.byWidget(text.widget)).width;
          expect(
            shown,
            greaterThanOrEqualTo(paragraph.size.width - 0.5),
            reason: '$key: ${(text.widget as Text).data}',
          );
        }
      }
    }

    double top(WidgetTester tester, String key) => tester.getRect(find.byKey(Key(key))).top;

    testWidgets('a wide screen: all three side by side', (tester) async {
      activity.value = busy();
      await pumpHome(tester); // the test surface is 800 dp wide
      await _scrollTo(tester, find.byKey(const Key('home-stat-mocks')));
      expect(top(tester, 'home-stat-streak'), top(tester, 'home-stat-mocks'));
      expect(top(tester, 'home-stat-answered'), top(tester, 'home-stat-mocks'));
      expectNothingShrunk(tester);
    });

    for (final locale in const [Locale('en'), Locale('bn')]) {
      for (final scale in const [1.0, 1.3, 2.0]) {
        testWidgets(
          'a 360 dp phone at text scale $scale (${locale.languageCode}): as many across as fit, none shrunk',
          (tester) async {
            _phone(tester);
            activity.value = busy();
            await pumpHome(tester, locale: locale, textScale: scale);
            await _scrollTo(tester, find.byKey(const Key('home-stat-mocks')));
            expectNothingShrunk(tester);
            expect(tester.takeException(), isNull);
            final width = tester.getRect(find.byKey(const Key('home-stat-streak'))).width;
            expect(tester.getRect(find.byKey(const Key('home-stat-mocks'))).width, width); // one size for all three
          },
        );
      }
    }

    testWidgets('at text scale 2.0 on 360 dp: one tile a row', (tester) async {
      _phone(tester);
      activity.value = busy();
      await pumpHome(tester, textScale: 2);
      await _scrollTo(tester, find.byKey(const Key('home-stat-mocks')));
      final streak = tester.getRect(find.byKey(const Key('home-stat-streak')));
      final answered = tester.getRect(find.byKey(const Key('home-stat-answered')));
      final mocks = tester.getRect(find.byKey(const Key('home-stat-mocks')));
      expect(answered.top, greaterThan(streak.bottom));
      expect(mocks.top, greaterThan(answered.bottom));
    });
  });

  group("today's mission", () {
    Finder item(String text) => find.bySemanticsLabel(text);

    testWidgets('nothing today: 0 of 3; Start opens Practice', (tester) async {
      await pumpHome(tester, streak: Streak.none);
      await _scrollTo(tester, find.byKey(const Key('home-mission')));
      expect(find.text('0 of 3 done'), findsOneWidget);
      expect(item('Answer a question: not yet'), findsOneWidget);
      expect(item('Take a timed mock: not yet'), findsOneWidget);
      expect(item('Drill a subject: not yet'), findsOneWidget);
      await tester.tap(find.descendant(of: find.byKey(const Key('home-mission')), matching: find.text('Start')));
      await tester.pumpAndSettle();
      expect(find.byType(PracticeScreen), findsOneWidget);
    });

    testWidgets('answered today, no mock yet: 1 of 3; Start opens the next paper', (tester) async {
      activity.value = CourseActivity(
        mocks: [_mock('DU_A_2025-26', '60', DateTime(2026, 12, 20, 9))],
        subjects: const [SubjectTally(subject: 'physics', right: 3, wrong: 1)],
      );
      await pumpHome(tester);
      await _scrollTo(tester, find.byKey(const Key('home-mission')));
      expect(find.text('1 of 3 done'), findsOneWidget);
      expect(item('Answer a question: done'), findsOneWidget);
      expect(item('Take a timed mock: not yet'), findsOneWidget);
      await tester.tap(find.descendant(of: find.byKey(const Key('home-mission')), matching: find.text('Start')));
      await tester.pumpAndSettle();
      expect(find.byType(StartSheetScreen), findsOneWidget);
      // the paper Continue suggests (the newest one without a mock), not another
      final expected = nextStep(FakePapersRepository().sets['DU-A-bn']!, activity.value) as NextPaper;
      expect(tester.widget<StartSheetScreen>(find.byType(StartSheetScreen)).noteCode, expected.set.noteCode);
      expect(expected.set.noteCode, isNot('DU_A_2025-26')); // the one already taken
    });

    testWidgets('a mock today, the drill left: 2 of 3; Start opens Practice', (tester) async {
      activity.value = busy();
      await pumpHome(tester);
      await _scrollTo(tester, find.byKey(const Key('home-mission')));
      expect(find.text('2 of 3 done'), findsOneWidget);
      expect(item('Take a timed mock: done'), findsOneWidget);
      expect(item('Drill a subject: not yet'), findsOneWidget); // yesterday's drill doesn't count today
      await tester.tap(find.descendant(of: find.byKey(const Key('home-mission')), matching: find.text('Start')));
      await tester.pumpAndSettle();
      expect(find.byType(PracticeScreen), findsOneWidget);
    });

    testWidgets('all three: well done, no Start', (tester) async {
      activity.value = busy(drillToday: true);
      await pumpHome(tester);
      await _scrollTo(tester, find.byKey(const Key('home-mission')));
      expect(find.text('3 of 3 done'), findsOneWidget);
      expect(find.text('All done for today. Well done!'), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('home-mission')), matching: find.text('Start')), findsNothing);
    });

    testWidgets('Bangla: the count with Bangla digits', (tester) async {
      activity.value = busy();
      await pumpHome(tester, locale: const Locale('bn'));
      await _scrollTo(tester, find.byKey(const Key('home-mission')));
      expect(find.text('৩টির মধ্যে ২টি শেষ'), findsOneWidget);
      expect(item('সময় ধরে একটি মক দিন: শেষ'), findsOneWidget);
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

    testWidgets('the weakest subject (once it has 10 answers) opens Practice on it', (tester) async {
      activity.value = busy();
      await pumpHome(tester);
      final weak = find.byKey(const Key('home-link-weak'));
      await _scrollTo(tester, weak);
      expect(find.descendant(of: weak, matching: find.text('Fix weak spots')), findsOneWidget);
      expect(find.descendant(of: weak, matching: find.text('Physics')), findsOneWidget);
      await tester.tap(weak);
      await tester.pumpAndSettle();
      expect(_location(tester), Routes.practiceIn('physics'));
    });

    testWidgets('no subject has 10 answers yet: no weak-spot link', (tester) async {
      activity.value = CourseActivity(
        mocks: [_mock('DU_A_2025-26', '60', DateTime(2026, 12, 20, 9))],
        subjects: const [SubjectTally(subject: 'physics', right: 3, wrong: 6)],
      );
      await pumpHome(tester);
      await _scrollTo(tester, find.byKey(const Key('home-link-dates')));
      expect(find.byKey(const Key('home-link-weak')), findsNothing);
    });

    testWidgets("the next date of the target's university first (DU), and it opens Universities", (tester) async {
      await pumpHome(tester, streak: Streak.none);
      final dates = find.byKey(const Key('home-link-dates'));
      await _scrollTo(tester, dates);
      // JU's exam is sooner, but the target is DU's Unit A
      expect(find.descendant(of: dates, matching: find.text('Applications open: DU, 5 January 2027')), findsOneWidget);
      await tester.tap(dates);
      await tester.pumpAndSettle();
      expect(find.byType(UniversitiesScreen), findsOneWidget);
    });

    testWidgets('Bangla: the date in Bangla', (tester) async {
      await pumpHome(tester, locale: const Locale('bn'), streak: Streak.none);
      final dates = find.byKey(const Key('home-link-dates'));
      await _scrollTo(tester, dates);
      expect(find.descendant(of: dates, matching: find.text('আবেদন শুরু: DU, ৫ জানুয়ারী ২০২৭')), findsOneWidget);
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

  testWidgets('the demo (no username): the greeting alone', (tester) async {
    await pumpHome(tester, token: null, streak: Streak.none);
    await tester.ensureVisible(find.text('Try the demo'));
    await tester.pump();
    await tester.tap(find.text('Try the demo'));
    await tester.pumpAndSettle();
    expect(find.text('Good morning'), findsOneWidget); // 10:00 on the phone's clock
    expect(find.textContaining('Good morning,'), findsNothing);
  });

  for (final (hour, en, bn) in const [(14, 'Good afternoon', 'শুভ অপরাহ্ন'), (20, 'Good evening', 'শুভ সন্ধ্যা')]) {
    testWidgets('the demo at $hour:00: "$en" / "$bn", without a name', (tester) async {
      for (final locale in const [Locale('en'), Locale('bn')]) {
        await tester.pumpWidget(const SizedBox());
        await pumpApp(
          tester,
          locale: locale,
          token: null,
          papers: FakePapersRepository(),
          activity: activity,
          clock: () => DateTime(2026, 12, 23, hour),
          guide: guide(),
          overrides: [streakProvider.overrideWith((ref) => Stream.value(Streak.none))],
        );
        final demo = locale.languageCode == 'bn' ? 'ডেমো চালু করুন' : 'Try the demo';
        await tester.ensureVisible(find.text(demo));
        await tester.pump();
        await tester.tap(find.text(demo));
        await tester.pumpAndSettle();
        final greeting = locale.languageCode == 'bn' ? bn : en;
        expect(find.text(greeting), findsOneWidget, reason: locale.languageCode);
        expect(find.textContaining('$greeting,'), findsNothing);
      }
    });
  }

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
          for (final key in const ['home-stat-mocks', 'home-mission', 'home-link-weak', 'home-link-dates']) {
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
    final switcher = tester.widget<AnimatedSwitcher>(
      find.descendant(of: find.byKey(const Key('home-mission')), matching: find.byType(AnimatedSwitcher)).first,
    );
    expect(switcher.duration, Duration.zero);
  });
}
