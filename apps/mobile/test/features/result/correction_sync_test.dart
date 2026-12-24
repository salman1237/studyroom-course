// F052: re-graded attempts reach the phone and a changed mock mark is announced (API_Design §3, D-047).
import 'dart:convert';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/db/exam_store.dart';
import 'package:studyroom_course/features/papers/data/catalog.dart';
import 'package:studyroom_course/features/result/data/correction_sync.dart';
import 'package:studyroom_course/features/result/domain/correction.dart';

import '../../helpers/auth_fakes.dart';
import '../../helpers/exam_fakes.dart';
import '../../helpers/sync_fakes.dart';

const attemptId = '00000000-0000-4000-8000-0000000000a1';
const noteCode = 'DU_A_2025-26';
final t0 = DateTime.utc(2026, 12, 24, 9);

/// A correction as `GET /me/corrections` lists it.
Correction correction({
  String id = 'c1',
  String attempt = attemptId,
  String from = 'v1-test',
  String to = 'v2-test',
  String? oldMark = '40.00',
  String? newMark = '41.00',
  String mode = 'mock',
}) => Correction.fromJson({
  'correction_id': id,
  'attempt_id': attempt,
  'note_code': noteCode,
  'course_id': 'DU-A-bn',
  'mode': mode,
  'from_release': from,
  'to_release': to,
  'old_mark': oldMark,
  'new_mark': newMark,
  'old_percent': oldMark == null ? null : '50.0',
  'new_percent': newMark == null ? null : '51.0',
  'corrected_question_ids': ['q1'],
  'created_at': '2026-12-24T21:00:05Z',
});

