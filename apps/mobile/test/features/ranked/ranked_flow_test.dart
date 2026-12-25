// F050: ranked mocks on the phone (FR-4.8, API_Design §2, D-060). course-service starts one (its id, its clock) and
// serves the paper without answers; the phone runs the timer from the server's start, never grades it, and queues the
// hand-in for `POST /ranked/{note_code}/submit` on the server's clock. The answer releases the paper with its answers.
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/auth/token_store.dart';
import 'package:studyroom_course/core/content/rules_asset.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/db/exam_store.dart';
import 'package:studyroom_course/core/telemetry/event_log.dart';
import 'package:studyroom_course/domain/grading.dart';
import 'package:studyroom_course/features/exam/data/exam_controller.dart';
import 'package:studyroom_course/features/exam/domain/exam_paper.dart';
import 'package:studyroom_course/features/papers/data/catalog.dart';
import 'package:studyroom_course/features/ranked/domain/ranked_start.dart';
import 'package:studyroom_course/features/result/data/attempt_sync.dart';
import 'package:studyroom_course/features/result/data/correction_sync.dart';
import 'package:studyroom_course/features/result/data/result_data.dart';
import 'package:studyroom_course/features/result/domain/attempt_payload.dart';
import 'package:studyroom_course/features/result/domain/attempt_result.dart';
import 'package:studyroom_course/features/review/data/review_data.dart';

import '../../helpers/auth_fakes.dart';
import '../../helpers/catalog_fixtures.dart';
import '../../helpers/exam_fakes.dart';
import '../../helpers/ranked_fakes.dart';
import '../../helpers/sync_fakes.dart';

