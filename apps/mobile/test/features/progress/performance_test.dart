// F133: "All your practice" on Progress, from course-service: everything together, question-bank practice too, also for a
// target without mocks; nothing of it in the demo, before the first answer, or when it can't be read.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/router.dart';
import 'package:studyroom_course/app/routes.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/features/leaderboard/presentation/leaderboard_screen.dart';
import 'package:studyroom_course/features/progress/domain/performance.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/auth_fakes.dart';
import '../../helpers/sync_fakes.dart';

const _json = {
  'answered': 1240,
  'right': 806,
  'accuracy': '65.0',
  'unverified': 17,
  'minutes': 930,
  'mocks': {'count': 4, 'average': '58.3', 'best': '68.1'},
  'drills': 5,
  'bank_practices': 12,
  'active_days': 9,
  'days': [
    {'day': '2026-12-25', 'answered': 90},
  ],
  'by_subject': [
    {'subject': 'physics', 'answered': 700, 'right': 490, 'accuracy': '70.0'},
    {'subject': 'chemistry', 'answered': 540, 'right': 316, 'accuracy': '58.5'},
  ],
  'xp': 1512,
};

void main() {
  late FakeCourseApi course;

  setUp(() => course = FakeCourseApi()..onPerformance = () async => Performance.fromJson(_json));

  Future<void> open(
    WidgetTester tester, {
    String target = 'DU-A-bn',
    Locale locale = const Locale('en'),
    double textScale = 1,
    bool demo = false,
  }) async {
    await tester.pumpWidget(const SizedBox());
    await pumpApp(
      tester,
      locale: locale,
      textScale: textScale,
      token: demo ? null : 'test-token',
      target: MemoryTargetStore(target),
      courseApi: course,
    );
    if (demo) {
      await tester.ensureVisible(find.text('Look around first'));
      await tester.tap(find.text('Look around first'));
      await tester.pumpAndSettle();
    }
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).read(routerProvider).go(Routes.progress);
    await tester.pumpAndSettle();
  }

  final section = find.byKey(const Key('performance'));

  Future<void> show(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      150,
      scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last,
    );
    await tester.pumpAndSettle();
  }

  testWidgets('everything together: answered (unverified ones too), right, minutes, days, each subject', (
    tester,
  ) async {
    await open(tester);
    await show(tester, find.text('All your practice'));
    for (final words in ['1,257, questions answered', '65.0%, right', '930, minutes', '9, active days in 30']) {
      expect(find.bySemanticsLabel(words), findsOneWidget, reason: words);
    }
    await show(tester, find.textContaining("Answers that aren't verified yet"));
    expect(find.descendant(of: section, matching: find.text('70.0%')), findsOneWidget);
    expect(find.descendant(of: section, matching: find.text('58.5%')), findsOneWidget);
  });

  testWidgets('a target without mocks: what was practised, and the way to the leaderboard', (tester) async {
    await open(tester, target: 'bank:RU');
    expect(section, findsOneWidget);
    await show(tester, find.text('Physics'));
    await open(tester, target: 'bank:RU');
    await tester.tap(find.byKey(const Key('leaderboard-link')));
    await tester.pumpAndSettle();
    expect(find.byType(LeaderboardScreen), findsOneWidget);
  });

  testWidgets('nothing answered yet: the page is as before; a target without mocks says what will show here', (
    tester,
  ) async {
    course.onPerformance = () async =>
        const Performance(answered: 0, accuracy: null, minutes: 0, activeDays: 0, subjects: []);
    await open(tester);
    expect(section, findsNothing);
    await open(tester, target: 'bank:RU');
    expect(section, findsNothing);
    expect(find.text('Nothing to show yet'), findsOneWidget);
    expect(find.byKey(const Key('bank-practise')), findsOneWidget);
  });

  testWidgets('offline: left out beside the mocks; a target without mocks says so, never that there is nothing', (
    tester,
  ) async {
    course.onPerformance = () async => throw const CourseApiUnavailable('performance');
    await open(tester);
    expect(section, findsNothing);
    await open(tester, target: 'bank:RU');
    expect(find.text('Nothing to show yet'), findsNothing);
    expect(find.text('Your progress is saved in your account. Connect to the internet to see it.'), findsOneWidget);
    course.onPerformance = () async => Performance.fromJson(_json);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(section, findsOneWidget);
  });

  testWidgets('only unverified answers so far: no percentage, and the page says why', (tester) async {
    course.onPerformance = () async => Performance.fromJson({
      ..._json, 'answered': 0, 'right': 0, 'accuracy': null, 'unverified': 20, 'by_subject': <Object?>[], //
    });
    await open(tester, target: 'bank:RU');
    expect(find.bySemanticsLabel('20, questions answered'), findsOneWidget);
    expect(find.textContaining('%'), findsNothing);
    expect(find.textContaining("Answers that aren't verified yet"), findsOneWidget);
  });

  testWidgets('the demo asks for nothing', (tester) async {
    await open(tester, demo: true);
    expect(course.performances, 0);
    expect(section, findsNothing);
  });

  for (final language in ['en', 'bn']) {
    testWidgets('text scale 2.0 on a 360×690 phone ($language): nothing overflows', (tester) async {
      tester.view.physicalSize = const Size(360, 690);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await open(tester, target: 'bank:RU', locale: Locale(language), textScale: 2);
      expect(tester.takeException(), isNull);
      if (language == 'bn') expect(find.text('১,২৫৭'), findsOneWidget);
      for (var i = 0; i < 8; i++) {
        await tester.drag(
          find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last,
          const Offset(0, -300),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });
  }

  for (final (what, json) in [
    ('not an object', <Object?>[]),
    ('no subjects', {..._json, 'by_subject': null}),
    ('a count that is none', {..._json, 'answered': '1240'}),
    ('an accuracy that is no number', {..._json, 'accuracy': 'good'}),
    (
      'a subject without its counts',
      {
        ..._json,
        'by_subject': [
          {'subject': 'physics'},
        ],
      },
    ),
  ]) {
    test('refused, never half-read: $what', () => expect(() => Performance.fromJson(json), throwsFormatException));
  }
}
