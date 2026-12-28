// F041: a subject drill saved answer by answer, closed into one attempt per set and queued for course-service
// (FR-6.1, FR-4.7, API_Design §3, D-039).
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/auth/session.dart';
import 'package:studyroom_course/core/auth/token_store.dart';
import 'package:studyroom_course/core/content/rules_asset.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/db/exam_store.dart';
import 'package:studyroom_course/domain/grading.dart';
import 'package:studyroom_course/features/course_home/data/stored_activity.dart';
import 'package:studyroom_course/features/exam/domain/exam_paper.dart';
import 'package:studyroom_course/features/practice/data/drill_controller.dart';
import 'package:studyroom_course/features/result/data/attempt_sync.dart';

import '../../helpers/auth_fakes.dart';
import '../../helpers/exam_fakes.dart';
import '../../helpers/papers_fakes.dart';
import '../../helpers/sync_fakes.dart';

class _FixedSession extends SessionController {
  _FixedSession(this._session);

  final Session _session;

  @override
  Future<Session> build() async => _session;
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final rules = GradingRules.fromJson(
    jsonDecode(File('assets/grading/rules.json').readAsStringSync()) as Map<String, Object?>,
  );
  final t0 = DateTime.utc(2026, 12, 23, 9);
  late DateTime now;
  late FakeCourseApi api;

  // Two papers: physics p1-p4 (A) in P, physics r1-r3 (B) in R; R's r3 held.
  final pText = paperText(
    noteCode: 'P_2025-26',
    questions: [for (var i = 1; i <= 4; i++) ('p$i', 'physics', 'A', false, false)],
    explanations: const {'p1': 'Because A.'},
  );
  final rText = paperText(
    noteCode: 'R_2024-25',
    questions: [for (var i = 1; i <= 3; i++) ('r$i', 'physics', 'B', i == 3, false)],
  );
  final papers = [ExamPaper.parse(pText), ExamPaper.parse(rText)];
  final texts = {'P_2025-26': pText, 'R_2024-25': rText};

  setUp(() {
    now = t0;
    api = FakeCourseApi()..onSubmit = (_) async => throw const CourseApiUnavailable('attempts');
  });