const noteCode = rankedNoteCode;
const attemptId = rankedAttemptId;

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final rules = GradingRules.fromJson(
    jsonDecode(File('assets/grading/rules.json').readAsStringSync()) as Map<String, Object?>,
  );
  // The phone's clock; the server's runs [skew] ahead of it.
  final t0 = DateTime.utc(2026, 12, 23, 9);
  const skew = Duration(minutes: 7);
  late FakeExamClock clock;
  late FakeCourseApi api;
  late Directory dir;
  late File file;

  setUp(() async {
    clock = FakeExamClock(t0);
    api = FakeCourseApi();
    dir = await Directory.systemTemp.createTemp('studyroom_ranked');
    file = File('${dir.path}/studyroom.sqlite');
  });
  tearDown(() => dir.delete(recursive: true));

  Future<(ProviderContainer, AppDatabase)> launch() async {
    final db = AppDatabase(NativeDatabase(file));
    final c = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        examClockProvider.overrideWithValue(clock),
        examTickProvider.overrideWithValue(const Duration(days: 1)),
        gradingRulesProvider.overrideWith((ref) async => rules),
        tokenStoreProvider.overrideWithValue(MemoryTokenStore('token-a')),
        uidStoreProvider.overrideWithValue(MemoryTokenStore(testUid)),
        courseApiProvider.overrideWithValue(api),
        eventLogProvider.overrideWithValue(SpyEventLog()),
        syncClockProvider.overrideWithValue(() => clock.now()),
        correctionSyncProvider.overrideWithValue(NoCorrectionSync()),
      ],
    );
    addTearDown(() async {
      c.dispose();
      await db.close();
    });
    return (c, db);
  }

  ExamController controller(ProviderContainer c) => c.read(examControllerProvider.notifier);

  /// An auto-disposed provider's value, kept alive while it loads.
  Future<T> read<T>(ProviderContainer c, ProviderListenable<Future<T>> future, ProviderListenable<Object?> keep) {
    final sub = c.listen(keep, (_, _) {});
    return c.read(future).whenComplete(sub.close);
  }

  RankedStart started({DateTime? startedAt, int durationMin = 45, String id = attemptId}) => RankedStart.parse(
    startAnswer(startedAt: startedAt ?? t0.add(skew), serverTime: t0.add(skew), durationMin: durationMin, id: id),
    noteCode: noteCode,
    receivedAt: clock.now(),
  );

  Future<String> startRanked(ProviderContainer c, [RankedStart? ranked]) async {
    await c.read(examControllerProvider.future);
    return controller(c).startRanked(ranked ?? started(), courseId: 'DU-A-en');
  }

  group('the start answer', () {
    test('is read with the server clock\'s offset, and its times on the phone\'s clock', () {
      final ranked = started(startedAt: t0.add(skew).subtract(const Duration(minutes: 5)));
      expect(ranked.attemptId, attemptId);
      expect(ranked.offset, skew);
      expect(ranked.localStartedAt, t0.subtract(const Duration(minutes: 5)));
      expect(ranked.localEndAt, t0.add(const Duration(minutes: 40)));
      expect(ranked.uploadBy.difference(ranked.endsAt), const Duration(hours: 24));
      expect(ranked.paper.answersWithheld, isTrue);
      expect(ranked.paper.questions.every((q) => q.answer == null), isTrue);
    });

    test('a paper that came with its answers, or another paper, is refused', () {
      RankedStart read(String text) => RankedStart.parse(text, noteCode: noteCode, receivedAt: t0);
      expect(
        () => read(
          startAnswer(
            startedAt: t0,
            serverTime: t0,
            bundle: paperText(noteCode: noteCode),
          ),
        ),
        throwsA(isA<RankedShapeError>()),
        reason: 'answers before the hand-in are never taken',
      );
      expect(
        () => RankedStart.parse(
          startAnswer(startedAt: t0, serverTime: t0),
          noteCode: 'OTHER',
          receivedAt: t0,
        ),
        throwsA(isA<RankedShapeError>()),
      );
      final good = jsonDecode(startAnswer(startedAt: t0, serverTime: t0)) as Map<String, Object?>;
      for (final broken in <Map<String, Object?>>[
        {...good, 'attempt_id': 'not-a-uuid'},
        {...good, 'started_at': '2026-12-23T09:00:00'}, // no zone
        {...good, 'ends_at': good['started_at']},
        {...good, 'upload_by': '2026-12-23T08:00:00Z'},
        {...good, 'release': ''},
        {...good}..remove('server_time'),
        {...good, 'bundle': 'text'},
      ]) {
        expect(() => read(jsonEncode(broken)), throwsA(isA<RankedShapeError>()), reason: '$broken');
      }
      expect(() => read('<html>'), throwsA(isA<RankedShapeError>()));
    });

    test('a listing marks a ranked set; an older stored listing without the field is not ranked', () {
      expect(SetSummary.fromJson(setJson(ranked: true)).ranked, isTrue);
      expect(SetSummary.fromJson(setJson()).ranked, isFalse);
      expect(SetSummary.fromJson({...setJson()}..remove('ranked')).ranked, isFalse);
      expect(() => SetSummary.fromJson({...setJson(), 'ranked': 'yes'}), throwsA(isA<CatalogShapeError>()));
      expect(SetSummary.fromJson(SetSummary.fromJson(setJson(ranked: true)).toJson()).ranked, isTrue);
    });

    test('a listing carries its bonus-only count (F078); an older stored listing without it has none', () {
      expect(SetSummary.fromJson({...setJson(), 'bonus_only_count': 2}).bonusOnlyCount, 2);
      expect(SetSummary.fromJson({...setJson()}..remove('bonus_only_count')).bonusOnlyCount, 0);
      for (final bad in ['2', -1, 1.5]) {
        expect(() => SetSummary.fromJson({...setJson(), 'bonus_only_count': bad}), throwsA(isA<CatalogShapeError>()));
      }
      expect(
        SetSummary.fromJson(SetSummary.fromJson({...setJson(), 'bonus_only_count': 3}).toJson()).bonusOnlyCount,
        3,
      );
    });

    test('a withheld paper can never be graded or started as a mock', () async {
      final paper = ExamPaper.parse(withheldPaper());
      expect(paper.answersWithheld, isTrue);
      expect(() => paper.checkGradable(rules), throwsA(isA<ExamPaperError>()));
      final (c, _) = await launch();
      await c.read(examControllerProvider.future);
      expect(
        () => controller(c).start(withheldPaper(), courseId: 'DU-A-en', demo: false),
        throwsA(isA<ExamPaperError>()),
      );
    });

    test('the hand-in body: id, release, the server-clock hand-in, sorted answers and flags', () {
      final body = rankedPayload(
        attemptId: attemptId,
        release: 'v1-test',
        submittedAt: DateTime.utc(2026, 12, 23, 9, 30, 5, 900),
        answers: {'q3': 'C', 'q1': 'A'},
        flags: {'q3', 'q1'},
      );
      expect(
        body,
        '{"attempt_id":"$attemptId","release":"v1-test","submitted_at":"2026-12-23T09:30:05Z",'
        '"answers":{"q1":"A","q3":"C"},"flags":["q1","q3"]}',
      );
    });
  });

  group('the ranked exam', () {
    test('runs from the server\'s start: a mock started 10 min ago elsewhere has 35 min left', () async {
      final (c, db) = await launch();
      final id = await startRanked(c, started(startedAt: t0.add(skew).subtract(const Duration(minutes: 10))));
      final state = (await c.read(examControllerProvider.future))!;
      expect(state.ranked, isTrue);
      expect(state.remaining, const Duration(minutes: 35));
      final row = (await ExamStore(db).exam(id))!;
      expect((row.mode, row.demo, row.ownerUid, row.clockOffsetMs), ('ranked', false, testUid, skew.inMilliseconds));
      expect(row.startedAt.toUtc(), t0.subtract(const Duration(minutes: 10)));
      expect(ExamPaper.parse(row.bundle).answersWithheld, isTrue);
    });

    test('handed in: never graded on the phone, queued for the ranked route on the server\'s clock', () async {
      final (c, db) = await launch();
      api.onRankedSubmit = (nc, payload) async => throw const CourseApiUnavailable('ranked_submit');
      final id = await startRanked(c);
      await controller(c).choose('q1', 'A');
      await controller(c).toggleFlag('q2');
      clock.advance(const Duration(minutes: 20));
      final submitted = (await controller(c).submit())!;
      expect(submitted.result, isNull, reason: 'its answers are withheld: only course-service marks it');
      final store = ExamStore(db);
      expect(await store.result(id), isNull);
      final (row, _) = (await store.queued(id))!;
      expect(jsonDecode(row.payload), {
        'attempt_id': id,
        'release': 'v1-test',
        'submitted_at': '2026-12-23T09:27:00Z', // the phone's 09:20 + the server's 7 min ahead
        'answers': {'q1': 'A'},
        'flags': ['q2'],
      });
      expect(await store.queuedCount(), 1, reason: 'sign-out warns that it would be lost');
    });

    test('killed and reopened: the same clock and offset; past its end it is handed in at once', () async {
      var (c, db) = await launch();
      final id = await startRanked(c);
      await controller(c).choose('q2', 'B');
      c.dispose();
      await db.close();
      clock.advance(const Duration(hours: 2));
      (c, db) = await launch();
      expect(await c.read(examControllerProvider.future), isNotNull);
      final (row, exam) = (await ExamStore(db).queued(id))!;
      expect(exam.status, ExamStatus.submitted.name);
      expect(jsonDecode(row.payload)['submitted_at'], '2026-12-23T09:52:00Z', reason: 'stopped at its end (09:45)');
      expect(c.read(handInNoticeProvider)?.reason, HandInReason.timeUp);
    });

    test('a ranked mock already past its end when it starts is handed in at once', () async {
      final (c, db) = await launch();
      final id = await startRanked(c, started(startedAt: t0.add(skew).subtract(const Duration(hours: 1))));
      expect((await ExamStore(db).exam(id))!.status, isNot(ExamStatus.running.name));
    });

    test('one this phone already handed in is not started again: its result is the place to go', () async {
      final (c, _) = await launch();
      api.onRankedSubmit = (nc, payload) async => throw const CourseApiUnavailable('ranked_submit');
      await startRanked(c);
      await controller(c).submit();
      expect(
        () => controller(c).startRanked(started(), courseId: 'DU-A-en'),
        throwsA(isA<RankedOnPhone>().having((e) => e.attemptId, 'attemptId', attemptId)),
      );
    });

    test('not while another exam runs', () async {
      final (c, _) = await launch();
      await c.read(examControllerProvider.future);
      await controller(c).start(paperText(), courseId: 'DU-A-en', demo: false);
      expect(() => startRanked(c), throwsA(isA<ExamAlreadyRunning>()));
    });
  });

  group('sent to course-service', () {
    test('its result and the paper with the answers are stored; review then shows them', () async {
      final (c, db) = await launch();
      api.onRankedSubmit = (nc, payload) async => submitAnswer(payload);
      final id = await startRanked(c);
      await controller(c).choose('q1', 'A');
      await controller(c).submit();
      await c.read(attemptSyncProvider).run();
      expect(api.ranked, ['submit $noteCode']);
      expect(api.tokens.last, 'token-a');
      expect(api.posts, isEmpty, reason: 'never through POST /attempts');
      final store = ExamStore(db);
      final exam = (await store.exam(id))!;
      expect(exam.status, ExamStatus.synced.name);
      expect(ExamPaper.parse(exam.bundle).answersWithheld, isFalse);
      expect(ExamPaper.parse(exam.bundle).question('q1')!.answer, 'A');
      final stored = (await store.result(id))!;
      expect(stored.source, 'server');
      final json = jsonDecode(stored.resultJson) as Map<String, Object?>;
      expect(json.containsKey('bundle'), isFalse, reason: 'the paper is kept with the exam, once');
      expect(AttemptResult.fromJson(json).onTime, isTrue);
      final view = await read(c, resultProvider(id).future, resultProvider(id));
      expect((view.status, view.result!.mark, view.paper!.answersWithheld), (ResultStatus.confirmed, '2.75', false));
      expect((await read(c, reviewProvider(id).future, reviewProvider(id))).items, isNotEmpty);
    });

    test('graded on a release corrected meanwhile (F052): that paper and release are stored with the exam', () async {
      final (c, db) = await launch();
      final v2 = paperText(
        noteCode: noteCode,
        release: 'v2-test',
        questions: [
          ('q1', 'physics', 'C', false, false),
          ('q2', 'physics', 'B', false, false),
          ('q3', 'chemistry', 'C', false, false),
          ('q4', 'chemistry', 'D', true, false),
          ('q5', 'math', null, false, true),
        ],
      );
      api.onRankedSubmit = (nc, payload) async => submitAnswer(payload, bundle: v2, release: 'v2-test');
      final id = await startRanked(c);
      await controller(c).submit();
      await c.read(attemptSyncProvider).run();
      final exam = (await ExamStore(db).exam(id))!;
      expect((exam.status, exam.release), (ExamStatus.synced.name, 'v2-test'));
      expect(ExamPaper.parse(exam.bundle).question('q1')!.answer, 'C');
    });

    test('before it is marked, review says the answers come later', () async {
      final (c, _) = await launch();
      api.onRankedSubmit = (nc, payload) async => throw const CourseApiUnavailable('ranked_submit');
      final id = await startRanked(c);
      await controller(c).submit();
      await expectLater(read(c, reviewProvider(id).future, reviewProvider(id)), throwsA(isA<ReviewAnswersWithheld>()));
      final view = await read(c, resultProvider(id).future, resultProvider(id));
      expect((view.result, view.status), (null, ResultStatus.waiting));
    });

    test('marked but not ranked: on_time false is kept', () async {
      final (c, db) = await launch();
      api.onRankedSubmit = (nc, payload) async => submitAnswer(payload, onTime: false);
      final id = await startRanked(c);
      await controller(c).submit();
      await c.read(attemptSyncProvider).run();
      final result = AttemptResult.fromJson(jsonDecode((await ExamStore(db).result(id))!.resultJson));
      expect(result.onTime, isFalse);
    });

    test('an answer that releases no paper with answers is not stored, and waits the longest', () async {
      for (final bundle in [
        withheldPaper(),
        paperText(noteCode: 'OTHER'),
        paperText(noteCode: noteCode, release: 'v9'),
      ]) {
        api = FakeCourseApi();
        file = File('${dir.path}/bad_${api.hashCode}.sqlite'); // a phone of its own
        final (c, db) = await launch();
        api.onRankedSubmit = (nc, payload) async => submitAnswer(payload, bundle: bundle);
        final id = await startRanked(c, started(id: newAttemptId()));
        await controller(c).submit();
        await c.read(attemptSyncProvider).run();
        final store = ExamStore(db);
        final (row, exam) = (await store.queued(id))!;
        expect((row.lastErrorCode, exam.status), ('bad_response', ExamStatus.submitted.name));
        expect(ExamPaper.parse(exam.bundle).answersWithheld, isTrue);
        expect(await store.result(id), isNull);
      }
    });

    test('a 409 (another hand-in under this id) is a refusal; offline it is retried', () async {
      final (c, db) = await launch();
      api.onRankedSubmit = (nc, payload) async => throw const CourseApiConflict('ranked_submit', 409);
      final id = await startRanked(c);
      await controller(c).submit();
      await c.read(attemptSyncProvider).run();
      expect((await ExamStore(db).queued(id))!.$1.lastErrorCode, 'http_409');
      expect(api.gets, isEmpty, reason: 'no GET /attempts comparison for a ranked mock');
    });

    test('a ranked mock counts with the mocks on the phone once marked', () async {
      final (c, db) = await launch();
      api.onRankedSubmit = (nc, payload) async => submitAnswer(payload);
      await startRanked(c);
      await controller(c).submit();
      await c.read(attemptSyncProvider).run();
      final mocks = await ExamStore(db).submittedMocks('DU-A-en', demo: false);
      expect(mocks.single.$1.mode, 'ranked');
    });
  });
}
