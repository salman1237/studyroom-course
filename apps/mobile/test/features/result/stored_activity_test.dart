// F039: what Course home and Past papers read from the mocks stored on the phone (Exam_Engine_Spec §6, D-027).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/db/exam_store.dart';
import 'package:studyroom_course/domain/exact.dart';
import 'package:studyroom_course/domain/grading.dart';
import 'package:studyroom_course/features/course_home/data/stored_activity.dart';
import 'package:studyroom_course/features/papers/data/catalog.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/exam_fakes.dart';

void main() {
  final rules = GradingRules.fromJson(
    jsonDecode(File('assets/grading/rules.json').readAsStringSync()) as Map<String, Object?>,
  );
  final now = DateTime.utc(2026, 12, 23, 12);
  late AppDatabase db;

  /// (note code, release) → the bundle on the phone at that release.
  late Map<(String, String), String> onPhone;
  var rulesFail = false;

  setUp(() {
    db = memoryDatabase();
    onPhone = {};
    rulesFail = false;
  });

  StoredActivity activity({bool demo = false}) => StoredActivity(
    store: ExamStore(db),
    rules: () async => rulesFail ? throw const FormatException('not yet') : rules,
    demo: demo,
    now: () => now,
    currentBundle: (noteCode, release) async => onPhone[(noteCode, release)],
  );

  // paperText(): 5 questions, q4 held, q5 bonus without a key (bonus only, F078): 3 count for coverage.
  SetSummary set(String noteCode, {int bonusOnly = 1}) => SetSummary(
    noteCode: noteCode,
    academicYear: '2025-26',
    yearLabel: const Label(en: '2025–26', bn: '২০২৫–২৬'),
    setLabel: null,
    language: 'en',
    release: 'v1-test',
    questionCount: 5,
    heldCount: 1,
    bonusCount: 1,
    durationMin: 45,
    negativeMarking: '0.25',
    twinNoteCode: null,
    bonusOnlyCount: bonusOnly,
  );

  Future<void> mock(
    String id, {
    required DateTime startedAt,
    String noteCode = 'TEST_2025-26',
    String? percent = '50.0',
    String source = 'local',
    bool demo = false,
    bool timeUp = false,
    int minutes = 20,
    Map<String, String> answers = const {},
    String courseId = 'DU-A-bn',
    String release = 'v1-test',
  }) => seedSubmittedExam(
    db,
    release: release,
    attemptId: id,
    startedAt: startedAt,
    noteCode: noteCode,
    courseId: courseId,
    result: percent == null ? null : resultText(percent: percent),
    source: source,
    demo: demo,
    timeUp: timeUp,
    minutes: minutes,
    answers: answers,
  );

  test('subjects (F042): right and wrong per subject over every mock, by the paper it ran; blank and held are no '
      'answer', () async {
    // paperText(): q1 A, q2 B physics; q3 C, q4 D held chemistry; q5 math bonus without a key: bonus only, no answer (F078).
    await mock(
      'a1',
      startedAt: now.subtract(const Duration(days: 2)),
      answers: const {'q1': 'A', 'q2': 'C', 'q3': 'C', 'q4': 'D', 'q5': 'A'},
    );
    await mock('a2', startedAt: now.subtract(const Duration(days: 1)), answers: const {'q1': 'B'}); // q2-q5 blank
    await mock(
      'ungraded',
      startedAt: now.subtract(const Duration(hours: 5)),
      percent: null,
      answers: const {'q3': 'C'},
    );
    final read = await activity().read('DU-A-bn', [set('TEST_2025-26')]);
    expect(
      [for (final s in read.subjects) (s.subject, s.right, s.wrong)],
      [('chemistry', 2, 0), ('physics', 1, 2)], // held q4 and bonus-only q5 are not answers; sorted by id
    );
  });

  test('subjects: a demo mock never counts for the student, nor another course\'s', () async {
    await mock('demo', startedAt: now.subtract(const Duration(days: 1)), demo: true, answers: const {'q1': 'A'});
    await mock(
      'other',
      startedAt: now.subtract(const Duration(days: 1)),
      courseId: 'DU-B-bn',
      answers: const {'q1': 'A'},
    );
    expect((await activity().read('DU-A-bn', [set('TEST_2025-26')])).subjects, isEmpty);
    final demo = await activity(demo: true).read('DU-A-bn', [set('TEST_2025-26')]);
    expect([for (final s in demo.subjects) (s.subject, s.right)], [('physics', 1)]);
  });

  test('mocks: each with its stored percent (the server\'s once it is in); none without a result yet', () async {
    await mock('a1', startedAt: now.subtract(const Duration(days: 3)), percent: '40.0');
    await mock('a2', startedAt: now.subtract(const Duration(days: 2)), percent: '61.5', source: 'server');
    await mock('a3', startedAt: now.subtract(const Duration(days: 1)), percent: null); // ungraded
    final read = await activity().read('DU-A-bn', [set('TEST_2025-26')]);
    expect(
      [for (final m in read.mocks) (m.attemptId, m.percent)],
      [('a1', Exact.tryParse('40.0')), ('a2', Exact.tryParse('61.5'))],
    );
  });

  test('answered by attempt (F097): each mock and drill with its answers and when it was handed in; together they '
      'are the subjects\' answers', () async {
    // a1: q1 right, q2 wrong, q3 right (q4 held, q5 bonus only: no answers) = 3; a2: q1 wrong (the rest blank) = 1
    await mock(
      'a1',
      startedAt: now.subtract(const Duration(days: 2)),
      answers: const {'q1': 'A', 'q2': 'C', 'q3': 'C', 'q4': 'D', 'q5': 'A'},
    );
    await mock('a2', startedAt: now.subtract(const Duration(days: 1)), answers: const {'q1': 'B'});
    // handed in, no result stored yet: its answers still count (q3 right) = 1
    await mock('u1', startedAt: now.subtract(const Duration(hours: 5)), percent: null, answers: const {'q3': 'C'});
    // a drill: q2 right, q3 skipped (no answer)
    final store = ExamStore(db);
    final drillStart = now.subtract(const Duration(hours: 2));
    await store.createDrill([
      ExamSessionsCompanion.insert(
        attemptId: 'd1',
        courseId: 'DU-A-bn',
        noteCode: 'TEST_2025-26',
        release: 'v1-test',
        mode: 'drill',
        demo: false,
        startedAt: drillStart,
        endAt: drillStart.add(const Duration(hours: 3)),
        seenMs: 0,
        status: ExamStatus.drilling.name,
        bundle: paperText(noteCode: 'TEST_2025-26'),
      ),
    ]);
    await store.saveDrillAnswer(
      attemptId: 'd1',
      questionId: 'q2',
      choice: 'B',
      at: drillStart.add(const Duration(minutes: 1)),
    );
    await store.saveDrillAnswer(
      attemptId: 'd1',
      questionId: 'q3',
      choice: null,
      at: drillStart.add(const Duration(minutes: 2)),
    );
    await store.closeDrill(['d1'], payload: null);
    final read = await activity().read('DU-A-bn', [set('TEST_2025-26')]);
    final byAt = {for (final b in read.answeredBy) b.at.toUtc(): b.count};
    expect(read.answeredBy, hasLength(4));
    expect(byAt[now.subtract(const Duration(hours: 5)).add(const Duration(minutes: 20))], 1);
    expect(byAt[now.subtract(const Duration(days: 2)).add(const Duration(minutes: 20))], 3);
    expect(byAt[now.subtract(const Duration(days: 1)).add(const Duration(minutes: 20))], 1);
    expect(read.drillsSubmittedAt, hasLength(1));
    expect(byAt[read.drillsSubmittedAt.single.toUtc()], 1);
    expect(read.answeredBy.fold(0, (sum, b) => sum + b.count), read.answered); // 6: the chart agrees with the tile
    expect(read.answered, 6);
  });

  test('handed-in times (F092): every submitted mock, a result stored or not; drills too', () async {
    await mock('a1', startedAt: now.subtract(const Duration(days: 2)), percent: '40.0');
    await mock('a2', startedAt: now.subtract(const Duration(days: 1)), percent: null); // handed in, no result yet
    final read = await activity().read('DU-A-bn', [set('TEST_2025-26')]);
    expect(read.mocks.map((m) => m.attemptId), ['a1']);
    expect(read.mocksSubmittedAt, hasLength(2));
    expect(read.drillsSubmittedAt, isEmpty);
  });

  test("demo mocks in the demo, the student's otherwise; another course's never", () async {
    await mock('mine', startedAt: now.subtract(const Duration(days: 1)));
    await mock('demo', startedAt: now.subtract(const Duration(days: 1)), demo: true);
    await mock('other', startedAt: now.subtract(const Duration(days: 1)), courseId: 'DU-B-bn');
    expect((await activity().read('DU-A-bn', [])).mocks.map((m) => m.attemptId), ['mine']);
    expect((await activity(demo: true).read('DU-A-bn', [])).mocks.map((m) => m.attemptId), ['demo']);
  });

  test('minutes: time taken in mocks submitted in the last 7 days, a mock at most its duration', () async {
    await mock('old', startedAt: now.subtract(const Duration(days: 8)), minutes: 30); // outside the window
    await mock('a', startedAt: now.subtract(const Duration(days: 1)), minutes: 20);
    await mock('b', startedAt: now.subtract(const Duration(hours: 2)), timeUp: true); // the whole 45 minutes
    expect((await activity().read('DU-A-bn', [])).minutesLast7Days, 65);
  });

  test("coverage: questions answered right at least once, over the course's non-held questions, 1 decimal", () async {
    final day = now.subtract(const Duration(days: 1));
    await mock('a', startedAt: day, answers: {'q1': 'A', 'q2': 'C'}); // q1 right, q2 wrong
    await mock(
      'b',
      startedAt: day.add(const Duration(hours: 1)),
      answers: {'q1': 'A', 'q3': 'C', 'q4': 'D'},
    ); // q4 held
    await mock('c', startedAt: day, noteCode: 'TEST_2024-25', answers: {'q2': 'B'}); // another set: its own q2
    final sets = [set('TEST_2025-26'), set('TEST_2024-25'), set('TEST_2023-24')];
    // right: (25-26, q1), (25-26, q3), (24-25, q2) = 3 of 9 scorable (each set: 5, minus held q4 and bonus-only q5)
    expect((await activity().read('DU-A-bn', sets)).coveragePercent, Exact.tryParse('33.3'));
    expect((await activity().read('DU-A-bn', [set('TEST_2025-26')])).coveragePercent, Exact.tryParse('66.7'));
    expect((await activity().read('DU-A-bn', [])).coveragePercent, Exact.zero);
  });

  test('coverage leaves out bonus questions without an answer key (Q-14, F078), as course-service', () async {
    await mock('a', startedAt: now.subtract(const Duration(days: 1)), answers: {'q1': 'A'});
    // 1 of 3 = 33.3; an older stored listing without the count leaves 4 scorable: 1 of 4 = 25.0
    expect((await activity().read('DU-A-bn', [set('TEST_2025-26')])).coveragePercent, Exact.tryParse('33.3'));
    expect(
      (await activity().read('DU-A-bn', [set('TEST_2025-26', bonusOnly: 0)])).coveragePercent,
      Exact.tryParse('25.0'),
    );
  });

  test('coverage rounds half up to 1 decimal, as course-service', () async {
    await mock('a', startedAt: now.subtract(const Duration(days: 1)), answers: {'q1': 'A'});
    final sets = [set('TEST_2025-26'), set('X1'), set('X2')]; // 1 of 9 = 11.111…
    expect((await activity().read('DU-A-bn', sets)).coveragePercent, Exact.tryParse('11.1'));
    final eight = [set('TEST_2025-26', bonusOnly: 0), set('X1', bonusOnly: 0), set('X2', bonusOnly: 0)]; // 1 of 12
    expect((await activity().read('DU-A-bn', eight)).coveragePercent, Exact.tryParse('8.3'));
  });

  test(
    "coverage counts only what the set's current release scores: one held since an older mock doesn't count",
    () async {
      final day = now.subtract(const Duration(days: 1));
      await mock('old', startedAt: day, release: 'v0-old', answers: {'q1': 'A', 'q2': 'B'}); // both right on v0
      // The current release (v1-test) holds q1 (a correction); its bundle is on the phone.
      onPhone[('TEST_2025-26', 'v1-test')] = paperText(
        questions: const [
          ('q1', 'physics', 'A', true, false),
          ('q2', 'physics', 'B', false, false),
          ('q3', 'chemistry', 'C', false, false),
          ('q4', 'chemistry', 'D', true, false),
          ('q5', 'math', null, false, true),
        ],
      );
      final sets = [set('TEST_2025-26')]; // 3 scorable (as the listing says)
      expect((await activity().read('DU-A-bn', sets)).coveragePercent, Exact.tryParse('33.3')); // q2 only
      // Without the current bundle on the phone, the older release's are counted (D-037, until F043)…
      final saved = onPhone.remove(('TEST_2025-26', 'v1-test'))!;
      final reader = activity();
      expect((await reader.read('DU-A-bn', sets)).coveragePercent, Exact.tryParse('66.7'));
      // …until it is downloaded: the same reader looks again.
      onPhone[('TEST_2025-26', 'v1-test')] = saved;
      expect((await reader.read('DU-A-bn', sets)).coveragePercent, Exact.tryParse('33.3'));
    },
  );

  test('coverage: a question the current release made bonus only no longer counts, as course-service (F078)', () async {
    final day = now.subtract(const Duration(days: 1));
    await mock('old', startedAt: day, release: 'v0-old', answers: {'q1': 'A', 'q2': 'B'}); // both right on v0
    // A correction (v1-test) makes q2 a bonus question without a key; its bundle is on the phone.
    onPhone[('TEST_2025-26', 'v1-test')] = paperText(
      questions: const [
        ('q1', 'physics', 'A', false, false),
        ('q2', 'physics', null, false, true),
        ('q3', 'chemistry', 'C', false, false),
        ('q4', 'chemistry', 'D', true, false),
        ('q5', 'math', null, false, true),
      ],
    );
    final sets = [set('TEST_2025-26', bonusOnly: 2)]; // 5 - held q4 - bonus-only q2, q5 = 2 scorable
    expect((await activity().read('DU-A-bn', sets)).coveragePercent, Exact.tryParse('50.0')); // q1 only, not q2
  });

  test('rules not readable yet: nothing counted this time, and counted at the next read (not cached)', () async {
    await mock('a', startedAt: now.subtract(const Duration(days: 1)), answers: {'q1': 'A'});
    final reader = activity();
    rulesFail = true;
    expect((await reader.read('DU-A-bn', [set('TEST_2025-26')])).coveragePercent, Exact.zero);
    rulesFail = false;
    expect((await reader.read('DU-A-bn', [set('TEST_2025-26')])).coveragePercent, Exact.tryParse('33.3')); // 1 of 3
  });
}
