// F060: Delete my course data in Settings (FR-9.3): only when signed in; asks first; deletes on course-service, then on
// this phone; a failure deletes nothing on the phone. EN and BN, text scale 2.0. No real server.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/core/api/campus365_api.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/auth/session.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/db/exam_store.dart';
import 'package:studyroom_course/features/settings/presentation/settings_screen.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/auth_fakes.dart';
import '../../helpers/exam_fakes.dart';
import '../../helpers/sync_fakes.dart';

void main() {
  late AppDatabase db;
  late FakeCourseApi api;
  late FakeCampus365Api c365;

  setUp(() {
    db = memoryDatabase();
    api = FakeCourseApi();
    c365 = FakeCampus365Api();
  });

  Future<void> open(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    bool demo = false,
    double textScale = 1,
    ExamStore? examStore,
  }) async {
    await tester.runAsync(
      () => seedSubmittedExam(
        db,
        attemptId: 'a1',
        startedAt: DateTime.utc(2026, 12, 24, 9),
        ownerUid: testUid,
        result: resultText(),
      ),
    );
    await pumpApp(
      tester,
      locale: locale,
      textScale: textScale,
      token: demo ? null : 'test-token',
      uids: MemoryTokenStore(testUid),
      database: db,
      target: MemoryTargetStore('DU-A-bn'),
      courseApi: api,
      api: c365,
      examStore: examStore,
    );
    final bn = locale.languageCode == 'bn';
    if (demo) {
      final tryDemo = find.text(bn ? 'আগে একটু ঘুরে দেখি' : 'Look around first');
      await tester.ensureVisible(tryDemo);
      await tester.tap(tryDemo);
      await tester.pumpAndSettle();
    }
    await openProfile(tester, bn: bn);
    await tester.tap(find.byTooltip(bn ? 'সেটিংস' : 'Settings'));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    final f = find.text(text);
    await tester.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<int> exams() async => (await sessions(db)).length;

  testWidgets('asks first; "No, keep it" deletes nothing', (tester) async {
    await open(tester);
    await tapText(tester, 'Delete my course data');
    expect(find.text('Delete all your course data?'), findsOneWidget);
    expect(find.textContaining('for good'), findsOneWidget);
    expect(find.textContaining('Campus365 account'), findsOneWidget);
    await tester.tap(find.text('No, keep it'));
    await tester.pumpAndSettle();
    expect(api.deletes, isEmpty);
    expect(await tester.runAsync(() => exams()), 1);
  });

  testWidgets('"Delete": course-service first with the token, then this phone; the student stays signed in', (
    tester,
  ) async {
    await open(tester);
    await tapText(tester, 'Delete my course data');
    await tester.tap(find.widgetWithText(FilledButton, 'Delete everything'));
    await tester.pumpAndSettle();
    expect(api.deletes, ['test-token']);
    expect(await tester.runAsync(() => exams()), 0, reason: "the phone's exams are gone too");
    expect(find.text('Your course data is deleted.'), findsOneWidget);
    expect(find.byType(SettingsScreen), findsOneWidget);
    final session = ProviderScope.containerOf(tester.element(find.byType(SettingsScreen))).read(sessionProvider);
    expect(session.value, isA<SignedIn>());
  });

  testWidgets('offline: nothing is deleted on the phone, and it says so', (tester) async {
    api.onDeleteMe = () async => throw const CourseApiUnavailable('delete_me');
    await open(tester);
    await tapText(tester, 'Delete my course data');
    await tester.tap(find.widgetWithText(FilledButton, 'Delete everything'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Nothing was deleted'), findsOneWidget);
    expect(await tester.runAsync(() => exams()), 1);
  });

  Future<void> confirm(WidgetTester tester) async {
    await tapText(tester, 'Delete my course data');
    await tester.tap(find.widgetWithText(FilledButton, 'Delete everything'));
    await tester.pumpAndSettle();
  }

  Session session(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(sessionProvider).value!;

  testWidgets('a refused token is refreshed once and the delete sent again with the fresh one (Rule I4)', (
    tester,
  ) async {
    c365.onRefresh = () async => 'fresh-token';
    c365.meByToken['fresh-token'] = () async => testUser;
    api.onDeleteMe = () async {
      if (api.deletes.length == 1) throw const CourseApiUnauthorized('delete_me', 401);
    };
    await open(tester);
    await confirm(tester);
    expect(api.deletes, ['test-token', 'fresh-token']);
    expect(find.text('Your course data is deleted.'), findsOneWidget);
    expect(await tester.runAsync(() => exams()), 0);
    expect(session(tester), isA<SignedIn>());
  });

  testWidgets('a refresh Campus365 refuses: the session ends, nothing is deleted, sign in again', (tester) async {
    api.onDeleteMe = () async => throw const CourseApiUnauthorized('delete_me', 401);
    await open(tester); // the fake's refresh is refused by default
    await confirm(tester);
    expect(api.deletes, ['test-token'], reason: 'no second try without a fresh token');
    expect(find.text('Your sign-in has ended. Sign in again to delete your data.'), findsOneWidget);
    expect(session(tester), isA<SignedOut>().having((s) => s.reason, 'reason', SignedOutReason.expired));
    expect(await tester.runAsync(() => exams()), 1);
  });

  testWidgets('the fresh token refused too: the session ends, nothing is deleted', (tester) async {
    c365.onRefresh = () async => 'fresh-token';
    c365.meByToken['fresh-token'] = () async => testUser;
    api.onDeleteMe = () async => throw const CourseApiUnauthorized('delete_me', 401);
    await open(tester);
    await confirm(tester);
    expect(api.deletes, ['test-token', 'fresh-token']);
    expect(find.text('Your sign-in has ended. Sign in again to delete your data.'), findsOneWidget);
    expect(session(tester), isA<SignedOut>());
    expect(await tester.runAsync(() => exams()), 1);
  });

  testWidgets("Campus365 can't be reached for the refresh: offline, still signed in, nothing deleted", (tester) async {
    c365.onRefresh = () async => throw const Campus365Unavailable('refresh');
    api.onDeleteMe = () async => throw const CourseApiUnauthorized('delete_me', 401);
    await open(tester);
    await confirm(tester);
    expect(find.textContaining("Campus365 couldn't be reached to renew your sign-in"), findsOneWidget);
    expect(session(tester), isA<SignedIn>());
    expect(await tester.runAsync(() => exams()), 1);
  });

  testWidgets('course-service refuses for another reason (e.g. an older server): "refused", nothing deleted', (
    tester,
  ) async {
    api.onDeleteMe = () async => throw const CourseApiNotFound('delete_me', 404);
    await open(tester);
    await confirm(tester);
    expect(
      find.text("The course server didn't accept the request. Nothing was deleted. Try again later."),
      findsOneWidget,
    );
    expect(await tester.runAsync(() => exams()), 1);
  });

  testWidgets("deleted on the server but the phone can't be cleared: it says so; still signed in", (tester) async {
    await open(tester, examStore: _BrokenStore(db));
    await confirm(tester);
    expect(api.deletes, ['test-token'], reason: 'the server got its delete');
    expect(find.text("Deleted from the course server, but not from this phone. Try again."), findsOneWidget);
    expect(session(tester), isA<SignedIn>());
  });

  testWidgets('the demo has nothing on a server: no delete row', (tester) async {
    await open(tester, demo: true);
    expect(find.text('Delete my course data', skipOffstage: false), findsNothing);
  });

  testWidgets('Bangla', (tester) async {
    await open(tester, locale: const Locale('bn'));
    await tapText(tester, 'আমার কোর্সের তথ্য মোছো');
    expect(find.text('সব কোর্সের তথ্য মুছে ফেলবে?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'সব মুছে ফেলো'));
    await tester.pumpAndSettle();
    expect(find.text('তোমার কোর্সের তথ্য মুছে গেছে।'), findsOneWidget);
  });

  group('text scale 2.0 on a 360×690 phone', () {
    for (final locale in const [Locale('en'), Locale('bn')]) {
      testWidgets('the row and the dialog fit; both buttons can be reached (${locale.languageCode})', (tester) async {
        tester.view.physicalSize = const Size(360, 690);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final bn = locale.languageCode == 'bn';
        await open(tester, locale: locale, textScale: 2);
        await tapText(tester, bn ? 'আমার কোর্সের তথ্য মোছো' : 'Delete my course data');
        expect(tester.takeException(), isNull);
        final delete = find.widgetWithText(FilledButton, bn ? 'সব মুছে ফেলো' : 'Delete everything');
        await tester.ensureVisible(delete);
        await tester.pumpAndSettle();
        expect(delete.hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });
}

Future<List<Object>> sessions(AppDatabase db) => db.select(db.examSessions).get();

/// A phone whose storage can't be cleared.
class _BrokenStore extends ExamStore {
  _BrokenStore(super.db);

  @override
  Future<void> clear() => Future.error(StateError('storage'));
}
