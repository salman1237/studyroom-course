// F132: a student's mocks and drills on course-service come back to a phone that doesn't have them, and count as if taken
// here; nothing on the phone is touched; never with another student's token.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/db/exam_store.dart';
import 'package:studyroom_course/features/papers/data/catalog.dart';
import 'package:studyroom_course/features/result/data/history_sync.dart';
import 'package:studyroom_course/features/result/domain/past_attempt.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/auth_fakes.dart';
import '../../helpers/exam_fakes.dart';
import '../../helpers/sync_fakes.dart';

final _start = DateTime.utc(2027, 1, 2, 9);

PastAttempt past(String id, {String mode = 'mock', String release = 'v1-test', int daysAgo = 0}) => PastAttempt(
  id: id,
  courseId: 'DU-A-bn',
  noteCode: 'DU_A_2025-26',
  release: release,
  mode: mode,
  startedAt: _start.subtract(Duration(days: daysAgo)),
  submittedAt: _start.subtract(Duration(days: daysAgo)).add(const Duration(minutes: 40)),
  seconds: 2400,
);

void main() {
  late AppDatabase db;
  late ExamStore store;
  late FakeCourseApi api;
  late MemoryTokenStore tokens;
  late MemoryTokenStore uids;
  late int changes;
  late HistorySync sync;

  Future<Set<String>> ids() async => (await store.releases()).keys.toSet();

  setUp(() {
    db = memoryDatabase();
    store = ExamStore(db);
    addTearDown(store.dispose);
    tokens = MemoryTokenStore('test-token');
    uids = MemoryTokenStore(testUid);
    changes = 0;
    api = FakeCourseApi();
    final questions = [
      for (final q in (jsonDecode(paperText()) as Map)['questions'] as List) (q as Map)['id'] as String,
    ];
    // the first answered, the second skipped or blank, the third blank and flagged
    api
      ..onAttempt = (id) async {
        final attempt = api.history.singleWhere((a) => a.id == id);
        final drill = attempt.mode == 'drill';
        return jsonEncode({
          ...jsonDecode(resultText()) as Map,
          'attempt_id': id,
          'note_code': attempt.noteCode,
          'release': attempt.release,
          'mode': attempt.mode,
          if (drill) ...{'mark': null, 'percent': null},
          'answers': [
            {'question_id': questions[0], 'num': 1, 'choice': 'A', 'outcome': 'right', 'flagged': false},
            {'question_id': questions[1], 'num': 2, 'choice': null, 'outcome': 'blank', 'flagged': false},
            if (!drill) {'question_id': questions[2], 'num': 3, 'choice': null, 'outcome': 'blank', 'flagged': true},
          ],
        });
      }
      ..onBundle = (noteCode, release) async =>
          BundleBody(Bundle.parse(noteCode, paperText(noteCode: noteCode, release: release!)), null);
    sync = HistorySync(
      store: store,
      db: db,
      api: api,
      tokens: tokens,
      uids: uids,
      now: () => _start.add(const Duration(hours: 1)),
      onChanged: () => changes++,
    );
  });

  test('a mock and a drill come back as they were: owner, times, answers, result, paper; told once', () async {
    api.history = [past('m1'), past('d1', mode: 'drill', daysAgo: 1)];
    var answered = 0;
    store.answered.listen((_) => answered++);
    await sync.run();
    final mock = (await store.exam('m1'))!;
    expect((mock.status, mock.ownerUid, mock.demo, mock.courseId), ('synced', testUid, false, 'DU-A-bn'));
    expect(mock.submittedAt!.toUtc(), _start.add(const Duration(minutes: 40)));
    expect(mock.endAt.toUtc(), _start.add(const Duration(minutes: 45)));
    expect((await store.result('m1'))!.source, 'server');
    final answers = await store.answers('m1');
    expect([for (final a in answers) (a.choice, a.flagged)], [('A', false), (null, true)]);
    expect((await store.answers('d1')).map((a) => a.choice), ['A', null]); // a drill keeps what was skipped
    expect(await store.submittedMocks('DU-A-bn', demo: false), hasLength(1));
    expect(await store.submittedDrills('DU-A-bn', demo: false), hasLength(1));
    expect(await store.answeredAt(demo: false), hasLength(2)); // the streak has them
    expect(await store.queuedCount(), 0); // nothing is sent again
    expect((changes, answered), (1, 1));
    expect(api.bundleCalls, hasLength(1), reason: 'the two share a paper');
  });

  test('what is on the phone is never asked for nor touched; running again changes nothing', () async {
    await seedSubmittedExam(db, attemptId: 'm1', startedAt: _start, ownerUid: testUid, result: resultText());
    api.history = [past('m1')];
    await sync.run();
    expect(api.gets, isEmpty);
    expect((await store.exam('m1'))!.status, 'submitted');
    api.history = [past('m1'), past('m2')];
    await sync.run();
    await sync.run();
    expect(api.gets, ['m2']);
    expect(changes, 1);
  });

  test('a long history: the newest 100 mocks and 200 drills, so drills never crowd the mocks out', () async {
    api.history = [
      for (var i = 0; i < 260; i++) past('d$i', mode: 'drill', daysAgo: i),
      for (var i = 0; i < 130; i++) past('m$i', daysAgo: 300 + i),
    ];
    await sync.run();
    final here = await ids();
    expect(here.where((id) => id.startsWith('d')), hasLength(200));
    expect(here.where((id) => id.startsWith('m')), hasLength(100));
    expect(here, containsAll(['d199', 'm99']));
    expect(api.bundleCalls, hasLength(1), reason: 'one paper, read once');
    expect(changes, 2); // after the first ten, and at the end
    await sync.run();
    expect(api.gets, hasLength(300));
  });

  test(
    'a paper comes from the phone when it has that release; else it stays as a download, for its mistakes',
    () async {
      const code = 'DU_A_2025-26';
      api.history = [past('m1')];
      await db.saveBundle(
        noteCode: code,
        release: 'v1-test',
        etag: null,
        json: paperText(noteCode: code),
        at: _start,
      );
      await sync.run();
      expect((await ids()).single, 'm1');
      expect(api.bundleCalls, isEmpty);
      await db.deleteBundle(code);
      api.history = [past('m2'), past('m1')];
      await sync.run();
      expect(api.bundleCalls, [(code, 'v1-test')]);
      expect((await db.bundle(code))!.release, 'v1-test');
      await db.saveBundle(noteCode: code, release: 'v1-test', etag: null, json: 'damaged', at: _start);
      api.history = [past('m3'), past('m2'), past('m1')];
      await sync.run();
      expect(api.bundleCalls, hasLength(2));
      expect(await ids(), {'m1', 'm2', 'm3'});
    },
  );

  test('corrected and seen on another phone: this one takes the new key and mark too, with the notice', () async {
    api.history = [past('m1')];
    await sync.run();
    api.history = [past('m1', release: 'v2-test')];
    final answer = api.onAttempt;
    api.onAttempt = (id) async => jsonEncode({...jsonDecode(await answer(id)) as Map, 'mark': '60.50'});
    await sync.run();
    final exam = (await store.exam('m1'))!;
    expect((exam.release, jsonDecode(exam.bundle)['release']), ('v2-test', 'v2-test'));
    expect(jsonDecode((await store.result('m1'))!.resultJson)['mark'], '60.50');
    expect([for (final a in await store.answers('m1')) a.choice], ['A', null]); // the same answers
    final notice = (await store.correctionNotices('DU-A-bn')).single;
    expect((notice.oldMark, notice.newMark), ('61.75', '60.50'));
    final calls = api.gets.length;
    await sync.run();
    expect(api.gets, hasLength(calls));
  });

  test('offline half way: what came stays, the rest comes next time', () async {
    api.history = [past('m1'), past('m2')];
    final answer = api.onAttempt;
    api.onAttempt = (id) async => id == 'm2' ? throw const CourseApiUnavailable('attempt') : answer(id);
    await sync.run();
    expect(await ids(), {'m1'});
    api.onAttempt = answer;
    await sync.run();
    expect(await ids(), {'m1', 'm2'});
  });

  test('one that cannot be had, read, or has its answers withheld is left out; the others come', () async {
    api.history = [
      for (final id in ['gone', 'broken', 'other', 'withheld', 'good']) past(id, release: 'v1-$id'),
    ];
    final answer = api.onAttempt;
    api
      ..onAttempt = (id) async {
        return switch (id) {
          'gone' => throw const CourseApiNotFound('attempt', 404),
          'broken' => '{"attempt_id": "broken"}',
          'other' => (await answer(id)).replaceAll('"attempt_id":"other"', '"attempt_id":"m9"'),
          _ => await answer(id),
        };
      }
      ..onBundle = (noteCode, release) async {
        final text = paperText(noteCode: noteCode, release: release!);
        final paper = {
          ...jsonDecode(text) as Map<String, Object?>,
          if (release == 'v1-withheld') 'answers_withheld': true,
        };
        return BundleBody(Bundle.parse(noteCode, jsonEncode(paper)), null);
      };
    await sync.run();
    expect(await ids(), {'good'});
  });

  test('signed out, or someone else signed in meanwhile: stopped, and nothing of it stays', () async {
    tokens.token = null;
    api.history = [past('m1')];
    await sync.run();
    expect(api.listed, isEmpty);
    tokens.token = 'test-token';
    final answer = api.onBundle;
    api.onBundle = (noteCode, release) async {
      tokens.token = 'other-token';
      uids.token = 'another-uid';
      return answer(noteCode, release);
    };
    await sync.run();
    expect(await ids(), isEmpty);
  });

  test('someone else signs in while it runs: theirs comes after it, without waiting for the next launch', () async {
    api.history = [past('m1')];
    final answer = api.onAttempt;
    api.onAttempt = (id) async {
      if (uids.token == testUid) {
        tokens.token = 'other-token';
        uids.token = 'another-uid';
        await sync.run().timeout(Duration.zero, onTimeout: () {}); // as their sign-in does
      }
      return answer(id);
    };
    await sync.run();
    expect((await store.exam('m1'))!.ownerUid, 'another-uid');
  });

  test('held for a delete: nothing is read back meanwhile, also when the app comes back then', () async {
    api.history = [past('m1'), past('m2')];
    final running = sync.run();
    await sync.hold(() async {
      await sync.run();
      await store.clear();
      api.history = [];
    });
    await running;
    expect(await ids(), isEmpty);
    await sync.run();
    expect(await ids(), isEmpty);
  });

  test("course-service's list: other modes and attempts without a course are left out; a bad one is refused", () {
    Map<String, Object?> item(String mode, {Object? course = 'DU-A-bn'}) => {
      'attempt_id': 'a1', 'note_code': 'DU_A_2025-26', 'release': 'v1', 'mode': mode, 'course_id': course, //
      'started_at': '2027-01-02T09:00:00Z', 'submitted_at': '2027-01-02T09:40:00Z', 'time_taken_seconds': 2400,
    };
    final page = pastAttempts({
      'items': [item('mock'), item('practice'), item('drill', course: null)],
      'total': 3,
    });
    expect((page.items.single.mode, page.items.single.seconds, page.total), ('mock', 2400, 3));
    expect(
      () => pastAttempts({
        'items': [
          {...item('mock'), 'started_at': 'now'},
        ],
        'total': 1,
      }),
      throwsFormatException,
    );
    expect(() => pastAttempts(const {'items': <Object?>[]}), throwsFormatException);
  });
}