/// `GET /attempts/{id}` after the re-grade: on [release], with [mark].
String stored({String release = 'v2-test', String mark = '41.00', String attempt = attemptId}) => jsonEncode({
  ...jsonDecode(resultText(mark: mark)) as Map<String, Object?>,
  'attempt_id': attempt,
  'note_code': noteCode,
  'release': release,
  'mode': 'mock',
  'grade_matches_client': null,
});

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late ExamStore store;
  late FakeCourseApi api;
  late MemoryTokenStore tokens;
  late MemoryTokenStore uids;

  /// Release → bundle text course-service serves for the set (`?release=`).
  late Map<String, String> served;
  late int changes;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    store = ExamStore(db);
    api = FakeCourseApi();
    tokens = MemoryTokenStore('token-a');
    uids = MemoryTokenStore(testUid);
    served = {
      for (final r in ['v1-test', 'v2-test', 'v3-test', 'v4-test']) r: paperText(noteCode: noteCode, release: r),
    };
    changes = 0;
    api.onBundle = (code, release) async {
      final text = code == noteCode ? served[release] : null;
      if (text == null) throw const CourseApiNotFound('bundle', 404);
      return BundleBody(Bundle.parse(code, text), null);
    };
  });

  CorrectionSync sync() => CorrectionSync(
    store: store,
    api: api,
    tokens: tokens,
    uids: uids,
    now: () => t0.add(const Duration(hours: 12)),
    onChanged: () => changes++,
  );

  /// The mock as it stands on the phone after its result came back from course-service: v1, 40.00.
  Future<void> seedSynced({String id = attemptId, String owner = testUid, String source = 'server'}) =>
      seedSubmittedExam(
        db,
        attemptId: id,
        startedAt: t0,
        noteCode: noteCode,
        ownerUid: owner,
        result: resultText(mark: '40.00'),
        source: source,
        answers: const {'q1': 'B'},
      );

  Future<StoredCorrectionNotice?> notice([String id = attemptId]) =>
      (db.select(db.correctionNotices)..where((n) => n.attemptId.equals(id))).getSingleOrNull();

  test(
    'a re-graded mock: its result, paper and release are replaced, a notice is kept, then it is marked seen',
    () async {
      await seedSynced();
      api.onCorrections = () async => [correction()];
      api.onAttempt = (id) async => stored();
      await sync().run();
      final exam = (await store.exam(attemptId))!;
      expect((exam.release, exam.status), ('v2-test', 'synced'));
      expect(exam.bundle, served['v2-test'], reason: 'review and the subject figures use the corrected key');
      final result = (await store.result(attemptId))!;
      expect((result.source, jsonDecode(result.resultJson)['mark']), ('server', '41.00'));
      expect((await store.answers(attemptId)).single.choice, 'B', reason: 'the answers never change');
      final n = (await notice())!;
      expect((n.courseId, n.noteCode, n.oldMark, n.newMark), ('DU-A-bn', noteCode, '40.00', '41.00'));
      expect(api.seen, ['c1']);
      expect(api.gets, [attemptId]);
      expect(changes, 1, reason: 'the screens read results again');
      expect({...api.tokens, ...api.correctionTokens}, {'token-a'});
    },
  );

  test(
    'several corrections of one attempt: read once; the notice runs from the first old mark to the last new one',
    () async {
      await seedSynced();
      // newest first, as course-service lists them
      api.onCorrections = () async => [
        correction(id: 'c2', from: 'v2-test', to: 'v3-test', oldMark: '41.00', newMark: '39.75'),
        correction(id: 'c1'),
      ];
      api.onAttempt = (id) async => stored(release: 'v3-test', mark: '39.75');
      await sync().run();
      expect(api.gets, [attemptId]);
      final n = (await notice())!;
      expect((n.oldMark, n.newMark), ('40.00', '39.75'));
      expect(api.seen, ['c1', 'c2']);
      expect((await store.exam(attemptId))!.release, 'v3-test');
    },
  );

  test('a later correction keeps the mark the student saw first; one that brings it back removes the notice', () async {
    await seedSynced();
    api.onCorrections = () async => [correction()];
    api.onAttempt = (id) async => stored();
    await sync().run();
    api.onCorrections = () async => [
      correction(id: 'c2', from: 'v2-test', to: 'v3-test', oldMark: '41.00', newMark: '42.50'),
    ];
    api.onAttempt = (id) async => stored(release: 'v3-test', mark: '42.50');
    await sync().run();
    expect(((await notice())!.oldMark, (await notice())!.newMark), ('40.00', '42.50'));
    api.onCorrections = () async => [
      correction(id: 'c3', from: 'v3-test', to: 'v4-test', oldMark: '42.50', newMark: '40.0'),
    ];
    api.onAttempt = (id) async => stored(release: 'v4-test', mark: '40.00');
    await sync().run();
    expect(await notice(), isNull, reason: '40.0 is the mark the student saw: nothing changed for them');
    expect(api.seen, ['c1', 'c2', 'c3']);
  });

  test('a re-grade that leaves the mark as it was: result and paper replaced, no notice', () async {
    await seedSynced();
    api.onCorrections = () async => [correction(newMark: '40.00')];
    api.onAttempt = (id) async => stored(mark: '40.00');
    await sync().run();
    expect((await store.exam(attemptId))!.release, 'v2-test');
    expect(await notice(), isNull);
    expect(api.seen, ['c1']);
  });

  test('a practice or drill correction (no marks) updates the attempt without a notice', () async {
    await seedSynced();
    api.onCorrections = () async => [correction(mode: 'drill', oldMark: null, newMark: null)];
    api.onAttempt = (id) async => stored();
    await sync().run();
    expect((await store.exam(attemptId))!.release, 'v2-test');
    expect(await notice(), isNull);
    expect(api.seen, ['c1']);
  });

  test('an attempt not on this phone has nothing to update: marked seen without reading it', () async {
    api.onCorrections = () async => [correction()];
    await sync().run();
    expect(api.gets, isEmpty);
    expect(api.seen, ['c1']);
    expect(changes, 0);
  });

  test('one still queued here waits: its send stores the current result first', () async {
    await seedSynced(source: 'local');
    api.onCorrections = () async => [correction()];
    api.onAttempt = (id) async => stored();
    await sync().run();
    expect((await store.exam(attemptId))!.release, 'v1-test');
    expect(api.gets, isEmpty);
    expect(api.seen, isEmpty);
  });

  test("another student's attempt on this phone is never touched", () async {
    await seedSynced(owner: '00000000-0000-4000-8000-000000000002');
    api.onCorrections = () async => [correction()];
    api.onAttempt = (id) async => stored();
    await sync().run();
    expect((await store.exam(attemptId))!.release, 'v1-test');
    expect(api.gets, isEmpty);
    expect(api.seen, isEmpty);
  });

  test("the attempt's own release is fetched, even when a later release (that corrected nothing) is current", () async {
    await seedSynced();
    api.onCorrections = () async => [correction()];
    api.onAttempt = (id) async => stored(); // still on v2 on the server; v3 is current
    await sync().run();
    expect(api.bundleCalls, [(noteCode, 'v2-test')]);
    expect((await store.exam(attemptId))!.release, 'v2-test');
    expect(api.seen, ['c1']);
  });

  test('a bundle that is not on the release asked for, or not served, waits for the next run', () async {
    await seedSynced();
    api.onCorrections = () async => [correction()];
    api.onAttempt = (id) async => stored();
    served['v2-test'] = paperText(noteCode: noteCode, release: 'v1-test');
    await sync().run();
    served.remove('v2-test');
    await sync().run();
    expect((await store.exam(attemptId))!.release, 'v1-test');
    expect(await notice(), isNull);
    expect(api.seen, isEmpty);
    served['v2-test'] = paperText(noteCode: noteCode, release: 'v2-test');
    await sync().run();
    expect((await store.exam(attemptId))!.release, 'v2-test');
    expect(api.seen, ['c1']);
  });

  test('a notice dismissed before a failed "seen" went through stays dismissed', () async {
    await seedSynced();
    api.onCorrections = () async => [correction()];
    api.onAttempt = (id) async => stored();
    api.onSeen = (id) async => throw const CourseApiUnavailable('correction_seen');
    await sync().run();
    await store.dismissCorrectionNotice(attemptId);
    api.onSeen = (id) async {};
    await sync().run();
    expect(api.seen, ['c1']);
    expect(await notice(), isNull);
  });

  test("a read-back that isn't this attempt, or not a result, is not stored", () async {
    await seedSynced();
    api.onCorrections = () async => [correction()];
    api.onAttempt = (id) async => stored(attempt: '00000000-0000-4000-8000-0000000000ff');
    await sync().run();
    api.onAttempt = (id) async => '{"attempt_id": "$attemptId", "release": "v2-test"}';
    await sync().run();
    api.onAttempt = (id) async =>
        jsonEncode({...jsonDecode(stored()) as Map<String, Object?>, 'note_code': 'DU_B_2025-26'});
    await sync().run();
    api.onAttempt = (id) async => 'not json';
    await sync().run();
    expect((await store.exam(attemptId))!.release, 'v1-test');
    expect(await notice(), isNull);
    expect(api.seen, isEmpty);
  });

  test(
    'offline or refused: nothing changes, and a failed "seen" is sent again next time (the notice stays as it was)',
    () async {
      await seedSynced();
      api.onCorrections = () async => throw const CourseApiUnavailable('corrections');
      await sync().run();
      api.onCorrections = () async => throw const CourseApiUnauthorized('corrections', 401);
      await sync().run();
      expect(api.gets, isEmpty);
      api.onCorrections = () async => [correction()];
      api.onAttempt = (id) async => stored();
      api.onSeen = (id) async => throw const CourseApiUnavailable('correction_seen');
      await sync().run();
      expect((await notice())!.oldMark, '40.00');
      expect(api.seen, isEmpty);
      api.onSeen = (id) async {};
      await sync().run();
      expect(((await notice())!.oldMark, (await notice())!.newMark), ('40.00', '41.00'));
      expect(api.seen, ['c1']);
    },
  );

  test('signed out: nothing is asked; another sign-in during a run stops it', () async {
    await seedSynced();
    await seedSynced(id: '00000000-0000-4000-8000-0000000000a2');
    tokens.token = null;
    api.onCorrections = () async => [correction()];
    await sync().run();
    expect(api.tokens, isEmpty);
    expect(api.correctionTokens, isEmpty);
    tokens.token = 'token-a';
    api.onCorrections = () async => [
      correction(id: 'c2', attempt: '00000000-0000-4000-8000-0000000000a2'),
      correction(),
    ];
    api.onAttempt = (id) async {
      tokens.token = 'token-b'; // someone else signed in while the first attempt was read
      uids.token = '00000000-0000-4000-8000-000000000002';
      return stored(attempt: id);
    };
    await sync().run();
    expect(api.gets, [attemptId], reason: 'the second attempt is not read with the new token');
    expect({...api.tokens, ...api.correctionTokens}, {'token-a'});
  });

  test('a dismissed notice is gone; sign-out wipes notices with the exams', () async {
    await seedSynced();
    api.onCorrections = () async => [correction()];
    api.onAttempt = (id) async => stored();
    await sync().run();
    expect((await store.correctionNotices('DU-A-bn')).single.attemptId, attemptId);
    expect(await store.correctionNotices('DU-B-bn'), isEmpty);
    await store.dismissCorrectionNotice(attemptId);
    expect(await store.correctionNotices('DU-A-bn'), isEmpty);
    await db
        .into(db.correctionNotices)
        .insert(
          CorrectionNoticesCompanion.insert(
            attemptId: attemptId,
            courseId: 'DU-A-bn',
            noteCode: noteCode,
            oldMark: '1.00',
            newMark: '2.00',
            createdAt: t0,
          ),
        );
    await store.clear();
    expect(await db.select(db.correctionNotices).get(), isEmpty);
  });

  test('the store writes a correction only for a synced exam of this student and paper, never a demo one', () async {
    Future<bool> apply({String id = attemptId, String uid = testUid, String note = noteCode}) => store.applyCorrection(
      attemptId: id,
      uid: uid,
      noteCode: note,
      release: 'v2-test',
      bundleJson: served['v2-test']!,
      resultJson: stored(),
      at: t0,
      oldMark: '40.00',
      newMark: '41.00',
    );
    await seedSynced(source: 'local'); // still queued
    await seedSubmittedExam(
      db,
      attemptId: '00000000-0000-4000-8000-0000000000d1',
      startedAt: t0,
      noteCode: noteCode,
      demo: true,
      ownerUid: testUid,
      result: resultText(mark: '40.00'),
    );
    expect(await apply(), isFalse, reason: 'queued');
    expect(await apply(id: '00000000-0000-4000-8000-0000000000d1'), isFalse, reason: 'demo');
    expect(await apply(id: '00000000-0000-4000-8000-0000000000ff'), isFalse, reason: 'not on this phone');
    await store.storeServerResult(attemptId, resultText(mark: '40.00'));
    expect(await apply(uid: '00000000-0000-4000-8000-000000000002'), isFalse, reason: "another student's");
    expect(await apply(note: 'DU_B_2025-26'), isFalse, reason: 'another paper');
    expect((await store.exam(attemptId))!.release, 'v1-test');
    expect(await db.select(db.correctionNotices).get(), isEmpty);
    expect(await apply(), isTrue);
    expect((await store.exam(attemptId))!.release, 'v2-test');
  });

  group('the corrections list from course-service', () {
    Map<String, Object?> item() => {
      'correction_id': 'c1',
      'attempt_id': '00000000-0000-4000-8000-0000000000A1',
      'note_code': noteCode,
      'course_id': 'DU-A-bn',
      'mode': 'mock',
      'from_release': 'v1',
      'to_release': 'v2',
      'old_mark': '40.25',
      'new_mark': '41.50',
      'unknown_field': true,
    };

    test('is read with unknown fields ignored; the attempt id is compared in lower case', () {
      final list = correctionsFromJson({
        'items': [item()],
      });
      expect((list.single.attemptId, list.single.oldMark, list.single.newMark), (attemptId, '40.25', '41.50'));
    });

    test('a missing field, a mark that is not exact decimal text, or a mock without marks is refused', () {
      for (final broken in <Map<String, Object?>>[
        {...item()}..remove('attempt_id'),
        {...item(), 'old_mark': 40.25},
        {...item(), 'new_mark': '4e1'},
        {...item(), 'new_mark': null},
        {...item(), 'mode': 7},
      ]) {
        expect(
          () => correctionsFromJson({
            'items': [broken],
          }),
          throwsA(isA<CorrectionShapeError>()),
          reason: '$broken',
        );
      }
      expect(() => correctionsFromJson({'items': 'x'}), throwsA(isA<CorrectionShapeError>()));
      expect(() => correctionsFromJson([]), throwsA(isA<CorrectionShapeError>()));
    });
  });
}
