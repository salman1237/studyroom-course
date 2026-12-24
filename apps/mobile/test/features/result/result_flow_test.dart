// F039 through the app: hand-in → result → sync, and what the stored mocks feed (FR-5.1, FR-5.4, NFR-R3).
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/router.dart';
import 'package:studyroom_course/app/routes.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/db/exam_store.dart';
import 'package:studyroom_course/features/papers/data/catalog.dart';
import 'package:studyroom_course/features/result/domain/correction.dart';
import 'package:studyroom_course/features/result/presentation/result_screen.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/auth_fakes.dart';
import '../../helpers/exam_fakes.dart';
import '../../helpers/papers_fakes.dart';
import '../../helpers/sync_fakes.dart';

void main() {
  late AppDatabase db;
  late FakePapersRepository papers;
  late FakeCourseApi api;
  late FakeExamClock clock;
  late DateTime syncNow;

  setUp(() {
    papers = FakePapersRepository()..bundles['DU_A_2025-26'] = paperText(noteCode: 'DU_A_2025-26', language: 'bn');
    api = FakeCourseApi();
    clock = FakeExamClock(DateTime.now().toUtc());
    syncNow = DateTime.now().toUtc();
  });

  GoRouterLike router(WidgetTester tester) =>
      GoRouterLike(ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).read(routerProvider));

  Future<void> pump(WidgetTester tester, {MemoryTokenStore? uids, Locale locale = const Locale('en')}) async {
    db = memoryDatabase();
    await pumpApp(
      tester,
      locale: locale,
      database: db,
      papers: papers,
      examClock: clock,
      examTick: const Duration(days: 1),
      uids: uids ?? MemoryTokenStore(testUid),
      courseApi: api,
      syncClock: () => syncNow,
    );
  }

  Future<void> reveal(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      100,
      scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first,
    );
    await tester.pumpAndSettle();
  }

  /// Start sheet → Start → choose → Submit → confirm: ends on the result screen.
  Future<void> takeMock(WidgetTester tester) async {
    router(tester).push(Routes.startPaper('DU_A_2025-26'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(FilledButton));
    await tester.pump();
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel(RegExp('^Option ক')).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('exam-submit')));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.byType(FilledButton)));
    await tester.pumpAndSettle();
  }

  testWidgets('a signed-in mock: the result at once, then sent once and checked by the server', (tester) async {
    await pump(tester);
    await takeMock(tester);
    expect(find.byType(ResultScreen), findsOneWidget);
    expect(api.posts, hasLength(1));
    await reveal(tester, find.text('Checked by the server.'));
    final exam = (await tester.runAsync(() => ExamStore(db).running()));
    expect(exam, isNull);
    expect(await tester.runAsync(() => ExamStore(db).queuedCount()), 0);
  });

  testWidgets('offline: "not sent yet"; back online and in the app again, sent once, and the screen says so', (
    tester,
  ) async {
    api.onSubmit = (_) async => throw const CourseApiUnavailable('attempts');
    await pump(tester);
    await takeMock(tester);
    await reveal(tester, find.text("Not sent yet. It will be sent when you're online."));
    api.onSubmit = (payload) async => serverResult(payload);
    syncNow = syncNow.add(const Duration(minutes: 1)); // past its retry time
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(api.posts, hasLength(2));
    expect(api.posts.toSet(), hasLength(1)); // the same body
    expect(find.text('Checked by the server.'), findsOneWidget);
  });

  testWidgets('a corrected answer key (F052): back in the app, the result reads the new mark and Course home says so', (
    tester,
  ) async {
    await pump(tester);
    await takeMock(tester);
    final id = (await tester.runAsync(() => db.select(db.examSessions).getSingle()))!.attemptId;
    final before = (await tester.runAsync(() => ExamStore(db).result(id)))!;
    final oldMark = (jsonDecode(before.resultJson) as Map)['mark'] as String;
    expect(oldMark, isNot('-9.75'));
    expect(find.textContaining('-9.75'), findsNothing);
    // course-service imports a corrected release and re-grades the stored attempt
    final v2 = paperText(noteCode: 'DU_A_2025-26', release: 'v2-test', language: 'bn');
    api.onBundle = (code, release) async =>
        release == 'v2-test' ? BundleBody(Bundle.parse(code, v2), null) : throw const CourseApiNotFound('bundle', 404);
    api.onCorrections = () async => [
      Correction.fromJson({
        'correction_id': 'c1',
        'attempt_id': id,
        'note_code': 'DU_A_2025-26',
        'course_id': 'DU-A-bn',
        'mode': 'mock',
        'from_release': 'v1-test',
        'to_release': 'v2-test',
        'old_mark': oldMark,
        'new_mark': '-9.75',
      }),
    ];
    api.onAttempt = (attemptId) async => jsonEncode({
      ...jsonDecode(serverResult(api.posts.single, mark: '-9.75', stored: true)) as Map,
      'release': 'v2-test',
      'grade_matches_client': null,
    });
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(api.seen, ['c1']);
    expect((await tester.runAsync(() => ExamStore(db).exam(id)))!.release, 'v2-test');
    expect(find.textContaining('−9.75'), findsWidgets, reason: 'the result screen reads the stored result again');
    router(tester).go(Routes.home);
    await tester.pumpAndSettle();
    expect(
      find.text('2025–26 admission test: the answer key was corrected. Your mark changed from $oldMark to −9.75.'),
      findsOneWidget,
    );
  });

  testWidgets('a demo mock is never sent', (tester) async {
    db = memoryDatabase();
    await pumpApp(
      tester,
      token: null,
      database: db,
      papers: papers,
      examClock: clock,
      examTick: const Duration(days: 1),
      uids: MemoryTokenStore(testUid),
      courseApi: api,
    );
    await tester.ensureVisible(find.text('Try the demo')); // below the brand header on a short screen
    await tester.pump();
    await tester.tap(find.text('Try the demo'));
    await tester.pumpAndSettle();
    await takeMock(tester);
    expect(find.byType(ResultScreen), findsOneWidget);
    await reveal(tester, find.text('Demo: kept on this phone only.'));
    expect(api.posts, isEmpty);
  });

  testWidgets("a stored mock feeds Course home's readiness and its paper's best score", (tester) async {
    db = memoryDatabase();
    await tester.runAsync(
      () => seedSubmittedExam(
        db,
        attemptId: 'a1',
        startedAt: DateTime.now().toUtc().subtract(const Duration(hours: 1)),
        result: resultText(percent: '68.6'),
        source: 'server',
      ),
    );
    await pumpApp(tester, database: db, papers: papers, uids: MemoryTokenStore(testUid), courseApi: api);
    // round(0.6 × 68.6 + 0.3 × 0 coverage + 0.1 × 43 min / 300 × 100) = round(42.59) = 43
    expect(find.text('43'), findsOneWidget);
    expect(find.text('Appears after your first mock.'), findsNothing);
    await tester.tap(find.text('Papers'));
    await tester.pumpAndSettle();
    expect(find.text('Best: 68.6%'), findsOneWidget);
  });

  testWidgets('sign-out says when submitted mocks have not been sent yet (they would be lost)', (tester) async {
    db = memoryDatabase();
    await tester.runAsync(
      () => seedSubmittedExam(db, attemptId: 'a1', startedAt: DateTime.now().toUtc(), result: resultText()),
    );
    api.onSubmit = (_) async => throw const CourseApiUnavailable('attempts');
    await pumpApp(tester, database: db, papers: papers, uids: MemoryTokenStore(testUid), courseApi: api);
    await tester.tap(find.byTooltip('Sign out'));
    await tester.pumpAndSettle();
    expect(find.textContaining("1 mock hasn't been sent yet and will be lost."), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
  });

  testWidgets('sign-out with nothing waiting: the usual words only', (tester) async {
    await pump(tester);
    await tester.tap(find.byTooltip('Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Your answers and progress on this phone will be removed.'), findsOneWidget);
    expect(find.textContaining('sent yet'), findsNothing);
  });

  testWidgets('a launch check saves the uid and claims ownerless exams; a sign-in passes its uid', (tester) async {
    final tokens = MemoryTokenStore('test-token');
    final spy = SpyPrivateData(tokens);
    await pumpApp(tester, tokens: tokens, privateData: spy, papers: papers, courseApi: api);
    expect(spy.confirmedAsUids, [testUid]);
    await tester.tap(find.byTooltip('Sign out'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), testEmail);
    await tester.enterText(find.byType(TextField).at(1), testPassword);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
    expect(spy.signedInAsUids, [testUid]);
  });
}

/// The router, with only what these tests use.
class GoRouterLike {
  GoRouterLike(this._router);

  final dynamic _router;

  void push(String location) => _router.push(location);

  void go(String location) => _router.go(location);
}
