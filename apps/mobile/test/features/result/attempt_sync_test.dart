// F039: the attempts sync queue (FR-5.4, NFR-R3, Architecture §4, API_Design §3, D-037).
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/core/api/campus365_api.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/auth/private_data.dart';
import 'package:studyroom_course/core/auth/session.dart';
import 'package:studyroom_course/core/auth/token_store.dart';
import 'package:studyroom_course/core/content/rules_asset.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/db/exam_store.dart';
import 'package:studyroom_course/core/telemetry/event_log.dart';
import 'package:studyroom_course/domain/grading.dart';
import 'package:studyroom_course/features/exam/data/exam_controller.dart';
import 'package:studyroom_course/features/result/data/attempt_sync.dart';
import 'package:studyroom_course/features/result/data/correction_sync.dart';
import 'package:studyroom_course/features/settings/data/delete_my_data.dart';

import '../../helpers/auth_fakes.dart';
import '../../helpers/exam_fakes.dart';
import '../../helpers/papers_fakes.dart';
import '../../helpers/sync_fakes.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final rules = GradingRules.fromJson(
    jsonDecode(File('assets/grading/rules.json').readAsStringSync()) as Map<String, Object?>,
  );
  final t0 = DateTime.utc(2026, 12, 23, 9);
  late FakeExamClock clock;
  late FakeCourseApi api;
  late MemoryTokenStore uids;
  late MemoryTokenStore tokens;
  late SpyEventLog log;
  late NoCorrectionSync corrections;
  var rulesBroken = false;

  setUp(() {
    rulesBroken = false;
    clock = FakeExamClock(t0);
    api = FakeCourseApi();
    uids = MemoryTokenStore(testUid);
    tokens = MemoryTokenStore('token-a');
    log = SpyEventLog();
    corrections = NoCorrectionSync();
  });

  /// [campus365]: a fake Campus365 for a test that reads the session (the others never do).
  (ProviderContainer, AppDatabase) app({FakeCampus365Api? campus365}) {
    final db = AppDatabase(NativeDatabase.memory());
    final c = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        examClockProvider.overrideWithValue(clock),
        examTickProvider.overrideWithValue(const Duration(days: 1)),
        gradingRulesProvider.overrideWith((ref) async => rulesBroken ? throw const FormatException('broken') : rules),
        tokenStoreProvider.overrideWithValue(tokens),
        uidStoreProvider.overrideWithValue(uids),
        courseApiProvider.overrideWithValue(api),
        if (campus365 != null) campus365ApiProvider.overrideWithValue(campus365),
        eventLogProvider.overrideWithValue(log),
        syncClockProvider.overrideWithValue(() => clock.now()),
        correctionSyncProvider.overrideWithValue(corrections),
      ],
    );
    addTearDown(() async {
      c.dispose();
      await db.close();
    });
    return (c, db);
  }

  ExamController controller(ProviderContainer c) => c.read(examControllerProvider.notifier);
  AttemptSync sync(ProviderContainer c) => c.read(attemptSyncProvider);

  /// A mock started and handed in with one answer and one flag, [demo] or not; its attempt id.
  Future<String> takeMock(ProviderContainer c, {bool demo = false}) async {
    await c.read(examControllerProvider.future);
    final id = await controller(c).start(paperText(), courseId: 'DU-A-en', demo: demo);
    await controller(c).choose('q1', 'A');
    await controller(c).toggleFlag('q3');
    clock.advance(const Duration(minutes: 10));
    await controller(c).submit();
    await sync(c).run(); // joins the run the submit started
    return id;
  }

  Future<List<QueuedAttempt>> queue(AppDatabase db) => db.select(db.syncQueue).get();

  group('hold (F060)', () {
    test('waits for a run in progress; a run asked for during it is sent only after it', () async {
      final (c, _) = app();
      api.onSubmit = (p) async => throw const CourseApiUnavailable('attempts');
      await takeMock(c); // queued, to be tried again later
      expect(api.posts, hasLength(1));
      clock.advance(const Duration(hours: 7)); // due again
      final gate = Completer<String>();
      api.onSubmit = (p) => gate.future;
      final running = sync(c).run();
      await pumpEventQueue();
      expect(api.posts, hasLength(2), reason: 'a send is in flight');
      var started = false;
      final held = sync(c).hold(() async {
        started = true;
        clock.advance(const Duration(hours: 7)); // due again
        await sync(c).run();
        await pumpEventQueue();
        expect(api.posts, hasLength(2), reason: 'nothing is sent during the hold');
        return 'done';
      });
      await pumpEventQueue();
      expect(started, isFalse, reason: 'the hold waits for the run in progress');
      gate.completeError(const CourseApiUnavailable('attempts'));
      await running;
      expect(await held, 'done');
      expect(started, isTrue);
      api.onSubmit = (p) async => serverResult(p);
      for (var i = 0; i < 50 && api.posts.length < 3; i++) {
        await pumpEventQueue(); // nothing asks for a run here: only the one deferred by the hold can send
      }
      expect(api.posts, hasLength(3), reason: 'the run asked for during the hold went after it');
    });

    test('Delete my course data waits for a send in flight, and nothing queued is sent after it', () async {
      final (c, db) = app(campus365: FakeCampus365Api()..meByToken['token-a'] = () async => testUser);
      api.onSubmit = (p) async => throw const CourseApiUnavailable('attempts');
      await takeMock(c); // queued
      clock.advance(const Duration(hours: 7)); // due again
      final gate = Completer<String>();
      api.onSubmit = (p) => gate.future;
      final running = sync(c).run();
      await pumpEventQueue();
      expect(api.posts, hasLength(2), reason: 'a send is in flight');
      c.listen(sessionProvider, (_, _) {}); // as Settings does: the session stays alive
      final deleting = c.read(deleteMyDataProvider).run();
      await pumpEventQueue();
      expect(api.deletes, isEmpty, reason: 'the delete waits for the send in flight');
      gate.completeError(const CourseApiUnavailable('attempts'));
      await running;
      await deleting;
      expect(api.deletes, ['token-a']);
      expect(await queue(db), isEmpty, reason: 'the queued send went with the data');
      clock.advance(const Duration(hours: 7));
      api.onSubmit = (p) async => serverResult(p);
      await sync(c).run();
      await pumpEventQueue();
      expect(api.posts, hasLength(2), reason: 'nothing puts an attempt back on the server');
    });
  });

  group('queued at submit', () {
    test('a signed-in mock is queued with its body when it is handed in, owned by the student', () async {
      api.onSubmit = (_) async => throw const CourseApiUnavailable('attempts'); // stays queued
      final (c, db) = app();
      final id = await takeMock(c);
      final exam = (await ExamStore(db).exam(id))!;
      expect((exam.status, exam.ownerUid), ('submitted', testUid));
      final rows = await queue(db);
      expect(rows.single.attemptId, id);
      final body = jsonDecode(rows.single.payload) as Map<String, Object?>;
      expect(body, {
        'attempt_id': id,
        'note_code': 'TEST_2025-26',
        'release': 'v1-test',
        'mode': 'mock',
        'started_at': '2026-12-23T09:00:00Z',
        'submitted_at': '2026-12-23T09:10:00Z',
        'answers': {'q1': 'A'}, // a mock's blank questions are left out (missing = blank)
        'flags': ['q3'],
        'client_result': {'mark': '2.00', 'percent': '50.0'}, // q1 right + the bonus, as decimal strings
      });
    });

    test('a demo mock is never queued (nothing is sent in the demo)', () async {
      final (c, db) = app();
      await takeMock(c, demo: true);
      await sync(c).run();
      expect(await queue(db), isEmpty);
      expect(api.posts, isEmpty);
      expect(corrections.runs, 0, reason: 'nor are corrections asked for');
    });

    test('after a hand-in is sent, corrections are asked for (F052: one handed in on a corrected paper)', () async {
      final (c, _) = app();
      await takeMock(c);
      await pumpEventQueue();
      expect(corrections.runs, 1);
    });

    test("one the phone couldn't grade is queued without client_result (course-service grades it)", () async {
      api.onSubmit = (_) async => throw const CourseApiUnavailable('attempts');
      final (c, db) = app();
      await c.read(examControllerProvider.future);
      final id = await controller(c).start(paperText(), courseId: 'DU-A-en', demo: false);
      await controller(c).choose('q2', 'B');
      rulesBroken = true; // an update broke the rules after the exam started
      c.invalidate(gradingRulesProvider);
      await controller(c).submit();
      expect(await ExamStore(db).result(id), isNull);
      final body = jsonDecode((await queue(db)).single.payload) as Map<String, Object?>;
      expect(body.containsKey('client_result'), isFalse);
      expect(body['answers'], {'q2': 'B'});
    });
  });

  group('sending', () {
    test('sent once: its result replaces the phone\'s, the exam is synced and leaves the queue', () async {
      final (c, db) = app();
      var revisions = 0;
      c.listen(syncRevisionProvider, (_, _) => revisions++);
      final id = await takeMock(c);
      await sync(c).run();
      expect(api.posts, hasLength(1));
      final stored = (await ExamStore(db).result(id))!;
      expect(stored.source, 'server');
      expect(jsonDecode(stored.resultJson)['attempt_id'], id);
      expect((await ExamStore(db).exam(id))!.status, 'synced');
      expect(await queue(db), isEmpty);
      expect(revisions, greaterThanOrEqualTo(1));
      await sync(c).run();
      expect(api.posts, hasLength(1), reason: 'never sent again once its result is stored');
    });

    test('two runs at once send it once', () async {
      final (c, db) = app();
      api.onSubmit = (_) async => throw const CourseApiUnavailable('attempts');
      await takeMock(c); // the submit's own run fails: queued
      api.posts.clear();
      api.onSubmit = (payload) async => serverResult(payload);
      clock.advance(const Duration(minutes: 1));
      await Future.wait([sync(c).run(), sync(c).run(), sync(c).run()]);
      expect(api.posts, hasLength(1));
      expect(await queue(db), isEmpty);
    });

    test('offline: kept, retried after 30 s, then 60 s, with the same body; sent once online', () async {
      final (c, db) = app();
      api.onSubmit = (_) async => throw const CourseApiUnavailable('attempts');
      await takeMock(c);
      var row = (await queue(db)).single;
      expect((row.tries, row.lastErrorCode), (1, 'unavailable'));
      expect(row.nextTryAt.toUtc(), clock.now().add(const Duration(seconds: 30)));
      await sync(c).run(); // not due yet
      expect(api.posts, hasLength(1));
      clock.advance(const Duration(seconds: 30));
      await sync(c).run();
      row = (await queue(db)).single;
      expect((row.tries, row.nextTryAt.toUtc()), (2, clock.now().add(const Duration(seconds: 60))));
      clock.advance(const Duration(minutes: 1));
      api.onSubmit = (payload) async => serverResult(payload);
      await sync(c).run();
      expect(api.posts, hasLength(3));
      expect(api.posts.toSet(), hasLength(1), reason: 'the queued body is resent unchanged (idempotent attempt_id)');
      expect(await queue(db), isEmpty);
    });

    test('409 and the stored attempt is this one (same paper, times and answers): its result is kept', () async {
      final (c, db) = app();
      late String sent;
      api.onSubmit = (payload) async {
        sent = payload;
        throw const CourseApiConflict('attempts', 409);
      };
      api.onAttempt = (id) async => serverResult(sent, stored: true);
      final id = await takeMock(c);
      expect(api.gets, [id]);
      expect(api.tokens, ['token-a', 'token-a']);
      expect((await ExamStore(db).result(id))!.source, 'server');
      expect(await queue(db), isEmpty);
    });

    test(
      '409 and the stored attempt has other answers (or another paper): not shown as checked; kept, retried late',
      () async {
        for (final (other, why) in [
          ((String sent) => serverResult(sent, stored: true, answers: {'q1': 'B'}), 'answers'),
          ((String sent) => serverResult(sent.replaceFirst('"release":"', '"release":"x'), stored: true), 'release'),
          ((String sent) => serverResult(sent), 'no answers'),
        ]) {
          final (c, db) = app();
          late String sent;
          api.onSubmit = (payload) async {
            sent = payload;
            throw const CourseApiConflict('attempts', 409);
          };
          api.onAttempt = (id) async => other(sent);
          final id = await takeMock(c);
          expect((await ExamStore(db).result(id))!.source, 'local', reason: why);
          final row = (await queue(db)).single;
          expect((row.tries, row.lastErrorCode), (1, 'conflict'), reason: why);
          expect(row.nextTryAt.toUtc(), clock.now().add(const Duration(hours: 6)), reason: why);
        }
      },
    );

    test('401: nothing more is sent until the student signs in again; not a try, the reason kept', () async {
      final (c, db) = app();
      api.onSubmit = (_) async => throw const CourseApiUnauthorized('attempts', 401);
      await takeMock(c);
      final row = (await queue(db)).single;
      expect((row.tries, row.lastErrorCode), (0, 'unauthorized'));
    });

    test(
      'a sign-out and another sign-in during a run: nothing more of the first student is sent (with any token)',
      () async {
        final (c, db) = app();
        api.onSubmit = (_) async => throw const CourseApiUnavailable('attempts');
        await takeMock(c);
        await takeMock(c);
        expect(await queue(db), hasLength(2));
        clock.advance(const Duration(hours: 1));
        api.posts.clear();
        api.tokens.clear();
        api.onSubmit = (_) async {
          // While the first send hangs: A signs out, B signs in.
          await c.read(privateDataProvider).wipe();
          await c.read(privateDataProvider).signedInAs('00000000-0000-4000-8000-00000000000b');
          tokens.token = 'token-b';
          throw const CourseApiUnavailable('attempts');
        };
        await sync(c).run();
        expect(api.posts, hasLength(1));
        expect(api.tokens, ['token-a']);
        expect(await queue(db), isEmpty);
      },
    );

    test(
      'the token sent is the one the owner was checked with, even if the stored one changes before the send',
      () async {
        final (c, db) = app();
        api.onSubmit = (_) async => throw const CourseApiUnavailable('attempts');
        await takeMock(c);
        clock.advance(const Duration(hours: 1));
        api.posts.clear();
        api.tokens.clear();
        var reads = 0;
        tokens.onRead = () {
          if (++reads == 3) tokens.token = 'token-b'; // any read after the checked pair: someone else's by now
        };
        api.onSubmit = (payload) async => serverResult(payload);
        await sync(c).run();
        expect(api.tokens, ['token-a']);
      },
    );

    test(
      'the token changes between the owner check and the send: not sent; the next run sends it, with its token',
      () async {
        final (c, db) = app();
        api.onSubmit = (_) async => throw const CourseApiUnavailable('attempts');
        await takeMock(c);
        clock.advance(const Duration(hours: 1));
        api.posts.clear();
        api.tokens.clear();
        var reads = 0;
        tokens.onRead = () {
          if (++reads == 2) tokens.token = 'token-a2'; // refreshed while the uid was read
        };
        api.onSubmit = (payload) async => serverResult(payload);
        await sync(c).run();
        expect(api.tokens, ['token-a2']); // the pass stopped, and the rerun after it read both again
        expect(await queue(db), isEmpty);
      },
    );

    test('a refusal (422) waits the longest and keeps the attempt', () async {
      final (c, db) = app();
      api.onSubmit = (_) async => throw const CourseApiRequestError('attempts', 422);
      await takeMock(c);
      final row = (await queue(db)).single;
      expect((row.tries, row.lastErrorCode), (1, 'http_422'));
      expect(row.nextTryAt.toUtc(), clock.now().add(const Duration(hours: 6)));
    });

    test('a body that is not this attempt\'s result is not stored', () async {
      final (c, db) = app();
      api.onSubmit = (payload) async =>
          serverResult(payload.replaceFirst(RegExp(r'"attempt_id":"[^"]+"'), '"attempt_id":"x"'));
      final id = await takeMock(c);
      expect((await queue(db)).single.lastErrorCode, 'bad_response');
      expect((await ExamStore(db).result(id))!.source, 'local');
    });

    test("the server's mark differs: it stands, and grade_mismatch is logged with ids only", () async {
      final (c, db) = app();
      api.onSubmit = (payload) async => serverResult(payload, mark: '0.75');
      final id = await takeMock(c);
      expect(jsonDecode((await ExamStore(db).result(id))!.resultJson)['mark'], '0.75');
      expect(log.events.map((e) => e.$1), ['grade_mismatch']);
      expect(log.events.single.$2, {'attempt_id': id, 'note_code': 'TEST_2025-26', 'release': 'v1-test'});
    });

    test("never sent with someone else's token: not the owner, or no uid known", () async {
      final (c, db) = app();
      api.onSubmit = (_) async => throw const CourseApiUnavailable('attempts');
      await takeMock(c);
      clock.advance(const Duration(hours: 1));
      api.posts.clear();
      uids.token = '00000000-0000-4000-8000-000000000002';
      await sync(c).run();
      uids.token = null;
      await sync(c).run();
      expect(api.posts, isEmpty);
      expect(await queue(db), hasLength(1));
    });

    test('a demo exam is never sent, even one that somehow has an owner and a queue row', () async {
      final (c, db) = app();
      api.onSubmit = (_) async => throw const CourseApiUnavailable('attempts');
      await takeMock(c);
      await (db.update(db.examSessions)).write(const ExamSessionsCompanion(demo: Value(true)));
      clock.advance(const Duration(hours: 1));
      api.posts.clear();
      await sync(c).run();
      expect(api.posts, isEmpty);
      expect(await queue(db), hasLength(1));
    });

    test('the clock set back (planned more than 6 h ahead): due now, not when the clock catches up', () async {
      final (c, db) = app();
      api.onSubmit = (_) async => throw const CourseApiUnavailable('attempts');
      await takeMock(c); // next try 30 s after the hand-in
      final store = ExamStore(db);
      expect(await store.due(clock.now()), isEmpty);
      final back = clock.now().subtract(const Duration(days: 2));
      expect(await store.due(back), hasLength(1));
      expect(await store.due(clock.now().subtract(const Duration(hours: 5))), isEmpty); // within the longest wait
    });

    test("the next retry time is this student's: another owner's row due earlier doesn't hide it", () async {
      final (c, db) = app();
      api.onSubmit = (_) async => throw const CourseApiUnavailable('attempts');
      final mine = await takeMock(c);
      final other = await takeMock(c);
      final store = ExamStore(db);
      await (db.update(db.examSessions)..where((e) => e.attemptId.equals(other))).write(
        const ExamSessionsCompanion(ownerUid: Value('00000000-0000-4000-8000-000000000002')),
      );
      await store.retryLater(other, tries: 1, next: t0, code: 'unavailable'); // long past due, not sendable here
      final mineAt = (await store.queued(mine))!.$1.nextTryAt;
      expect(await store.nextDueFor(testUid), mineAt);
      expect(await store.nextDueFor('00000000-0000-4000-8000-000000000002'), t0.toLocal());
      expect(await store.nextDueFor('nobody'), isNull);
    });

    test('retry waits: 30 s doubling, at most 6 h', () {
      expect(
        [
          for (final t in [1, 2, 3, 10, 11, 50]) retryDelay(t),
        ],
        [
          const Duration(seconds: 30),
          const Duration(seconds: 60),
          const Duration(seconds: 120),
          const Duration(seconds: 15360),
          const Duration(hours: 6),
          const Duration(hours: 6),
        ],
      );
    });
  });

  group('whose attempts (D-037)', () {
    test("a sign-in by someone else removes the last student's exams and queue; the same student keeps them; demo "
        'exams stay', () async {
      final (c, db) = app();
      api.onSubmit = (_) async => throw const CourseApiUnavailable('attempts');
      final mine = await takeMock(c);
      final demo = await takeMock(c, demo: true);
      final store = ExamStore(db);
      final data = PrivateData(MemoryTokenStore(), MemoryTargetStore(), store, uids, MemorySavedPapersStore());
      await data.signedInAs(testUid);
      expect(await store.exam(mine), isNotNull);
      await data.signedInAs('00000000-0000-4000-8000-000000000002');
      expect(await store.exam(mine), isNull);
      expect(await queue(db), isEmpty);
      expect(await store.exam(demo), isNotNull);
      expect(uids.token, '00000000-0000-4000-8000-000000000002');
    });

    test('exams with no known owner: a sign-in by someone new removes them; the saved student signing in again keeps '
        'and claims them', () async {
      for (final (saved, signer, kept) in [
        (null, testUid, false), // nobody known: they can't be shown to be this student's
        ('00000000-0000-4000-8000-000000000002', testUid, false), // someone else was here
        (testUid, testUid, true), // an expired token, the same student again
      ]) {
        uids.token = null;
        final (c, db) = app();
        api.onSubmit = (_) async => throw const CourseApiUnavailable('attempts');
        final id = await takeMock(c); // started before the uid was known: no owner
        expect((await ExamStore(db).exam(id))!.ownerUid, isNull);
        uids.token = saved;
        await PrivateData(
          MemoryTokenStore(),
          MemoryTargetStore(),
          ExamStore(db),
          uids,
          MemorySavedPapersStore(),
        ).signedInAs(signer);
        final exam = await ExamStore(db).exam(id);
        expect(exam != null, kept, reason: '$saved');
        if (kept) expect(exam!.ownerUid, signer);
        expect(uids.token, signer);
      }
    });

    test('a launch check claims exams started before the uid was known', () async {
      uids.token = null;
      final (c, db) = app();
      api.onSubmit = (_) async => throw const CourseApiUnavailable('attempts');
      final id = await takeMock(c);
      expect((await ExamStore(db).exam(id))!.ownerUid, isNull);
      await PrivateData(
        MemoryTokenStore(),
        MemoryTargetStore(),
        ExamStore(db),
        uids,
        MemorySavedPapersStore(),
      ).confirmedAs(testUid);
      expect((await ExamStore(db).exam(id))!.ownerUid, testUid);
      clock.advance(const Duration(hours: 1));
      api.onSubmit = (payload) async => serverResult(payload);
      await sync(c).run();
      expect(await queue(db), isEmpty);
    });

    test('sign-out wipes the queue and the saved uid with the exams', () async {
      final (c, db) = app();
      api.onSubmit = (_) async => throw const CourseApiUnavailable('attempts');
      await takeMock(c);
      expect(await ExamStore(db).queuedCount(), 1);
      await PrivateData(MemoryTokenStore(), MemoryTargetStore(), ExamStore(db), uids, MemorySavedPapersStore()).wipe();
      expect(await ExamStore(db).queuedCount(), 0);
      expect(uids.token, isNull);
    });
  });
}
