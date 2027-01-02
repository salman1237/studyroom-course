// F030: launch check via /auth/me with one refresh, sign in, demo, sign out (FR-1.1–FR-1.4). Fakes only.
import 'dart:async';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/core/api/campus365_api.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/auth/private_data.dart';
import 'package:studyroom_course/core/auth/session.dart';
import 'package:studyroom_course/core/auth/token_store.dart';
import 'package:studyroom_course/core/config/app_config.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/db/exam_store.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/sync_fakes.dart';
import '../../helpers/auth_fakes.dart';
import '../../helpers/exam_fakes.dart';
import '../../helpers/papers_fakes.dart';

const demoConfig = AppConfig(courseApiBase: 'http://course.test', c365ApiBase: 'https://c365.test', demoMode: true);

void main() {
  late FakeCampus365Api api;
  late MemoryTokenStore tokens;
  late SpyPrivateData privateData;

  ProviderContainer container({AppConfig config = demoConfig}) {
    privateData = SpyPrivateData(tokens);
    final c = ProviderContainer(
      overrides: [
        campus365ApiProvider.overrideWithValue(api),
        appDatabaseProvider.overrideWithValue(memoryDatabase()),
        courseApiProvider.overrideWithValue(FakeCourseApi()), // the account's choices (F134)
        tokenStoreProvider.overrideWithValue(tokens),
        appConfigProvider.overrideWithValue(config),
        privateDataProvider.overrideWithValue(privateData),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  late AppDatabase db;
  late ExamStore exams;

  setUp(() {
    api = FakeCampus365Api();
    tokens = MemoryTokenStore();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    db = AppDatabase(NativeDatabase.memory());
    exams = ExamStore(db);
  });
  tearDown(() => db.close());

  group('launch check (FR-1.3)', () {
    test('no stored token: signed out, nothing called', () async {
      final session = await container().read(sessionProvider.future);
      expect(session, isA<SignedOut>().having((s) => s.reason, 'reason', isNull));
      expect(api.calls, isEmpty);
    });

    test('a valid stored token: signed in as the /auth/me user', () async {
      tokens.token = 'test-token';
      final session = await container().read(sessionProvider.future);
      expect(session, isA<SignedIn>().having((s) => s.user?.uid, 'uid', testUid));
      expect(api.calls, ['me test-token']);
    });

    test('a refused token is refreshed once, the new token stored and checked', () async {
      tokens.token = 'old-token';
      api.onRefresh = () async => 'test-token';
      final session = await container().read(sessionProvider.future);
      expect(session, isA<SignedIn>().having((s) => s.user?.uid, 'uid', testUid));
      expect(api.calls, ['me old-token', 'refresh old-token', 'me test-token']);
      expect(tokens.token, 'test-token');
    });

    test('refresh refused: back to sign-in with "sign in again", token cleared, no second refresh', () async {
      tokens.token = 'old-token';
      final session = await container().read(sessionProvider.future);
      expect(session, isA<SignedOut>().having((s) => s.reason, 'reason', SignedOutReason.expired));
      expect(api.calls, ['me old-token', 'refresh old-token']);
      expect(tokens.token, isNull);
    });

    test('a refreshed token that is refused too, or an unusable refresh, also signs out', () async {
      for (final refresh in <Answer<String>>[
        () async => 'still-bad', // me refuses it: no meByToken entry
        () async => throw const Campus365ShapeError('refresh', 200),
        () async => throw const Campus365RequestError('refresh', 404),
      ]) {
        api = FakeCampus365Api()..onRefresh = refresh;
        tokens = MemoryTokenStore('old-token');
        final session = await container().read(sessionProvider.future);
        expect(session, isA<SignedOut>().having((s) => s.reason, 'reason', SignedOutReason.expired));
        expect(api.calls.where((c) => c.startsWith('refresh')), hasLength(1));
        expect(tokens.token, isNull);
      }
    });

    test('Campus365 unreachable or an unknown /auth/me shape: stay signed in offline, token kept', () async {
      for (final error in const [Campus365Unavailable('me'), Campus365ShapeError('me', 200)]) {
        api = FakeCampus365Api()..meByToken = {'test-token': () async => throw error};
        tokens = MemoryTokenStore('test-token');
        final session = await container().read(sessionProvider.future);
        expect(session, isA<SignedIn>().having((s) => s.user, 'user', isNull), reason: '$error');
        expect(tokens.token, 'test-token');
        expect(api.calls, ['me test-token']);
      }
    });

    test('unreachable during the refresh: stay signed in offline with the old token', () async {
      tokens.token = 'old-token';
      api.onRefresh = () async => throw const Campus365Unavailable('refresh');
      final session = await container().read(sessionProvider.future);
      expect(session, isA<SignedIn>().having((s) => s.user, 'user', isNull));
      expect(tokens.token, 'old-token');
    });

    test('expiry clears the token but keeps private data (D-028: unsent attempts)', () async {
      tokens.token = 'old-token';
      await container().read(sessionProvider.future);
      expect(tokens.token, isNull);
      expect(privateData.wipes, 0);
    });

    test('an unknown /auth/me shape after a refresh stays signed in, like the first check', () async {
      tokens.token = 'old-token';
      api
        ..onRefresh = (() async => 'test-token')
        ..meByToken = {'test-token': () async => throw const Campus365ShapeError('me', 200)};
      final session = await container().read(sessionProvider.future);
      expect(session, isA<SignedIn>().having((s) => s.user, 'user', isNull));
      expect(tokens.token, 'test-token');
    });

    test('storage failing while clearing or writing: signed out, refresh called once, never retried', () async {
      for (final (clear, write) in [(true, false), (false, true), (true, true)]) {
        api = FakeCampus365Api()
          ..onRefresh = (() async => write ? 'test-token' : throw const Campus365Unauthorized('refresh', 401));
        tokens = MemoryTokenStore('old-token')
          ..failClear = clear
          ..failWrite = write;
        final c = container();
        final session = await c.read(sessionProvider.future);
        expect(session, isA<SignedOut>().having((s) => s.reason, 'reason', SignedOutReason.expired));
        await Future<void>.delayed(const Duration(seconds: 2)); // a retry would run in this time
        expect(c.read(sessionProvider).value, isA<SignedOut>());
        expect(api.calls.where((call) => call.startsWith('refresh')), hasLength(1), reason: '$clear $write');
      }
    });

    test('unreadable secure storage: signed out', () async {
      tokens.failRead = true;
      expect(await container().read(sessionProvider.future), isA<SignedOut>());
      expect(api.calls, isEmpty);
    });
  });

  group('a call refused mid-session (F043, Rule I4)', () {
    const studentB = Campus365User(uid: '00000000-0000-4000-8000-00000000000b', username: 'test-student-b');

    Future<SessionToken> held(ProviderContainer c) async => (await c.read(sessionProvider.notifier).currentToken())!;

    /// Until the refresh of [token] has been sent (so a sign-out after it happens while the refresh runs).
    Future<void> refreshSent(String token) async {
      for (var i = 0; i < 100 && !api.calls.contains('refresh $token'); i++) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(api.calls.where((call) => call == 'refresh $token'), hasLength(1));
    }

    /// Student A's token was read; A signs out and B signs in before A's refusal arrives.
    Future<SessionToken> aThenB(ProviderContainer c) async {
      final a = await held(c);
      await c.read(sessionProvider.notifier).signOut();
      api.onLogin = () async => 'token-b';
      api.meByToken['token-b'] = () async => studentB;
      await c.read(sessionProvider.notifier).signIn(email: testEmail, password: testPassword);
      expect(tokens.token, 'token-b');
      api.calls.clear();
      return a;
    }

    test('renew: one refresh, the fresh token stored; calls refused together share it', () async {
      tokens.token = 'test-token';
      final c = container();
      await c.read(sessionProvider.future);
      final token = await held(c);
      final refreshed = Completer<String>();
      api.onRefresh = () => refreshed.future;
      final first = c.read(sessionProvider.notifier).renew(token);
      final second = c.read(sessionProvider.notifier).renew(token);
      refreshed.complete('fresh-token');
      final fresh = await Future.wait([first, second]);
      expect([for (final t in fresh) t?.token], ['fresh-token', 'fresh-token']);
      expect(api.calls.where((call) => call.startsWith('refresh')), ['refresh test-token']);
      expect(tokens.token, 'fresh-token');
      expect(c.read(sessionProvider).value, isA<SignedIn>());
    });

    test('renew refused: signed out as expired, the token cleared; unreachable: rethrown, still signed in', () async {
      tokens.token = 'test-token';
      final c = container();
      await c.read(sessionProvider.future);
      final token = await held(c);
      api.onRefresh = () async => throw const Campus365Unavailable('refresh');
      await expectLater(c.read(sessionProvider.notifier).renew(token), throwsA(isA<Campus365Unavailable>()));
      expect(tokens.token, 'test-token');
      expect(c.read(sessionProvider).value, isA<SignedIn>());
      api.onRefresh = () async => throw const Campus365Unauthorized('refresh', 401);
      expect(await c.read(sessionProvider.notifier).renew(token), isNull);
      expect(tokens.token, isNull);
      expect(
        c.read(sessionProvider).value,
        isA<SignedOut>().having((s) => s.reason, 'reason', SignedOutReason.expired),
      );
    });

    test('the fresh token cannot be stored: signed out as expired, nothing returned', () async {
      tokens.token = 'test-token';
      final c = container();
      await c.read(sessionProvider.future);
      final token = await held(c);
      api.onRefresh = () async => 'fresh-token';
      tokens.failWrite = true;
      expect(await c.read(sessionProvider.notifier).renew(token), isNull);
      expect(tokens.token, isNull);
      expect(
        c.read(sessionProvider).value,
        isA<SignedOut>().having((s) => s.reason, 'reason', SignedOutReason.expired),
      );
    });

    test('signed out while the refresh runs: the fresh token is never stored', () async {
      tokens.token = 'test-token';
      final c = container();
      await c.read(sessionProvider.future);
      final token = await held(c);
      final refreshed = Completer<String>();
      api.onRefresh = () => refreshed.future;
      final renewal = c.read(sessionProvider.notifier).renew(token);
      await refreshSent('test-token');
      await c.read(sessionProvider.notifier).signOut();
      refreshed.complete('fresh-token');
      expect(await renewal, isNull);
      expect(tokens.token, isNull);
    });

    test(
      "A's refusal after B signed in: no refresh, B's token and session untouched (refresh would succeed)",
      () async {
        tokens.token = 'test-token';
        final c = container();
        await c.read(sessionProvider.future);
        final a = await aThenB(c);
        api.onRefresh = () async => 'fresh-a';
        expect(await c.read(sessionProvider.notifier).renew(a), isNull);
        expect(api.calls.where((call) => call.startsWith('refresh')), isEmpty);
        expect(tokens.token, 'token-b');
        expect(c.read(sessionProvider).value, isA<SignedIn>().having((s) => s.user?.uid, 'uid', studentB.uid));
      },
    );

    test("A's refusal after B signed in (refresh would be refused): B stays signed in", () async {
      tokens.token = 'test-token';
      final c = container();
      await c.read(sessionProvider.future);
      final a = await aThenB(c);
      expect(await c.read(sessionProvider.notifier).renew(a), isNull);
      await c.read(sessionProvider.notifier).expireIf(a);
      expect(tokens.token, 'token-b');
      expect(c.read(sessionProvider).value, isA<SignedIn>().having((s) => s.user?.uid, 'uid', studentB.uid));
    });

    test('B signs in while A\'s refresh runs: the fresh token is not stored beside B', () async {
      tokens.token = 'test-token';
      final c = container();
      await c.read(sessionProvider.future);
      final a = await held(c);
      final refreshed = Completer<String>();
      api.onRefresh = () => refreshed.future;
      final renewal = c.read(sessionProvider.notifier).renew(a);
      await refreshSent('test-token');
      await c.read(sessionProvider.notifier).signOut();
      api.onLogin = () async => 'token-b';
      api.meByToken['token-b'] = () async => studentB;
      await c.read(sessionProvider.notifier).signIn(email: testEmail, password: testPassword);
      refreshed.complete('fresh-a');
      expect(await renewal, isNull);
      expect(tokens.token, 'token-b');
      expect(c.read(sessionProvider).value, isA<SignedIn>());
    });

    test('a token refused after its refresh already finished: the stored one is used, no second refresh', () async {
      tokens.token = 'test-token';
      final c = container();
      await c.read(sessionProvider.future);
      final weekly = await held(c);
      final monthly = await held(c); // read before the refresh below stored its token
      api.onRefresh = () async => 'fresh-token';
      expect((await c.read(sessionProvider.notifier).renew(weekly))?.token, 'fresh-token');
      api.onRefresh = () async => throw const Campus365Unauthorized('refresh', 401); // the old token, refreshed again
      expect((await c.read(sessionProvider.notifier).renew(monthly))?.token, 'fresh-token');
      expect(api.calls.where((call) => call.startsWith('refresh')), ['refresh test-token']);
      expect(tokens.token, 'fresh-token');
      expect(c.read(sessionProvider).value, isA<SignedIn>());
    });

    for (final refused in [false, true]) {
      test('the token replaced while its refresh runs (refresh ${refused ? 'refused' : 'accepted'}): '
          'the stored one is used, nothing expired or overwritten', () async {
        tokens.token = 'test-token';
        final c = container();
        await c.read(sessionProvider.future);
        final token = await held(c);
        api.onRefresh = () async {
          tokens.token = 'other-fresh'; // as another refresh storing its token
          if (refused) throw const Campus365Unauthorized('refresh', 401);
          return 'late-fresh';
        };
        expect((await c.read(sessionProvider.notifier).renew(token))?.token, 'other-fresh');
        expect(tokens.token, 'other-fresh');
        expect(c.read(sessionProvider).value, isA<SignedIn>());
      });
    }

    test('signed out as the refusal arrives: no refresh is even sent', () async {
      tokens.token = 'test-token';
      final c = container();
      await c.read(sessionProvider.future);
      final token = await held(c);
      api.onRefresh = () async => 'fresh-token';
      Future<void>? signingOut;
      tokens.onRead = () {
        if (signingOut != null) return;
        tokens.onRead = null; // sign-out reads the token too
        signingOut = c.read(sessionProvider.notifier).signOut();
      };
      expect(await c.read(sessionProvider.notifier).renew(token), isNull);
      await signingOut;
      expect(api.calls.where((call) => call.startsWith('refresh')), isEmpty);
      expect(tokens.token, isNull);
    });

    test('expireIf: only while that token is still the stored one in the same session', () async {
      tokens.token = 'test-token';
      final c = container();
      await c.read(sessionProvider.future);
      final old = await held(c);
      tokens.token = 'fresh-token'; // replaced meanwhile
      await c.read(sessionProvider.notifier).expireIf(old);
      expect(tokens.token, 'fresh-token');
      expect(c.read(sessionProvider).value, isA<SignedIn>());
      await c.read(sessionProvider.notifier).expireIf(await held(c));
      expect(tokens.token, isNull);
      expect(
        c.read(sessionProvider).value,
        isA<SignedOut>().having((s) => s.reason, 'reason', SignedOutReason.expired),
      );
    });

    test('currentToken: none stored, or unreadable, gives null', () async {
      final c = container();
      await c.read(sessionProvider.future);
      expect(await c.read(sessionProvider.notifier).currentToken(), isNull);
      tokens.token = 'test-token';
      tokens.failRead = true;
      expect(await c.read(sessionProvider.notifier).currentToken(), isNull);
    });
  });

  group('sign in (FR-1.1)', () {
    test('logs in, checks /auth/me, stores the token and signs in', () async {
      final c = container();
      await c.read(sessionProvider.future);
      await c.read(sessionProvider.notifier).signIn(email: testEmail, password: testPassword);
      expect(api.logins, [(testEmail, testPassword)]);
      expect(c.read(sessionProvider).value, isA<SignedIn>().having((s) => s.user?.uid, 'uid', testUid));
      expect(tokens.token, 'test-token');
      expect(api.calls, ['login', 'me test-token']);
      expect(privateData.targetForgets, 1); // a choice left from the demo isn't this student's
      // Another student's exams leave the phone before this student's token is stored (D-037).
      expect(privateData.signedInAsUids, [testUid]);
      expect(privateData.tokenAtSignedInAs, [null]);
    });

    test(
      "a stored token left from before (its clear failed at expiry) is gone before this student's uid is saved",
      () async {
        final c = container();
        await c.read(sessionProvider.future);
        tokens.token = 'old-token';
        await c.read(sessionProvider.notifier).signIn(email: testEmail, password: testPassword);
        expect(privateData.tokenAtSignedInAs, [null]);
        expect(tokens.token, 'test-token');
      },
    );

    test("a token that can't be cleared: the sign-in fails before anything of this student is saved", () async {
      final c = container();
      await c.read(sessionProvider.future);
      tokens.token = 'old-token';
      tokens.failClear = true;
      await expectLater(
        c.read(sessionProvider.notifier).signIn(email: testEmail, password: testPassword),
        throwsA(anything),
      );
      expect(privateData.signedInAsUids, isEmpty);
      expect(c.read(sessionProvider).value, isNot(isA<SignedIn>()));
    });

    test("the last student's exams can't be removed: the sign-in fails and stores no token", () async {
      final c = container();
      await c.read(sessionProvider.future);
      privateData.failSignedInAs = true;
      await expectLater(
        c.read(sessionProvider.notifier).signIn(email: testEmail, password: testPassword),
        throwsA(anything),
      );
      expect(tokens.token, isNull);
      expect(c.read(sessionProvider).value, isNot(isA<SignedIn>()));
    });

    test(
      'wrong credentials, Campus365 down or /auth/me failing: the error reaches the screen, nothing stored',
      () async {
        for (final (login, me) in <(Answer<String>, Answer<Campus365User>)>[
          (() async => throw const Campus365InvalidCredentials('login', 401), () async => testUser),
          (() async => throw const Campus365Unavailable('login'), () async => testUser),
          (() async => 'test-token', () async => throw const Campus365Unavailable('me')),
          (() async => 'test-token', () async => throw const Campus365ShapeError('me', 200)),
        ]) {
          api = FakeCampus365Api()
            ..onLogin = login
            ..meByToken = {'test-token': me};
          tokens = MemoryTokenStore();
          final c = container();
          await c.read(sessionProvider.future);
          await expectLater(
            c.read(sessionProvider.notifier).signIn(email: testEmail, password: testPassword),
            throwsA(isA<Campus365Exception>()),
          );
          expect(c.read(sessionProvider).value, isA<SignedOut>());
          expect(tokens.token, isNull);
          expect(privateData.targetForgets, 0); // a failed sign-in keeps the phone as it was
          expect(api.calls.where((c) => c == 'login'), hasLength(1)); // never retried
        }
      },
    );
  });

  group('demo (FR-1.2)', () {
    test('Try the demo enters a guest session with no Campus365 call', () async {
      final c = container();
      await c.read(sessionProvider.future);
      c.read(sessionProvider.notifier).enterDemo();
      expect(c.read(sessionProvider).value, isA<GuestSession>());
      expect(api.calls, isEmpty);
      expect(tokens.token, isNull);
    });

    test('without DEMO_MODE there is no guest session', () async {
      final c = container(
        config: const AppConfig(courseApiBase: 'x', c365ApiBase: 'y', demoMode: false),
      );
      await c.read(sessionProvider.future);
      c.read(sessionProvider.notifier).enterDemo();
      expect(c.read(sessionProvider).value, isA<SignedOut>());
    });
  });

  group('sign out (FR-1.4)', () {
    test('calls logout with the token, then wipes all private data', () async {
      tokens.token = 'test-token';
      final c = container();
      await c.read(sessionProvider.future);
      await c.read(sessionProvider.notifier).signOut();
      expect(c.read(sessionProvider).value, isA<SignedOut>().having((s) => s.reason, 'reason', isNull));
      expect(api.calls, ['me test-token', 'logout test-token']);
      expect(privateData.wipes, 1);
      expect(tokens.token, isNull);
    });

    test('the real PrivateData wipe clears the token and the chosen target', () async {
      tokens.token = 'test-token';
      final target = MemoryTargetStore('DU-A-bn');
      await PrivateData(tokens, target, exams, MemoryTokenStore(), MemorySavedPapersStore()).wipe();
      expect((tokens.token, target.courseId), (null, null));
    });

    test('the wipe also removes every exam, answer and result on the phone (F037)', () async {
      final t0 = DateTime.utc(2026, 12, 23, 9);
      await exams.create(
        ExamSessionsCompanion.insert(
          attemptId: 'a1',
          courseId: 'DU-A-bn',
          noteCode: 'TEST_2025-26',
          release: 'v1-test',
          mode: 'mock',
          demo: false,
          startedAt: t0,
          endAt: t0.add(const Duration(minutes: 45)),
          seenMs: 0,
          status: 'running',
          bundle: paperText(),
        ),
      );
      await exams.saveAnswer(
        attemptId: 'a1',
        questionId: 'q1',
        choice: 'A',
        flagged: true,
        at: t0,
        seen: Duration.zero,
        boot: null,
      );
      await exams.submit(attemptId: 'a1', submittedAt: t0, seen: Duration.zero, resultJson: '{}');
      var cleared = 0;
      final sub = exams.cleared.listen((_) => cleared++);
      addTearDown(sub.cancel);
      await PrivateData(
        tokens,
        MemoryTargetStore('DU-A-bn'),
        exams,
        MemoryTokenStore(),
        MemorySavedPapersStore(),
      ).wipe();
      expect(await db.select(db.examSessions).get(), isEmpty);
      expect(await db.select(db.examAnswers).get(), isEmpty);
      expect(await db.select(db.attemptResults).get(), isEmpty);
      expect(cleared, 1);
    });

    test('one part failing to clear: the others are still cleared, then the failure is thrown', () async {
      tokens
        ..token = 'test-token'
        ..failClear = true;
      final target = MemoryTargetStore('DU-A-bn');
      await expectLater(
        PrivateData(tokens, target, exams, MemoryTokenStore(), MemorySavedPapersStore()).wipe(),
        throwsA(isA<Exception>()),
      );
      expect(target.courseId, isNull);
      tokens.failClear = false;
      target
        ..courseId = 'DU-A-bn'
        ..failClear = true;
      await expectLater(
        PrivateData(tokens, target, exams, MemoryTokenStore(), MemorySavedPapersStore()).wipe(),
        throwsA(isA<Exception>()),
      );
      expect(tokens.token, isNull);
    });

    test('forgetTarget clears only the target, and a failed clear is not an error', () async {
      tokens.token = 'test-token';
      final target = MemoryTargetStore('DU-A-bn');
      await PrivateData(tokens, target, exams, MemoryTokenStore(), MemorySavedPapersStore()).forgetTarget();
      expect((tokens.token, target.courseId), ('test-token', null));
      target
        ..courseId = 'DU-A-bn'
        ..failClear = true;
      await PrivateData(
        tokens,
        target,
        exams,
        MemoryTokenStore(),
        MemorySavedPapersStore(),
      ).forgetTarget(); // completes
      expect(target.clears, 2);
    });

    test('a failing wipe still ends the session and reaches the caller', () async {
      tokens.token = 'test-token';
      final c = container();
      await c.read(sessionProvider.future);
      privateData.fail = true;
      await expectLater(c.read(sessionProvider.notifier).signOut(), throwsA(isA<Exception>()));
      expect(c.read(sessionProvider).value, isA<SignedOut>());
    });

    test('logout failing or hanging still wipes the token (best effort)', () async {
      for (final logout in <Answer<void>>[
        () async => throw const Campus365Unavailable('logout'),
        () => Future<void>.delayed(const Duration(minutes: 1)),
      ]) {
        api = FakeCampus365Api()..onLogout = logout;
        tokens = MemoryTokenStore('test-token');
        final c = container();
        await c.read(sessionProvider.future);
        await c.read(sessionProvider.notifier).signOut();
        expect(c.read(sessionProvider).value, isA<SignedOut>());
        expect(tokens.token, isNull);
      }
    }, timeout: const Timeout(Duration(seconds: 30)));

    test('a slow launch check finishing after a sign-in changes nothing', () async {
      final launchMe = Completer<Campus365User>();
      api.meByToken = {'old-token': () => launchMe.future, 'test-token': () async => testUser};
      tokens.token = 'old-token';
      final c = container();
      final launch = c.read(sessionProvider.future);
      await Future<void>.delayed(Duration.zero);
      await c.read(sessionProvider.notifier).signIn(email: testEmail, password: testPassword);
      launchMe.completeError(const Campus365Unauthorized('me', 401)); // the old token is refused, refresh fails too
      await launch;
      await Future<void>.delayed(Duration.zero);
      expect(c.read(sessionProvider).value, isA<SignedIn>().having((s) => s.user?.uid, 'uid', testUid));
      expect(tokens.token, 'test-token');
    });

    test('a sign-in finishing after a sign-out stores nothing', () async {
      final login = Completer<String>();
      api.onLogin = () => login.future;
      final c = container();
      await c.read(sessionProvider.future);
      final signIn = c.read(sessionProvider.notifier).signIn(email: testEmail, password: testPassword);
      await c.read(sessionProvider.notifier).signOut();
      login.complete('test-token');
      await signIn;
      expect(c.read(sessionProvider).value, isA<SignedOut>());
      expect(tokens.token, isNull);
    });

    test('leaving the demo signs out without calling Campus365', () async {
      final c = container();
      await c.read(sessionProvider.future);
      c.read(sessionProvider.notifier).enterDemo();
      await c.read(sessionProvider.notifier).signOut();
      expect(c.read(sessionProvider).value, isA<SignedOut>());
      expect(api.calls, isEmpty);
    });
  });
}
