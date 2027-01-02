// F112: the bank's calls carry the held token, renewed once when refused; a practice keeps nothing on the phone and never
// repeats a question before all have come. F130: a finished practice is handed in once for its XP, later when offline.
import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/core/api/campus365_api.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/auth/private_data.dart';
import 'package:studyroom_course/core/auth/session.dart';
import 'package:studyroom_course/core/auth/token_store.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/db/exam_store.dart';
import 'package:studyroom_course/core/db/target_store.dart';
import 'package:studyroom_course/features/bank/data/bank_controller.dart';
import 'package:studyroom_course/features/bank/data/bank_hand_in.dart';
import 'package:studyroom_course/features/bank/data/bank_repository.dart';
import 'package:studyroom_course/features/bank/domain/bank.dart';
import 'package:studyroom_course/features/onboarding/data/target_controller.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/auth_fakes.dart';
import '../../helpers/bank_fakes.dart';
import '../../helpers/fake_http.dart';
import '../../helpers/sync_fakes.dart';

void main() {
  late FakeCampus365Api c365;
  late FakeCourseApi api;
  late MemoryTokenStore tokens;

  setUp(() {
    c365 = FakeCampus365Api();
    api = FakeCourseApi();
    tokens = MemoryTokenStore('test-token');
  });

  /// [db]: the phone's storage (default: a fresh one in memory).
  Future<ProviderContainer> signedIn({BankRepository? bank, AppDatabase? db}) async {
    final storage = db ?? memoryDatabase();
    final container = ProviderContainer(
      overrides: [
        campus365ApiProvider.overrideWithValue(c365),
        courseApiProvider.overrideWithValue(api),
        tokenStoreProvider.overrideWithValue(tokens),
        uidStoreProvider.overrideWithValue(MemoryTokenStore()),
        privateDataProvider.overrideWithValue(SpyPrivateData(tokens)),
        appDatabaseProvider.overrideWithValue(storage),
        examStoreProvider.overrideWithValue(ExamStore(storage)),
        targetStoreProvider.overrideWithValue(MemoryTargetStore('DU-A-bn')),
        if (bank != null) bankRepositoryProvider.overrideWithValue(bank),
        bankSeedProvider.overrideWith((ref) {
          var n = 0;
          return () => 'seed${++n}';
        }),
      ],
    );
    addTearDown(container.dispose);
    await container.read(sessionProvider.future);
    return container;
  }

  group('the repository', () {
    test('asks for what was chosen, and for nothing that was not', () async {
      api.onBank = (part, query) async => switch (part) {
        'universities' => bankUniversitiesJson,
        'subjects' => bankSubjectsJson,
        _ => {
          'items': [bankQuestionJson('q1')],
          'total': 1,
        },
      };
      final bank = (await signedIn()).read(bankRepositoryProvider);
      expect((await bank.universities()).items.first.code, 'DU');
      expect((await bank.subjects(null, BankRepeat.all)).first.chapters, hasLength(2));
      await bank.subjects('RU', BankRepeat.repeated);
      await bank.questions(const BankChoice(), seed: 's', page: 1);
      await bank.questions(
        const BankChoice(
          university: 'RU',
          subject: 'physics',
          chapter: 'তরঙ্গ (Waves)',
          language: 'bn',
          verifiedOnly: true,
          repeat: BankRepeat.once,
          count: 20,
        ),
        seed: 's',
        page: 2,
      );
      expect(api.banks, [
        'universities {} test-token',
        'subjects {} test-token',
        'subjects {university: RU, asked: repeated} test-token',
        'questions {seed: s, page: 1, per_page: 10} test-token',
        'questions {university: RU, subject: physics, chapter: তরঙ্গ (Waves), language: bn, verified_only: true, '
            'asked: once, seed: s, page: 2, per_page: 20} test-token',
      ]);
    });

    test('a refused token is renewed once and the call repeated', () async {
      c365
        ..onRefresh = (() async => 'fresh-token')
        ..meByToken['fresh-token'] = (() async => testUser);
      api.onBank = (part, query) async {
        if (api.banks.length == 1) throw const CourseApiUnauthorized('bank', 401);
        return bankUniversitiesJson;
      };
      final container = await signedIn();
      expect((await container.read(bankRepositoryProvider).universities()).questions, 1900);
      expect(api.banks, ['universities {} test-token', 'universities {} fresh-token']);
      expect(container.read(sessionProvider).value, isA<SignedIn>());
    });

    test('refused again: the session ends', () async {
      c365
        ..onRefresh = (() async => 'fresh-token')
        ..meByToken['fresh-token'] = (() async => testUser);
      api.onBank = (part, query) async => throw const CourseApiUnauthorized('bank', 401);
      final container = await signedIn();
      await expectLater(container.read(bankRepositoryProvider).universities(), throwsA(isA<CourseApiUnauthorized>()));
      expect(api.banks, hasLength(2));
      expect(container.read(sessionProvider).value, isA<SignedOut>());
    });

    test('an answer that is not the bank is an error', () async {
      api.onBank = (part, query) async => {'hello': 1};
      final container = await signedIn();
      await expectLater(container.read(bankRepositoryProvider).universities(), throwsA(isA<CourseApiRequestError>()));
    });

    test('the client sends the query and the token to the right address', () async {
      final adapter = FakeAdapter(json(200, bankSubjectsJson));
      final client = CourseApi.forBase('http://course.test', tokens)..dio.httpClientAdapter = adapter;
      await client.bank('subjects', query: {'university': 'DU'}, token: 'held-token');
      final request = adapter.requests.single;
      expect(request.uri.toString(), 'http://course.test/api/v1/bank/subjects?university=DU');
      expect(request.headers['Authorization'], 'Bearer held-token');
    });
  });

  group('a practice', () {
    late FakeBankRepository bank;
    setUp(() => bank = FakeBankRepository());

    test('answers once each, skips, and ends after the last; nothing is stored on the phone', () async {
      final container = await signedIn(bank: bank);
      final controller = container.read(bankControllerProvider.notifier);
      await controller.start(const BankChoice(subject: 'physics'));
      controller
        ..next() // not before it is answered
        ..answer('B')
        ..answer('A'); // once only
      BankRun run() => container.read(bankControllerProvider)!;
      expect(run().index, 0);
      expect(run().answers, {0: 'B'});
      controller
        ..next()
        ..answer(null)
        ..next()
        ..answer('A')
        ..next();
      expect((run().finished, run().right, run().unverified), (true, 1, 1));
      expect(await container.read(examStoreProvider).openDrills(), isEmpty);
      expect(await container.read(examStoreProvider).queuedCount(), 0);
      expect(api.posts, isEmpty);
    });

    test('more: the next page of the same order; after the last page, a new order', () async {
      bank
        ..total = 15
        ..pages = {
          1: [bankQuestion('q1')],
          2: [bankQuestion('q11')],
        };
      final container = await signedIn(bank: bank);
      final controller = container.read(bankControllerProvider.notifier);
      await controller.start(const BankChoice());
      await controller.more();
      expect(container.read(bankControllerProvider)!.current.id, 'q11');
      await controller.more();
      expect(bank.calls, ['questions {} x10 seed1 p1', 'questions {} x10 seed1 p2', 'questions {} x10 seed2 p1']);
    });

    test('nothing fits: said so, nothing opens; a failure opens nothing either', () async {
      bank.pages = {};
      final container = await signedIn(bank: bank);
      final controller = container.read(bankControllerProvider.notifier);
      await expectLater(controller.start(const BankChoice()), throwsA(isA<BankEmpty>()));
      bank.failWith = const CourseApiUnavailable('bank');
      await expectLater(controller.start(const BankChoice()), throwsA(isA<CourseApiUnavailable>()));
      expect(container.read(bankControllerProvider), isNull);
    });

    test('questions that arrive after the student left or signed out open nothing', () async {
      final container = await signedIn(bank: bank);
      final controller = container.read(bankControllerProvider.notifier);
      await controller.start(const BankChoice());
      final gate = Completer<void>();
      bank.gate = gate.future;
      final more = controller.more();
      controller.clear();
      gate.complete();
      await more;
      expect(container.read(bankControllerProvider), isNull);
      bank.gate = null;
      await controller.start(const BankChoice());
      await container.read(sessionProvider.notifier).signOut();
      expect(container.read(bankControllerProvider), isNull);
    });

    for (final firstAnswersFirst in [true, false]) {
      test('two starts, the ${firstAnswersFirst ? 'older' : 'newer'} answering first: only the newer opens', () async {
        final container = await signedIn(bank: bank);
        final controller = container.read(bankControllerProvider.notifier);
        final (older, newer) = (Completer<void>(), Completer<void>());
        bank.gate = older.future;
        final first = controller.start(const BankChoice(subject: 'physics'));
        bank.gate = newer.future;
        final second = controller.start(const BankChoice(subject: 'bangla', verifiedOnly: true));
        for (final gate in firstAnswersFirst ? [older, newer] : [newer, older]) {
          gate.complete();
          await pumpEventQueue();
        }
        expect((await first, await second), (false, true));
        final choice = container.read(bankControllerProvider)!.choice;
        expect((choice.subject, choice.verifiedOnly), ('bangla', true));
      });
    }

    group('the hand-in (F130)', () {
      /// Opens a practice and ends it after one answer.
      Future<void> practise(ProviderContainer container) async {
        final controller = container.read(bankControllerProvider.notifier);
        await controller.start(const BankChoice());
        controller
          ..answer('B')
          ..end();
      }

      test('what was answered, skips too, under an id of its own, for the chosen target; its XP', () async {
        bank.onHandIn = (_) async => 4;
        final container = await signedIn(bank: bank);
        await container.read(targetProvider.future);
        final controller = container.read(bankControllerProvider.notifier);
        await controller.start(const BankChoice());
        controller
          ..answer('B')
          ..next()
          ..answer(null)
          ..end();
        expect(container.read(bankHandInProvider)?.state, HandInState.sending);
        await pumpEventQueue();
        final sent = jsonDecode(bank.handedIn.single) as Map<String, Object?>;
        expect(sent['answers'], {'q1': 'B', 'q2': null});
        expect(sent['course_id'], 'DU-A-bn');
        expect(sent['practice_id'], matches(RegExp(r'^[0-9a-f-]{36}$')));
        expect(sent['seconds'], isA<int>());
        expect(container.read(bankHandInProvider), (state: HandInState.done, xp: 4));
      });

      test('nothing answered: nothing is handed in', () async {
        final container = await signedIn(bank: bank);
        final controller = container.read(bankControllerProvider.notifier);
        await controller.start(const BankChoice());
        controller.end();
        await pumpEventQueue();
        expect(bank.handedIn, isEmpty);
      });

      // in widget tests time is the test's own
      testWidgets('offline: sent again later, the very same, before the next one; then its XP', (tester) async {
        final container = await signedIn(bank: bank);
        var online = false;
        bank.onHandIn = (_) async => online ? 2 : throw const CourseApiUnavailable('bank_practice');
        await practise(container);
        await tester.pump();
        expect(container.read(bankHandInProvider)?.state, HandInState.waiting);
        online = true;
        await tester.pump(const Duration(seconds: 31));
        expect(container.read(bankHandInProvider), (state: HandInState.done, xp: 2));
        expect(bank.handedIn, hasLength(2));
        expect(bank.handedIn.first, bank.handedIn.last);
        await tester.pump(const Duration(hours: 1));
        expect(bank.handedIn, hasLength(2));
      });

      testWidgets('refused: dropped, never sent again', (tester) async {
        final container = await signedIn(bank: bank);
        bank.onHandIn = (_) async => throw const CourseApiRequestError('bank_practice', 422);
        await practise(container);
        await tester.pump(const Duration(hours: 7));
        expect(container.read(bankHandInProvider)?.state, HandInState.refused);
        expect(bank.handedIn, hasLength(1));
      });

      testWidgets('signed out while it waits: never sent with the next student', (tester) async {
        final container = await signedIn(bank: bank);
        bank.onHandIn = (_) async => throw const CourseApiUnavailable('bank_practice');
        await practise(container);
        await tester.pump();
        final session = container.read(sessionProvider.notifier);
        await session.signOut();
        c365.meByToken['test-token'] = () async => const Campus365User(uid: 'another-uid', username: 'another');
        await session.signIn(email: testEmail, password: testPassword);
        await tester.pump(const Duration(hours: 7));
        expect(bank.handedIn, hasLength(1));
      });

      testWidgets(
        'signed out while it is on its way, and another student signs in before it fails: not sent for them',
        (tester) async {
          final container = await signedIn(bank: bank);
          final answer = Completer<int>();
          bank.onHandIn = (_) => answer.future;
          await practise(container);
          await tester.pump();
          final session = container.read(sessionProvider.notifier);
          await session.signOut();
          c365.meByToken['test-token'] = () async => const Campus365User(uid: 'another-uid', username: 'another');
          await session.signIn(email: testEmail, password: testPassword);
          answer.completeError(const CourseApiUnavailable('bank_practice'));
          await tester.pump();
          expect(container.read(bankHandInProvider), isNull);
          await tester.pump(const Duration(hours: 7));
          expect(bank.handedIn, hasLength(1));
        },
      );

      test('the token read belongs to another student by then: nothing leaves the phone', () async {
        final container = await signedIn();
        final repository = container.read(bankRepositoryProvider);
        await expectLater(repository.handIn('{}', mine: () => false), throwsA(isA<CourseApiUnauthorized>()));
        expect(api.practices, isEmpty);
        api.onPractice = (_) async => {'xp': 6};
        expect(await repository.handIn('{}', mine: () => true), 6);
        expect(api.practices, ['{} test-token']);
      });

      testWidgets('a delete that fails (offline) keeps what waits, and it goes later', (tester) async {
        final container = await signedIn(bank: bank);
        bank.onHandIn = (_) async => throw const CourseApiUnavailable('bank_practice');
        await practise(container);
        await tester.pump();
        final handIn = container.read(bankHandInProvider.notifier);
        bank.onHandIn = (_) async => 2;
        await expectLater(
          handIn.hold(() async => throw const CourseApiUnavailable('delete_me')),
          throwsA(isA<CourseApiUnavailable>()),
        );
        await tester.pump();
        expect(container.read(bankHandInProvider), (state: HandInState.done, xp: 2));
      });

      testWidgets('kept on the phone: sent by the next launch after the app was closed offline', (tester) async {
        final db = memoryDatabase();
        bank.onHandIn = (_) async => throw const CourseApiUnavailable('bank_practice');
        final closed = await signedIn(bank: bank, db: db);
        await practise(closed);
        await tester.pump();
        closed.dispose();
        bank.onHandIn = (_) async => 2;
        final next = await signedIn(bank: bank, db: db);
        next.read(bankHandInProvider.notifier).retry();
        await tester.pump();
        expect(next.read(bankHandInProvider), (state: HandInState.done, xp: 2));
        expect(bank.handedIn, hasLength(2));
        expect(bank.handedIn.first, bank.handedIn.last);
        expect(await next.read(examStoreProvider).practicesWaiting(), isFalse);
      });

      test(
        'a refused token keeps it for the next sign-in of the same student; another student never sees it',
        () async {
          final store = ExamStore(memoryDatabase());
          await store.addPractice('{"practice_id":"p1"}', ownerUid: 'one');
          await store.addPractice('{"practice_id":"p2"}', ownerUid: null);
          await store.claimUnowned('one');
          expect((await store.nextPractice('one'))!.payload, contains('p1'));
          expect(await store.nextPractice('two'), isNull);
          expect(await store.unsentPractice(), isTrue); // signing out says it would be lost
          await store.keepOnlyOwner('two');
          expect(await store.practicesWaiting(), isFalse);
        },
      );

      testWidgets('forgotten when the student deletes their data; the app coming back sends what waits', (
        tester,
      ) async {
        final container = await signedIn(bank: bank);
        bank.onHandIn = (_) async => throw const CourseApiUnavailable('bank_practice');
        await practise(container);
        await tester.pump();
        final handIn = container.read(bankHandInProvider.notifier)..retry();
        await tester.pump();
        expect(bank.handedIn, hasLength(2));
        await handIn.hold(() async {
          handIn.retry(); // the app comes back meanwhile
          await container.read(examStoreProvider).clear();
        });
        handIn.retry();
        await tester.pump(const Duration(hours: 7));
        expect(bank.handedIn, hasLength(2));
      });
    });

    test('the session ends while the first questions are on their way: nothing is left in memory', () async {
      final container = await signedIn(bank: bank);
      final gate = Completer<void>();
      bank.gate = gate.future;
      final start = container.read(bankControllerProvider.notifier).start(const BankChoice());
      await container.read(sessionProvider.notifier).signOut();
      gate.complete();
      expect(await start, isFalse);
      expect(container.read(bankControllerProvider), isNull);
    });

    test('ended early: what was answered is summed up; nothing answered, nothing left', () async {
      final container = await signedIn(bank: bank);
      final controller = container.read(bankControllerProvider.notifier);
      await controller.start(const BankChoice());
      controller.end();
      expect(container.read(bankControllerProvider), isNull);
      await controller.start(const BankChoice());
      controller
        ..answer('B')
        ..end();
      expect(container.read(bankControllerProvider)!.finished, isTrue);
    });
  });
}
