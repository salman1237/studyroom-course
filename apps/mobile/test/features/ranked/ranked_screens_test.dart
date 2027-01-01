// F050: a ranked mock in the whole app (router, real exam controller over an in-memory database, a fake clock, a fake
// course-service): the paper card, the start sheet, the exam, the result. EN and BN; text scale 2.0 on a 360×690 phone.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/router.dart';
import 'package:studyroom_course/app/routes.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/db/exam_store.dart';
import 'package:studyroom_course/features/exam/presentation/exam_screen.dart';
import 'package:studyroom_course/features/result/presentation/result_screen.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/exam_fakes.dart';
import '../../helpers/papers_fakes.dart';
import '../../helpers/ranked_fakes.dart';
import '../../helpers/sync_fakes.dart';

final now = DateTime.utc(2026, 12, 23, 10);

void main() {
  late FakePapersRepository papers;
  late FakeCourseApi api;
  late AppDatabase db;
  late FakeExamClock clock;

  setUp(() {
    papers =
        FakePapersRepository(
            sets: {
              'DU-A-bn': [testSet(rankedNoteCode, '2026-27', ranked: true), testSet('DU_A_2025-26', '2025-26')],
            },
          )
          ..bundles[rankedNoteCode] = withheldPaper()
          ..bundles['DU_A_2025-26'] = paperText(noteCode: 'DU_A_2025-26', language: 'bn');
    api = FakeCourseApi();
    api.onRankedStart = (nc) async => startAnswer(startedAt: now, serverTime: now);
    api.onRankedSubmit = (nc, payload) async => throw const CourseApiUnavailable('ranked_submit');
    clock = FakeExamClock(now);
  });

  GoRouter router(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).read(routerProvider);

  Future<void> pump(WidgetTester tester, {Locale locale = const Locale('en'), double textScale = 1}) async {
    await tester.pumpWidget(const SizedBox());
    db = memoryDatabase();
    await pumpApp(
      tester,
      locale: locale,
      textScale: textScale,
      papers: papers,
      database: db,
      examClock: clock,
      courseApi: api,
      syncClock: () => clock.now(),
    );
  }

  Finder scrollable() => find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first;

  Future<void> reveal(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(finder, 100, scrollable: scrollable());
    await tester.pumpAndSettle();
  }

  Future<void> openStart(WidgetTester tester) async {
    router(tester).push(Routes.startPaper(rankedNoteCode));
    await tester.pumpAndSettle();
  }

  Future<void> tapStart(WidgetTester tester, {String label = 'Start ranked mock'}) async {
    final start = find.widgetWithText(FilledButton, label);
    await reveal(tester, start);
    await tester.tap(start);
    await tester.pumpAndSettle();
  }

  /// Hands the running exam in from the exam screen (Submit, then the dialog's Submit).
  Future<void> handIn(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('exam-submit')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('exam-submit-confirm')));
    await tester.pumpAndSettle();
  }

  group('the paper card', () {
    testWidgets('says Ranked, what that means, and that it starts online; a mock does not', (tester) async {
      await pump(tester);
      await tester.tap(find.text('Papers'));
      await tester.pumpAndSettle();
      expect(find.text('Ranked'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Ranked mock: taken once, marked on the server')), findsOneWidget);
      expect(find.text('Starts online'), findsOneWidget);
    });

    testWidgets('in Bangla', (tester) async {
      await pump(tester, locale: const Locale('bn'));
      await tester.tap(find.text('প্রশ্নপত্র'));
      await tester.pumpAndSettle();
      expect(find.text('র‍্যাঙ্কড'), findsOneWidget);
      expect(find.text('শুরু করতে ইন্টারনেট লাগে'), findsOneWidget);
    });
  });

  group('the start sheet', () {
    testWidgets('says it is taken once, timed by the server, marked after the hand-in; nothing starts yet', (
      tester,
    ) async {
      await pump(tester);
      await openStart(tester);
      expect(find.textContaining('A ranked mock is taken once'), findsOneWidget);
      expect(find.textContaining("The server's clock times it"), findsOneWidget);
      expect(find.textContaining('Your mark and the answers appear after you hand in'), findsOneWidget);
      expect(find.textContaining('Starting needs the internet'), findsOneWidget);
      expect(find.textContaining('The timer starts when you tap Start'), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Start ranked mock'), findsOneWidget);
      expect(api.ranked, isEmpty);
      expect(await tester.runAsync(() => ExamStore(db).running()), isNull);
    });

    testWidgets('Start asks course-service, then runs the exam on its clock', (tester) async {
      api.onRankedStart = (nc) async =>
          startAnswer(startedAt: now.subtract(const Duration(minutes: 5)), serverTime: now);
      await pump(tester);
      await openStart(tester);
      await tapStart(tester);
      expect(api.ranked, ['start $rankedNoteCode']);
      expect(api.tokens.single, 'test-token');
      expect(find.byType(ExamScreen), findsOneWidget);
      expect(find.text('40:00'), findsOneWidget, reason: 'started 5 min ago on the server');
      final stored = (await tester.runAsync(() => ExamStore(db).running()))!;
      expect((stored.attemptId, stored.mode), (rankedAttemptId, 'ranked'));
    });

    for (final (what, failure, message) in [
      (
        'handed in already',
        const CourseApiConflict('ranked_start', 409),
        'You have already taken or started this ranked mock',
      ),
      ('no longer ranked', const CourseApiNotFound('ranked_start', 404), 'This paper is no longer a ranked mock.'),
      ('offline', const CourseApiUnavailable('ranked_start'), "Couldn't reach the server."),
      ('signed out on the server', const CourseApiUnauthorized('ranked_start', 401), 'Please sign in again.'),
    ]) {
      testWidgets('$what: it says so and nothing starts', (tester) async {
        api.onRankedStart = (nc) async => throw failure;
        tester.view.physicalSize = const Size(360, 690);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await pump(tester);
        await openStart(tester);
        await tester.tap(find.widgetWithText(FilledButton, 'Start ranked mock')); // without scrolling anywhere
        await tester.pumpAndSettle();
        // in view over the button, not below the fold: else it looks as if nothing happened
        expect(find.textContaining(message).hitTestable(), findsOneWidget);
        expect(find.byType(ExamScreen), findsNothing);
        expect(await tester.runAsync(() => ExamStore(db).running()), isNull);
      });
    }
  });

  group('the result', () {
    testWidgets('before course-service marks it: saved, marked on the server, nothing to review yet', (tester) async {
      await pump(tester);
      await openStart(tester);
      await tapStart(tester);
      await handIn(tester);
      expect(find.byType(ResultScreen), findsOneWidget);
      expect(find.textContaining('Ranked mock: the server marks it.'), findsOneWidget);
      expect(find.text('Your answers are safe'), findsOneWidget);
      expect(find.text('See the answers'), findsNothing, reason: 'the answers are not on the phone yet');
    });

    testWidgets('marked: the mark, counted in the ranking, and review', (tester) async {
      api.onRankedSubmit = (nc, payload) async => submitAnswer(payload);
      await pump(tester);
      await openStart(tester);
      await tapStart(tester);
      await handIn(tester);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      expect(api.ranked, ['start $rankedNoteCode', 'submit $rankedNoteCode']);
      expect(find.text('Ranked mock: counted in the ranking.'), findsOneWidget);
      expect(find.byKey(const Key('result-map')), findsOneWidget, reason: 'every question, each opening its answer');
    });

    testWidgets('marked late: not counted in the ranking (Bangla)', (tester) async {
      api.onRankedSubmit = (nc, payload) async => submitAnswer(payload, onTime: false);
      await pump(tester, locale: const Locale('bn'));
      await openStart(tester);
      await tapStart(tester, label: 'র‍্যাঙ্কড মক শুরু করো');
      await handIn(tester);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      expect(find.textContaining('তবে র‍্যাঙ্কিংয়ে গোনা হয়নি'), findsOneWidget);
    });
  });

  group('text scale 2.0 on a 360×690 phone', () {
    for (final locale in const [Locale('en'), Locale('bn')]) {
      testWidgets('nothing overflows on the ranked start sheet and its result (${locale.languageCode})', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(360, 690);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await pump(tester, locale: locale, textScale: 2);
        await openStart(tester);
        expect(tester.takeException(), isNull);
        final start = find.byType(FilledButton);
        await reveal(tester, start);
        expect(start.hitTestable(), findsOneWidget);
        await tester.tap(start);
        await tester.pumpAndSettle();
        expect(find.byType(ExamScreen), findsOneWidget);
        await handIn(tester);
        expect(find.byType(ResultScreen), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
