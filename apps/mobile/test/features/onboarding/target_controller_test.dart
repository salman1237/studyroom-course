// F031: the chosen target is saved, read again with each session, and gone after sign-out.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/app/router.dart';
import 'package:studyroom_course/app/routes.dart';
import 'package:studyroom_course/core/auth/session.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/db/target_store.dart';
import 'package:studyroom_course/features/onboarding/data/target_controller.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/auth_fakes.dart';

class FixedSession extends SessionController {
  FixedSession(this._session);
  final Session _session;

  @override
  Future<Session> build() async => _session;

  void set(Session session) => state = AsyncData(session);
}

void main() {
  late MemoryTargetStore store;
  setUp(() => store = MemoryTargetStore('DU-A-bn'));

  ProviderContainer container(Session session) {
    final c = ProviderContainer(
      overrides: [
        sessionProvider.overrideWith(() => FixedSession(session)),
        targetStoreProvider.overrideWithValue(store),
        appDatabaseProvider.overrideWithValue(memoryDatabase()),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  test('signed in or in the demo: the saved choice', () async {
    for (final session in [const SignedIn(user: testUser), const SignedIn(user: null), const GuestSession()]) {
      final c = container(session);
      await c.read(sessionProvider.future);
      expect(await c.read(targetProvider.future), 'DU-A-bn', reason: '$session');
    }
  });

  test('signed out: none, without reading the store', () async {
    final c = container(const SignedOut());
    await c.read(sessionProvider.future);
    expect(await c.read(targetProvider.future), isNull);
    expect(store.reads, 0);
  });

  test('nothing saved, or an unreadable store: none (the picker opens)', () async {
    store.courseId = null;
    var c = container(const GuestSession());
    await c.read(sessionProvider.future);
    expect(await c.read(targetProvider.future), isNull);
    store
      ..courseId = 'DU-A-bn'
      ..failRead = true;
    c = container(const GuestSession());
    await c.read(sessionProvider.future);
    expect(await c.read(targetProvider.future), isNull);
  });

  test('choose saves first, then shows it; a failed save changes nothing', () async {
    final c = container(const SignedIn(user: testUser));
    await c.read(sessionProvider.future);
    await c.read(targetProvider.future);
    await c.read(targetProvider.notifier).choose('DU-B-bn');
    expect((store.courseId, c.read(targetProvider).value), ('DU-B-bn', 'DU-B-bn'));
    store.failWrite = true;
    await expectLater(c.read(targetProvider.notifier).choose('DU-A-en'), throwsA(isA<Exception>()));
    expect((store.courseId, c.read(targetProvider).value), ('DU-B-bn', 'DU-B-bn'));
  });

  test('read again when the session changes: after sign-out wiped it, the next student has none', () async {
    final c = container(const SignedIn(user: testUser));
    c.listen(targetProvider, (_, _) {});
    await c.read(sessionProvider.future);
    expect(await c.read(targetProvider.future), 'DU-A-bn');
    await store.clear(); // what PrivateData.wipe does at sign-out
    (c.read(sessionProvider.notifier) as FixedSession).set(const SignedOut());
    expect(await c.read(targetProvider.future), isNull);
    (c.read(sessionProvider.notifier) as FixedSession).set(const SignedIn(user: testUser));
    expect(await c.read(targetProvider.future), isNull);
  });

  group('router', () {
    const loading = AsyncLoading<String?>();
    const none = AsyncData<String?>(null);
    const chosen = AsyncData<String?>('DU-A-bn');
    const signedIn = AsyncData<Session>(SignedIn(user: testUser));

    test('signed in without a target → the picker, from anywhere but the picker', () {
      for (final location in [Routes.home, Routes.papers, Routes.signIn, Routes.launch]) {
        expect(appRedirect(signedIn, none, location), Routes.target, reason: location);
      }
      expect(appRedirect(signedIn, none, Routes.target), isNull);
      // the account pages (F116): a signed-out student stays; the introduction comes first; signed in, they close
      for (final page in [Routes.createAccount, Routes.forgot, Routes.confirmEmail]) {
        const out = AsyncData<Session>(SignedOut());
        expect(appRedirect(out, none, page), isNull, reason: page);
        expect(appRedirect(out, none, page, onboarded: const AsyncData(false)), Routes.onboarding, reason: page);
        expect(appRedirect(signedIn, const AsyncLoading(), page), Routes.launch, reason: page);
        expect(appRedirect(signedIn, none, page), Routes.target, reason: page);
      }
      expect(appRedirect(const AsyncData(GuestSession()), none, Routes.home), Routes.target);
    });

    test('with a target: sign-in and launch go home; the picker stays open to change it', () {
      expect(appRedirect(signedIn, chosen, Routes.signIn), Routes.home);
      expect(appRedirect(signedIn, chosen, Routes.launch), Routes.home);
      expect(appRedirect(signedIn, chosen, Routes.target), isNull);
      expect(appRedirect(signedIn, chosen, Routes.papers), isNull);
    });

    test('while the target is read: wait (the launch screen), never the picker', () {
      expect(appRedirect(signedIn, loading, Routes.signIn), Routes.launch);
      expect(appRedirect(signedIn, loading, Routes.launch), isNull);
      expect(appRedirect(signedIn, loading, Routes.home), isNull);
    });

    test('signed out or still checking: the session decides first', () {
      expect(appRedirect(const AsyncData(SignedOut()), chosen, Routes.target), Routes.signIn);
      expect(appRedirect(const AsyncLoading(), none, Routes.target), Routes.launch);
    });
  });
}
