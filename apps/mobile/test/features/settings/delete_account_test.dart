// F119: Delete my account from Settings: what it says, the username typed to confirm, the request to course-service, then
// signed out with the phone cleared. EN and BN, text scale 2.0. No real server.
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/routes.dart';
import 'package:studyroom_course/core/api/campus365_api.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/auth/session.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/features/auth/presentation/sign_in_screen.dart';
import 'package:studyroom_course/features/settings/presentation/delete_account_screen.dart';
import 'package:studyroom_course/features/settings/presentation/settings_screen.dart';

import 'package:studyroom_course/features/result/data/attempt_sync.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/auth_fakes.dart';
import '../../helpers/exam_fakes.dart';
import '../../helpers/fake_http.dart';
import '../../helpers/sync_fakes.dart';

void main() {
  late AppDatabase db;
  late FakeCourseApi api;
  late FakeCampus365Api c365;
  late MemoryTokenStore tokens;

  setUp(() {
    db = memoryDatabase();
    api = FakeCourseApi();
    c365 = FakeCampus365Api();
    tokens = MemoryTokenStore('test-token');
  });

  Future<void> open(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    double textScale = 1,
    SpyPrivateData? privateData,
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
      tokens: tokens,
      uids: MemoryTokenStore(testUid),
      database: db,
      privateData: privateData,
      courseApi: api,
      api: c365,
    );
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go(Routes.settings);
    await tester.pumpAndSettle();
    final row = find.byKey(const Key('delete-account'));
    await tester.scrollUntilVisible(row, 200, scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.byType(DeleteAccountScreen), findsOneWidget);
  }

  FilledButton button(WidgetTester tester) => tester.widget<FilledButton>(find.byType(FilledButton));

  Future<void> confirm(WidgetTester tester, [String word = 'test-student']) async {
    final box = find.byKey(const Key('delete-account-word'));
    await tester.ensureVisible(box);
    await tester.enterText(box, word);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(FilledButton));
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
  }

  Future<int> exams(WidgetTester tester) async =>
      (await tester.runAsync(() => db.select(db.examSessions).get()))!.length;

  Session session(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(sessionProvider).value!;

  test('the call: POST /api/v1/me/account-deletion with the bearer token, no body of its own', () async {
    final adapter = FakeAdapter(json(202, {'requested_at': '2027-01-01T10:00:00Z'}));
    final dio = Dio(BaseOptions(baseUrl: 'https://course.test', validateStatus: (_) => true))
      ..httpClientAdapter = adapter;
    final course = CourseApi(dio, MemoryTokenStore());
    await course.requestAccountDeletion(token: 'test-token');
    final request = adapter.requests.single;
    expect((request.method, request.path), ('POST', '/api/v1/me/account-deletion'));
    expect(request.headers['Authorization'], 'Bearer test-token');
    adapter.reply = json(401, {});
    await expectLater(course.requestAccountDeletion(token: 'test-token'), throwsA(isA<CourseApiUnauthorized>()));
    adapter.reply = json(503, {});
    await expectLater(course.requestAccountDeletion(token: 'test-token'), throwsA(isA<CourseApiUnavailable>()));
  });

  testWidgets('says what goes now and later; the button waits for the exact username', (tester) async {
    await open(tester);
    expect(find.text('Deleted at once'), findsOneWidget);
    expect(find.text('Deleted after that'), findsOneWidget);
    expect(button(tester).onPressed, isNull);
    for (final wrong in ['test', 'Test-Student', 'DELETE']) {
      await tester.enterText(find.byKey(const Key('delete-account-word')), wrong);
      await tester.pump();
      expect(button(tester).onPressed, isNull, reason: wrong);
    }
    await tester.enterText(find.byKey(const Key('delete-account-word')), ' test-student ');
    await tester.pump();
    expect(button(tester).onPressed, isNotNull);
    expect(api.accountDeletions, isEmpty);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(await exams(tester), 1);
  });

  testWidgets('asked once, then signed out with the phone cleared, and told so at sign-in', (tester) async {
    await open(tester);
    await confirm(tester);
    expect(api.accountDeletions, ['test-token']);
    expect(c365.calls.last, 'logout test-token');
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(find.textContaining('Your request is in and your course data is deleted.'), findsOneWidget);
    expect(tokens.token, isNull);
    expect(await exams(tester), 0);
  });

  testWidgets('a double tap asks once, and back waits for the outcome', (tester) async {
    final answer = Completer<void>();
    api.onDeleteAccount = () => answer.future;
    await open(tester);
    await tester.enterText(find.byKey(const Key('delete-account-word')), 'test-student');
    await tester.pump();
    final tap = button(tester).onPressed!;
    tap();
    tap();
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byType(DeleteAccountScreen), findsOneWidget);
    answer.complete();
    await tester.pumpAndSettle();
    expect(api.accountDeletions, hasLength(1));
    expect(find.byType(SignInScreen), findsOneWidget);
  });

  for (final (error, words) in <(Exception, String)>[
    (const CourseApiUnavailable('d'), 'Your request may have arrived all the same'),
    (const CourseApiUnavailable('d', 502), 'Your request may have arrived all the same'),
    (const CourseApiUnavailable('d', 503), "This can't be done right now. Nothing was deleted."),
    (const CourseApiNotFound('d', 404), "The course server didn't accept the request."),
  ]) {
    testWidgets('$error: explained, still signed in, nothing gone from the phone', (tester) async {
      api.onDeleteAccount = () async => throw error;
      await open(tester);
      await confirm(tester);
      expect(find.textContaining(words), findsOneWidget);
      expect(find.byType(DeleteAccountScreen), findsOneWidget);
      expect(tokens.token, 'test-token');
      expect(await exams(tester), 1);
    });
  }

  testWidgets('a refused token is refreshed once and the request sent again (Rule I4)', (tester) async {
    c365
      ..onRefresh = (() async => 'fresh-token')
      ..meByToken['fresh-token'] = (() async => testUser);
    api.onDeleteAccount = () async {
      if (api.accountDeletions.length == 1) throw const CourseApiUnauthorized('d', 401);
    };
    await open(tester);
    await confirm(tester);
    expect(api.accountDeletions, ['test-token', 'fresh-token']);
    expect(find.byType(SignInScreen), findsOneWidget);
  });

  testWidgets('the sign-in has ended: nothing asked again, sign in first; the phone keeps its exams', (tester) async {
    api.onDeleteAccount = () async => throw const CourseApiUnauthorized('d', 401);
    await open(tester); // the fake's refresh is refused by default
    await confirm(tester);
    expect(api.accountDeletions, ['test-token']);
    expect(session(tester), isA<SignedOut>().having((s) => s.reason, 'reason', SignedOutReason.expired));
    expect(find.textContaining('Sign in again to delete your account.'), findsOneWidget);
    expect(await exams(tester), 1);
  });

  testWidgets('Campus365 out of reach for the refresh: nothing was deleted, still signed in', (tester) async {
    api.onDeleteAccount = () async => throw const CourseApiUnauthorized('d', 401);
    c365.onRefresh = () async => throw const Campus365Unavailable('refresh');
    await open(tester);
    await confirm(tester);
    expect(find.textContaining("Campus365 couldn't be reached"), findsOneWidget);
    expect(session(tester), isA<SignedIn>());
  });

  testWidgets("the request is in but the phone can't be cleared: signed out, and it says so", (tester) async {
    await open(tester);
    tokens.failClear = true;
    await confirm(tester);
    expect(find.textContaining("some data couldn't be removed from this phone"), findsOneWidget);
    expect(find.byType(SignInScreen), findsOneWidget);
  });

  testWidgets('a store that fails with an Error: the student still hears that the request is in', (tester) async {
    await open(tester, privateData: _BrokenWipe(tokens));
    await confirm(tester);
    expect(find.textContaining("some data couldn't be removed from this phone"), findsOneWidget);
    expect(find.byType(SignInScreen), findsOneWidget);
  });

  testWidgets('a mock still waiting to be sent is never sent, during the request or after it', (tester) async {
    final answer = Completer<void>();
    api.onDeleteAccount = () => answer.future;
    await open(tester);
    // handed in after the app's own run at launch, so still in the queue
    await tester.runAsync(
      () => seedSubmittedExam(db, attemptId: 'waiting', startedAt: DateTime.utc(2026, 12, 24, 9), ownerUid: testUid),
    );
    api.posts.clear();
    await tester.enterText(find.byKey(const Key('delete-account-word')), 'test-student');
    await tester.pump();
    button(tester).onPressed!();
    await tester.pump();
    final container = ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
    unawaited(container.read(attemptSyncProvider).run()); // as when the phone comes online meanwhile
    await tester.pump(const Duration(seconds: 1));
    expect(api.posts, isEmpty);
    answer.complete();
    await tester.pumpAndSettle();
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(api.posts, isEmpty);
    expect(await exams(tester), 0);
  });

  testWidgets('no username known (offline at launch): the word is DELETE', (tester) async {
    c365.meByToken = {'test-token': () async => throw const Campus365Unavailable('me')};
    await open(tester);
    expect(find.text('Type DELETE to confirm'), findsOneWidget);
    await confirm(tester, 'DELETE');
    expect(api.accountDeletions, hasLength(1));
  });

  testWidgets('the demo has no account: no row, and the address leads to Settings', (tester) async {
    await pumpApp(tester, api: c365, token: null);
    await tester.ensureVisible(find.text('Look around first'));
    await tester.tap(find.text('Look around first'));
    await tester.pumpAndSettle();
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go(Routes.deleteAccount);
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.byKey(const Key('delete-account')), findsNothing);
  });

  testWidgets('Bangla at text 2.0 on a small phone: every word whole, nothing overflows', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    api.onDeleteAccount = () async => throw const CourseApiUnavailable('d');
    await open(tester, locale: const Locale('bn'), textScale: 2);
    for (final words in ['সঙ্গে সঙ্গে মুছে যাবে', 'তারপর মুছে যাবে', 'নিশ্চিত করতে test-student লেখো']) {
      expect(tester.renderObject<RenderParagraph>(find.text(words)).didExceedMaxLines, isFalse, reason: words);
    }
    await confirm(tester);
    final said = tester.getRect(find.textContaining('অনুরোধটা হয়তো তবু পৌঁছে গেছে'));
    expect(said.top, inInclusiveRange(0, 640)); // brought into view from under the button
    api.onDeleteAccount = () async {};
    await confirm(tester);
    expect(find.textContaining('অনুরোধ জমা হয়েছে'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

/// A phone whose storage fails with an [Error], not an [Exception].
class _BrokenWipe extends SpyPrivateData {
  _BrokenWipe(super.tokens);

  @override
  Future<void> wipe() => Future.error(StateError('storage'));
}