  (ProviderContainer, AppDatabase) app({bool demo = false, AppDatabase? database}) {
    final db = database ?? AppDatabase(NativeDatabase.memory());
    final c = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        gradingRulesProvider.overrideWith((ref) async => rules),
        sessionProvider.overrideWith(() => _FixedSession(demo ? const GuestSession() : const SignedIn(user: testUser))),
        tokenStoreProvider.overrideWithValue(MemoryTokenStore('token-a')),
        uidStoreProvider.overrideWithValue(MemoryTokenStore(testUid)),
        courseApiProvider.overrideWithValue(api),
        syncClockProvider.overrideWithValue(() => now),
        drillClockProvider.overrideWithValue(() => now),
        drillRandomProvider.overrideWithValue(() => Random(41)),
      ],
    );
    addTearDown(() async {
      c.dispose();
      if (database == null) await db.close();
    });
    return (c, db);
  }

  DrillController drill(ProviderContainer c) => c.read(drillControllerProvider.notifier);
  DrillState state(ProviderContainer c) => c.read(drillControllerProvider)!;

  Future<void> start(ProviderContainer c, {int count = 10}) async {
    await c.read(sessionProvider.future);
    await drill(c).start(courseId: 'DU-A-bn', subject: 'physics', count: count, papers: papers, texts: texts);
  }

  /// Answers every question shown: right on [right] ids, wrong otherwise, skipping [skip] ids.
  Future<void> answerAll(ProviderContainer c, {Set<String> right = const {}, Set<String> skip = const {}}) async {
    while (!state(c).finished) {
      final q = state(c).current.question;
      now = now.add(const Duration(minutes: 1));
      await drill(c).answer(skip.contains(q.id) ? null : (right.contains(q.id) ? q.answer : 'D'));
      await drill(c).next();
    }
  }

  Future<List<StoredExam>> sessions(AppDatabase db) => db.select(db.examSessions).get();

  test('starts with the pool in order: one open drill session per set, untimed, owned by the student', () async {
    final (c, db) = app();
    await start(c);
    final s = state(c);
    expect(s.questions, hasLength(6)); // p1-p4, r1-r2 (r3 held)
    expect(s.questions.every((q) => !q.question.held), isTrue);
    final rows = await sessions(db);
    expect(rows, hasLength(2));
    for (final row in rows) {
      expect(row.mode, 'drill');
      expect(row.status, ExamStatus.drilling.name);
      expect(row.ownerUid, testUid);
      expect(row.demo, isFalse);
      expect(row.bundle, texts[row.noteCode]); // the paper exactly as drawn
      expect(s.sessions[row.noteCode], row.attemptId);
    }
    expect(await ExamStore(db).running(), isNull); // never blocks a mock
  });

  test('an answer is saved before the outcome shows; a question is answered once', () async {
    final (c, db) = app();
    await start(c);
    final q = state(c).current;
    await drill(c).answer(q.question.answer);
    final saved = await ExamStore(db).answers(state(c).sessions[q.noteCode]!);
    expect([for (final a in saved) (a.questionId, a.choice)], [(q.question.id, q.question.answer)]);
    expect(state(c).outcomes[0], Outcome.right);
    await drill(c).answer('D'); // already answered: nothing changes
    expect(state(c).answers[0], q.question.answer);
    expect((await ExamStore(db).answers(state(c).sessions[q.noteCode]!)).single.choice, q.question.answer);
  });

  test('ending closes one attempt per set at its last answer and queues a drill body for each', () async {
    final (c, db) = app();
    await start(c);
    await answerAll(c, right: {'p1', 'p2', 'r1'}, skip: {'p4'});
    final s = state(c);
    expect((s.right, s.wrong, s.skipped), (3, 2, 1));
    final rows = await sessions(db);
    expect(rows.every((r) => r.status != ExamStatus.drilling.name), isTrue);
    final queued = await db.select(db.syncQueue).get();
    expect(queued, hasLength(2));
    for (final q in queued) {
      final body = jsonDecode(q.payload) as Map<String, Object?>;
      final row = rows.firstWhere((r) => r.attemptId == q.attemptId);
      expect(body['mode'], 'drill');
      expect(body['attempt_id'], row.attemptId);
      expect(body['note_code'], row.noteCode);
      expect(body['flags'], isEmpty);
      expect(body.containsKey('client_result'), isFalse); // accuracy only
      final answers = body['answers']! as Map<String, Object?>;
      final last = (await ExamStore(db).answers(row.attemptId))
          .map((a) => a.updatedAt)
          .reduce((a, b) => a.isAfter(b) ? a : b);
      expect(row.submittedAt!.toUtc(), last.toUtc()); // time left open after the last answer isn't counted
      expect(DateTime.parse(body['submitted_at']! as String), last.toUtc());
      if (row.noteCode == 'P_2025-26') {
        expect(answers, {'p1': 'A', 'p2': 'A', 'p3': 'D', 'p4': null}); // a skip is sent as null
      } else {
        expect(answers, {'r1': 'B', 'r2': 'D'});
      }
    }
  });

  test('a set with nothing answered leaves no attempt', () async {
    final (c, db) = app();
    await start(c, count: 2); // the two never-answered first: from one set or both
    await answerAll(c);
    final kept = {for (final q in state(c).questions) q.noteCode};
    expect({for (final r in await sessions(db)) r.noteCode}, kept);
    final (c2, db2) = app();
    await start(c2);
    final first = state(c2).current;
    await drill(c2).answer(first.question.answer);
    await drill(c2).end(); // ended early: only the set answered in
    expect([for (final r in await sessions(db2)) r.noteCode], [first.noteCode]);
  });

  test('the demo is never queued', () async {
    final (c, db) = app(demo: true);
    await start(c);
    await answerAll(c);
    expect(await db.select(db.syncQueue).get(), isEmpty);
    expect((await sessions(db)).every((r) => r.demo && r.ownerUid == null), isTrue);
  });

  test('the next drill asks the never answered first, then the wrong, then the right', () async {
    final (c, db) = app();
    await start(c, count: 3);
    final firstIds = [for (final q in state(c).questions) q.question.id];
    await answerAll(c, right: {firstIds.first}); // one right, two wrong
    drill(c).clear();
    await start(c, count: 10);
    final ids = [for (final q in state(c).questions) q.question.id];
    final never = {'p1', 'p2', 'p3', 'p4', 'r1', 'r2'}.difference(firstIds.toSet());
    expect(ids.sublist(0, 3).toSet(), never);
    expect(ids.sublist(3, 5).toSet(), firstIds.sublist(1).toSet());
    expect(ids.last, firstIds.first);
  });

  test('a mock answered right counts too', () async {
    final (c, db) = app();
    await seedSubmittedExam(
      db,
      attemptId: 'm1',
      noteCode: 'P_2025-26',
      startedAt: t0.subtract(const Duration(days: 1)),
      answers: const {'p1': 'A', 'p2': 'D'},
      result: resultText(),
      bundle: pText,
      courseId: 'DU-A-bn',
    );
    await start(c);
    final ids = [for (final q in state(c).questions) q.question.id];
    expect(ids.sublist(4), ['p2', 'p1']); // wrong, then right, after the 4 never answered
  });

  test('a drill left open by a closed app is closed with what was answered, at the next drill', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final (c, _) = app(database: db);
    await start(c);
    final q = state(c).current;
    now = now.add(const Duration(minutes: 3));
    await drill(c).answer(q.question.answer);
    c.dispose(); // the app is killed
    now = now.add(const Duration(days: 2));
    final (c2, _) = app(database: db);
    await c2.read(sessionProvider.future);
    await drill(c2).closeLeftovers();
    final rows = await sessions(db);
    expect(rows, hasLength(1)); // the untouched set's session is removed
    expect(rows.single.status, isNot(ExamStatus.drilling.name));
    expect(rows.single.submittedAt!.toUtc(), t0.add(const Duration(minutes: 3))); // the last answer, not days later
    expect(await db.select(db.syncQueue).get(), hasLength(1));
  });

  test('a clock set back mid-drill adds no time and never puts an attempt before its start', () async {
    final (c, db) = app();
    await start(c, count: 3);
    now = t0.add(const Duration(minutes: 5));
    await drill(c).answer('D');
    await drill(c).next();
    now = t0.subtract(const Duration(hours: 1)); // set back
    await drill(c).answer('D');
    await drill(c).next();
    now = t0.add(const Duration(minutes: 7));
    await drill(c).answer('D');
    await drill(c).next();
    final rows = await sessions(db);
    final taken = rows.fold(Duration.zero, (sum, r) => sum + r.submittedAt!.difference(r.startedAt));
    expect(taken, const Duration(minutes: 7)); // 5 + 0 + 2
    for (final r in rows) {
      expect(r.submittedAt!.isBefore(r.startedAt), isFalse);
      expect(r.startedAt.isBefore(t0), isFalse);
    }
  });

  test('a drill left open by a closed app is closed when the next drill starts', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final (c, _) = app(database: db);
    await start(c);
    final first = state(c).sessions.values.toSet();
    now = now.add(const Duration(minutes: 1));
    await drill(c).answer(state(c).current.question.answer);
    c.dispose();
    final (c2, _) = app(database: db);
    await start(c2);
    final open = {for (final r in await ExamStore(db).openDrills()) r.attemptId};
    expect(open.intersection(first), isEmpty);
    expect(open, state(c2).sessions.values.toSet());
    expect(await db.select(db.syncQueue).get(), hasLength(1)); // the old drill's answered set
  });

  test("course-service's drill result (no mark) is stored: the attempt leaves the queue", () async {
    api.onSubmit = (payload) async {
      final body = jsonDecode(payload) as Map<String, Object?>;
      return jsonEncode({
        'attempt_id': body['attempt_id'],
        'note_code': body['note_code'],
        'release': body['release'],
        'mode': 'drill',
        'started_at': body['started_at'],
        'submitted_at': body['submitted_at'],
        'time_taken_seconds': 60,
        'mark': null,
        'percent': null,
        'scored_total': 1,
        'counts': {'right': 1, 'wrong': 0, 'blank': 0, 'bonus': 0, 'held': 0},
        'by_subject': {
          'physics': {'mark': null, 'percent': null, 'right': 1, 'wrong': 0, 'blank': 0},
        },
        'grade_matches_client': null,
      });
    };
    final (c, db) = app();
    await start(c, count: 1);
    await answerAll(c, right: {state(c).current.question.id});
    await c.read(attemptSyncProvider).run();
    expect(await db.select(db.syncQueue).get(), isEmpty);
    expect((await sessions(db)).single.status, ExamStatus.synced.name);
  });

  test('a wipe while an answer is being saved never brings the drill back', () async {
    final (c, db) = app();
    await start(c);
    final pending = drill(c).answer(state(c).current.question.answer);
    await c.read(examStoreProvider).clear();
    try {
      await pending;
    } on ExamNotRunning {
      // the session was already gone: nothing saved
    }
    expect(c.read(drillControllerProvider), isNull);
    expect(await sessions(db), isEmpty);
  });

  test('a sign-out wipe drops the drill in progress', () async {
    final (c, db) = app();
    await start(c);
    await c.read(examStoreProvider).clear();
    expect(c.read(drillControllerProvider), isNull);
  });

  group('Course home counts drills (any mode, as course-service)', () {
    StoredActivity activity(AppDatabase db) => StoredActivity(
      store: ExamStore(db),
      rules: () async => rules,
      demo: false,
      now: () => now,
      currentBundle: (noteCode, release) async => texts[noteCode],
    );
    final sets = [
      testSet('P_2025-26', '2025-26', questions: 4, held: 0, release: 'v1-test'),
      testSet('R_2024-25', '2024-25', questions: 3, held: 1, release: 'v1-test'),
    ];

    test('coverage: questions answered right in a drill; minutes: drill time, at most 180 per session', () async {
      final (c, db) = app();
      await start(c, count: 10);
      await answerAll(c, right: {'p1', 'r1', 'r2'}); // 6 answers, 1 minute apart
      final read = await activity(db).read('DU-A-bn', sets);
      expect(read.coveragePercent.toString(), '50'); // 3 of the 6 scorable questions
      expect(read.mocks, isEmpty); // a drill is not a mock
      expect([for (final s in read.subjects) (s.subject, s.right, s.wrong)], [('physics', 3, 3)]); // F042
      expect(read.minutesLast7Days, 6); // the drill's 6 minutes, split between its two sets, never counted twice
      final rows = await sessions(db);
      final taken = rows.fold(Duration.zero, (sum, r) => sum + r.submittedAt!.difference(r.startedAt));
      expect(taken, const Duration(minutes: 6));
      for (final r in rows) {
        expect(r.startedAt.isBefore(t0), isFalse); // never before the drill started
      }
    });

    test('a drill session open for hours counts 180 minutes', () async {
      final (c, db) = app();
      await start(c, count: 1);
      now = now.add(const Duration(hours: 5));
      await answerAll(c);
      final read = await activity(db).read('DU-A-bn', sets);
      expect(read.minutesLast7Days, 180);
    });
  });

  test(
    'five options (F105): E is saved and right on a five-option question; E on a four-option one is refused',
    () async {
      final fiveData = jsonDecode(
        paperText(noteCode: 'F_2025-26', questions: [('f1', 'physics', 'E', false, false)]),
      ) as Map<String, Object?>;
      final f1 = (fiveData['questions']! as List).first as Map<String, Object?>;
      final options = f1['options']! as Map<String, Object?>;
      options['E'] = options['A'];
      final fiveText = jsonEncode(fiveData);
      final (c, db) = app();
      await c.read(sessionProvider.future);
      await drill(c).start(
        courseId: 'DU-A-bn',
        subject: 'physics',
        count: 10,
        papers: [ExamPaper.parse(fiveText), ...papers],
        texts: {'F_2025-26': fiveText, ...texts},
      );
      while (state(c).current.question.options.length != 5) {
        final four = state(c).current.question;
        await expectLater(drill(c).answer('E'), throwsArgumentError, reason: four.id); // not an option of this one
        await drill(c).answer(null);
        await drill(c).next();
      }
      final q = state(c).current;
      await drill(c).answer('E');
      expect(state(c).outcomes[state(c).index], Outcome.right);
      final saved = await ExamStore(db).answers(state(c).sessions[q.noteCode]!);
      expect(
        [
          for (final a in saved)
            if (a.questionId == 'f1') a.choice,
        ],
        ['E'],
      );
    },
  );
}
