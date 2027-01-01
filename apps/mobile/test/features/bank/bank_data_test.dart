// F112: the bank's calls carry the held token, renewed once when refused; a practice keeps nothing and never repeats a
// question before all have come.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/core/api/campus365_api.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/auth/private_data.dart';
import 'package:studyroom_course/core/auth/session.dart';
import 'package:studyroom_course/core/auth/token_store.dart';
import 'package:studyroom_course/core/db/exam_store.dart';
import 'package:studyroom_course/features/bank/data/bank_controller.dart';
import 'package:studyroom_course/features/bank/data/bank_repository.dart';
import 'package:studyroom_course/features/bank/domain/bank.dart';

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

  Future<ProviderContainer> signedIn({BankRepository? bank}) async {
    final container = ProviderContainer(
      overrides: [
        campus365ApiProvider.overrideWithValue(c365),
        courseApiProvider.overrideWithValue(api),
        tokenStoreProvider.overrideWithValue(tokens),
        uidStoreProvider.overrideWithValue(MemoryTokenStore()),
        privateDataProvider.overrideWithValue(SpyPrivateData(tokens)),
        examStoreProvider.overrideWithValue(ExamStore(memoryDatabase())),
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

    test('answers once each, skips, and ends after the last; nothing is stored or sent', () async {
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
