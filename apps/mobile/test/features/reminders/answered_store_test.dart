// F059: what the streak reads from the exam store: when each question with a choice was answered (mocks and drills,
// the demo's apart), and an event after every answer saved and every wipe.
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/db/exam_store.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/exam_fakes.dart';

void main() {
  late AppDatabase db;
  late ExamStore store;
  var events = 0;
  final t = DateTime.utc(2026, 12, 25, 9);

  setUp(() {
    db = memoryDatabase();
    store = ExamStore(db);
    events = 0;
    final sub = store.answered.listen((_) => events++);
    addTearDown(sub.cancel);
  });

  ExamSessionsCompanion session(String id, {required String status, bool demo = false}) => ExamSessionsCompanion.insert(
    attemptId: id,
    courseId: 'DU-A-bn',
    noteCode: 'DU_A_2025-26',
    release: 'v1-test',
    mode: status == 'drilling' ? 'drill' : 'mock',
    demo: demo,
    ownerUid: const Value(null),
    startedAt: t,
    endAt: t.add(const Duration(minutes: 45)),
    seenMs: 0,
    status: status,
    bundle: paperText(),
  );

  test('a mock answer and a drill answer each fire the event and are listed; a skip is not', () async {
    await store.create(session('m1', status: 'running'));
    await store.saveAnswer(
      attemptId: 'm1',
      questionId: 'q1',
      choice: 'A',
      flagged: false,
      at: t,
      seen: Duration.zero,
      boot: null,
    );
    expect(events, 1);
    await store.createDrill([session('d1', status: 'drilling')]);
    await store.saveDrillAnswer(attemptId: 'd1', questionId: 'q2', choice: 'B', at: t.add(const Duration(hours: 1)));
    expect(events, 2);
    await store.saveDrillAnswer(attemptId: 'd1', questionId: 'q3', choice: null, at: t.add(const Duration(hours: 2)));
    expect(events, 3);
    expect([
      for (final a in await store.answeredAt(demo: false)) a.toUtc(),
    ], unorderedEquals([t, t.add(const Duration(hours: 1))]));
    expect(await store.answeredAt(demo: true), isEmpty);
  });

  test('a wipe fires it too (the streak reads none)', () async {
    await store.clear();
    expect(events, 1);
  });

  test("a sign-in that removes another student's exams fires it too", () async {
    await store.create(session('m1', status: 'running'));
    await store.keepOnlyOwner('uid-2');
    expect(events, 1);
  });

  test('an answer committed as the store is disposed is still reported saved (Rule E)', () async {
    await store.create(session('m1', status: 'running'));
    final saving = store.saveAnswer(
      attemptId: 'm1',
      questionId: 'q1',
      choice: 'A',
      flagged: false,
      at: t,
      seen: Duration.zero,
      boot: null,
    );
    store.dispose();
    await expectLater(saving, completes);
    final drill = ExamStore(db);
    await drill.createDrill([session('d1', status: 'drilling')]);
    final saved = drill.saveDrillAnswer(attemptId: 'd1', questionId: 'q2', choice: 'B', at: t);
    drill.dispose();
    await expectLater(saved, completes);
    expect(await drill.answeredAt(demo: false), hasLength(2));
  });
}
