// F037: the exam controller (FR-4.4, FR-4.5, NFR-R2, Exam_Engine_Spec §3-4).
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/db/exam_store.dart';
import 'package:studyroom_course/domain/grading.dart';
import 'package:studyroom_course/core/content/rules_asset.dart';
import 'package:studyroom_course/features/exam/data/exam_controller.dart';
import 'package:studyroom_course/features/exam/domain/exam_paper.dart';

import '../../helpers/exam_fakes.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final rules = GradingRules.fromJson(
    jsonDecode(File('assets/grading/rules.json').readAsStringSync()) as Map<String, Object?>,
  );
  final t0 = DateTime.utc(2026, 12, 23, 9);
  late Directory dir;
  late File file;
  late FakeExamClock clock;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('studyroom_exam');
    file = File('${dir.path}/studyroom.sqlite');
    clock = FakeExamClock(t0);
  });
  tearDown(() => dir.delete(recursive: true));

  /// The app on this phone: the database file on disk, the fake clocks, no real ticks unless [tick] is given.
  /// Closing it is the app being killed; calling it again is the app reopened.
  Future<(ProviderContainer, AppDatabase)> launch({
    Duration tick = const Duration(days: 1),
    GradingRules? withRules,
    bool brokenRules = false,
    ExamStore Function(AppDatabase db)? store,
  }) async {
    final db = AppDatabase(NativeDatabase(file));
    final c = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        examClockProvider.overrideWithValue(clock),
        examTickProvider.overrideWithValue(tick),
        gradingRulesProvider.overrideWith(
          (ref) async => brokenRules ? throw const FormatException('broken') : withRules ?? rules,
        ),
        if (store != null) examStoreProvider.overrideWithValue(store(db)),
      ],
    );
    addTearDown(() async {
      c.dispose();
      await db.close();
    });
    return (c, db);
  }

  Future<void> kill(ProviderContainer c, AppDatabase db) async {
    c.dispose();
    await db.close();
  }

  ExamController controller(ProviderContainer c) => c.read(examControllerProvider.notifier);
  Future<ExamState?> exam(ProviderContainer c) => c.read(examControllerProvider.future);

  Future<String> startPaper(ProviderContainer c, {String? text, bool demo = false}) async {
    await exam(c);
    return controller(c).start(text ?? paperText(), courseId: 'DU-A-en', demo: demo);
  }

  group('starting', () {
    test('a fresh phone has no running exam', () async {
      final (c, _) = await launch();
      expect(await exam(c), isNull);
    });

    test('started_at, end_at and the paper are saved, then the exam shows question 1', () async {
      final (c, db) = await launch();
      final text = paperText(durationMin: 45);
      final id = await startPaper(c, text: text, demo: true);
      final row = (await ExamStore(db).exam(id))!;
      expect(row.status, 'running');
      expect((row.startedAt.toUtc(), row.endAt.toUtc()), (t0, t0.add(const Duration(minutes: 45))));
      expect(
        (row.noteCode, row.release, row.mode, row.courseId, row.demo),
        ('TEST_2025-26', 'v1-test', 'mock', 'DU-A-en', true),
      );
      expect(row.bundle, text, reason: 'the paper of its own release, whatever later replaces the set');
      final s = (await exam(c))!;
      expect(
        (s.attemptId, s.startedAt, s.endAt, s.remaining),
        (id, t0, row.endAt.toUtc(), const Duration(minutes: 45)),
      );
      expect(s.paper.questions.first.id, 'q1');
      expect(s.answers, isEmpty);
      expect(s.flags, isEmpty);
      expect(s.submitted, isFalse);
    });

    test('nothing is shown when the save fails: a second exam while one runs is refused', () async {
      final (c, db) = await launch();
      final first = await startPaper(c);
      await expectLater(
        controller(c).start(paperText(), courseId: 'DU-A-en', demo: false),
        throwsA(isA<ExamAlreadyRunning>()),
      );
      expect((await exam(c))!.attemptId, first);
      expect(await db.select(db.examSessions).get(), hasLength(1));
    });

    test('the database itself keeps one running exam (a second controller cannot add one)', () async {
      final (c, db) = await launch();
      await startPaper(c);
      final store = ExamStore(db);
      await expectLater(
        store.create(
          ExamSessionsCompanion.insert(
            attemptId: 'other',
            courseId: 'x',
            noteCode: 'x',
            release: 'x',
            mode: 'mock',
            demo: false,
            startedAt: t0,
            endAt: t0,
            seenMs: 0,
            status: 'running',
            bundle: '{}',
          ),
        ),
        throwsA(isA<ExamAlreadyRunning>()),
      );
      // Even past the check (a raw insert), the partial unique index refuses a second running row.
      await expectLater(
        db.customStatement(
          "INSERT INTO exam_sessions (attempt_id, course_id, note_code, release, mode, demo, started_at, end_at, "
          "seen_ms, status, bundle) VALUES ('raw', 'x', 'x', 'x', 'mock', 0, 0, 0, 0, 'running', '{}')",
        ),
        throwsA(isA<SqliteException>()),
      );
    });

    test('a paper that cannot be graded is refused before anything is saved', () async {
      final (c, db) = await launch();
      final noKey = paperText(questions: [('q1', 'physics', null, false, false)]); // scorable without an answer
      await expectLater(startPaper(c, text: noKey), throwsA(isA<ExamPaperError>()));
      final tooPrecise = paperText(negativeMarking: 0.125); // more places than mark_decimals
      await expectLater(controller(c).start(tooPrecise, courseId: 'x', demo: false), throwsA(isA<ExamPaperError>()));
      expect(await db.select(db.examSessions).get(), isEmpty);
      expect(await exam(c), isNull);
    });

    test('attempt ids are random UUID v4s', () {
      final ids = {for (var i = 0; i < 200; i++) newAttemptId()};
      expect(ids, hasLength(200));
      final v4 = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$');
      expect(ids.every(v4.hasMatch), isTrue);
    });
  });

  group('answering', () {
    test('every tap is saved before the state changes; a tap on the chosen option clears it', () async {
      final (c, db) = await launch();
      final id = await startPaper(c);
      final store = ExamStore(db);
      expect(await controller(c).choose('q1', 'B'), isTrue);
      expect((await store.answers(id)).single.choice, 'B');
      expect((await exam(c))!.answers, {'q1': 'B'});
      await controller(c).choose('q1', 'A'); // another option replaces it
      expect((await store.answers(id)).single.choice, 'A');
      await controller(c).choose('q1', 'A'); // the chosen one again: blank
      expect((await store.answers(id)).single.choice, isNull);
      expect((await exam(c))!.answers, isEmpty);
    });

    test('a flag is independent of the answer', () async {
      final (c, db) = await launch();
      final id = await startPaper(c);
      await controller(c).choose('q2', 'C');
      await controller(c).toggleFlag('q2');
      var row = (await ExamStore(db).answers(id)).single;
      expect((row.choice, row.flagged), ('C', true));
      expect((await exam(c))!.answers, {'q2': 'C'});
      expect((await exam(c))!.flags, {'q2'});
      await controller(c).toggleFlag('q2');
      row = (await ExamStore(db).answers(id)).single;
      expect((row.choice, row.flagged), ('C', false));
      await controller(c).toggleFlag('q3'); // flagged and blank
      expect((await exam(c))!.flags, {'q3'});
      expect((await exam(c))!.answeredCount, 1);
    });

    test('two quick taps on one option (not awaited) choose, then clear, in that order', () async {
      final (c, db) = await launch();
      final id = await startPaper(c);
      final first = controller(c).choose('q1', 'D');
      final second = controller(c).choose('q1', 'D');
      await Future.wait([first, second]);
      expect((await ExamStore(db).answers(id)).single.choice, isNull);
      expect((await exam(c))!.answers, isEmpty);
    });

    test('F094 clear: saved blank; the flag kept; a second clear (two quick taps) leaves it blank', () async {
      final (c, db) = await launch();
      final id = await startPaper(c);
      await controller(c).choose('q1', 'B');
      await controller(c).toggleFlag('q1');
      expect(await controller(c).clear('q1'), isTrue);
      var row = (await ExamStore(db).answers(id)).single;
      expect((row.choice, row.flagged), (null, true));
      expect((await exam(c))!.answers, isEmpty);
      expect((await exam(c))!.flags, {'q1'});
      await controller(c).choose('q2', 'C');
      await Future.wait([controller(c).clear('q2'), controller(c).clear('q2')]); // never chosen again
      row = (await ExamStore(db).answers(id)).firstWhere((a) => a.questionId == 'q2');
      expect(row.choice, isNull);
      expect((await exam(c))!.answers, isEmpty);
      await expectLater(controller(c).clear('nope'), throwsArgumentError);
    });

    test('an unknown question or a choice outside A-D is refused', () async {
      final (c, _) = await launch();
      await startPaper(c);
      expect(() => controller(c).choose('q1', 'E'), throwsArgumentError);
      await expectLater(controller(c).choose('nope', 'A'), throwsArgumentError);
    });

    test('with no running exam a tap changes nothing', () async {
      final (c, _) = await launch();
      await exam(c);
      expect(await controller(c).choose('q1', 'A'), isFalse);
      expect(await controller(c).toggleFlag('q1'), isFalse);
    });
  });

  group('the timer', () {
    test('remaining time comes from the clock; each tick saves the elapsed time', () async {
      final (c, db) = await launch();
      final id = await startPaper(c);
      clock.advance(const Duration(minutes: 10, seconds: 30));
      await controller(c).tick();
      expect((await exam(c))!.remaining, const Duration(minutes: 34, seconds: 30));
      expect((await ExamStore(db).exam(id))!.seenMs, const Duration(minutes: 10, seconds: 30).inMilliseconds);
    });

    test('the wall clock set back while the exam runs gives no time back', () async {
      final (c, _) = await launch();
      await startPaper(c);
      clock.advance(const Duration(minutes: 10));
      await controller(c).tick();
      clock.setWall(t0.subtract(const Duration(hours: 2)));
      await controller(c).tick();
      expect((await exam(c))!.remaining, const Duration(minutes: 35));
    });

    test('at zero the exam submits itself with the saved answers ("Time\'s up")', () async {
      final (c, db) = await launch();
      final id = await startPaper(c);
      await controller(c).choose('q1', 'A');
      clock.advance(const Duration(minutes: 45));
      await controller(c).tick();
      final s = (await exam(c))!;
      expect((s.submitted, s.timeUp, s.remaining), (true, true, Duration.zero));
      expect(s.submittedAt, t0.add(const Duration(minutes: 45)));
      final row = (await ExamStore(db).exam(id))!;
      expect((row.status, row.submittedAt!.toUtc()), ('submitted', t0.add(const Duration(minutes: 45))));
      final result = jsonDecode((await ExamStore(db).result(id))!.resultJson) as Map<String, Object?>;
      expect((result['mark'], result['time_up'], result['time_taken_seconds']), ('2.00', true, 2700));
    });

    test('the ticker runs by itself: time up is submitted without a tap', () async {
      final (c, db) = await launch(tick: const Duration(milliseconds: 5));
      final id = await startPaper(c);
      clock.advance(const Duration(minutes: 46));
      for (var i = 0; i < 100 && !((await exam(c))?.submitted ?? false); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect((await exam(c))!.timeUp, isTrue);
      expect((await ExamStore(db).exam(id))!.status, 'submitted');
    });

    test('a tap after the end time is not saved: the exam submits itself instead', () async {
      final (c, db) = await launch();
      final id = await startPaper(c);
      clock.advance(const Duration(minutes: 45, seconds: 1));
      expect(await controller(c).choose('q1', 'A'), isFalse);
      expect(await ExamStore(db).answers(id), isEmpty);
      expect((await exam(c))!.timeUp, isTrue);
    });
  });

  group('after the app was killed', () {
    test('it reopens the running exam with the same answers, flags and end time', () async {
      var (c, db) = await launch();
      final id = await startPaper(c);
      await controller(c).choose('q1', 'B');
      await controller(c).choose('q3', 'C');
      await controller(c).toggleFlag('q3');
      clock.advance(const Duration(minutes: 12));
      await controller(c).tick();
      final endAt = (await exam(c))!.endAt;
      await kill(c, db);

      clock.advance(const Duration(minutes: 3)); // the app was closed for 3 minutes
      (c, db) = await launch();
      final s = (await exam(c))!;
      expect((s.attemptId, s.endAt, s.startedAt), (id, endAt, t0));
      expect(s.answers, {'q1': 'B', 'q3': 'C'});
      expect(s.flags, {'q3'});
      expect(s.remaining, const Duration(minutes: 30), reason: 'the time away counts');
      expect(s.paper.noteCode, 'TEST_2025-26');
    });

    test('reopened with the clock set back: no extra time, the saved elapsed time stands', () async {
      var (c, db) = await launch();
      await startPaper(c);
      clock.advance(const Duration(minutes: 12));
      await controller(c).tick();
      await kill(c, db);

      clock.setWall(t0.subtract(const Duration(minutes: 10))); // set back to before the exam began
      (c, db) = await launch();
      expect((await exam(c))!.remaining, const Duration(minutes: 33));
    });

    test('reopened after the end time: submitted at once with the saved answers, at the end time', () async {
      var (c, db) = await launch();
      final id = await startPaper(c);
      await controller(c).choose('q1', 'A');
      await controller(c).choose('q2', 'B');
      await kill(c, db);

      clock.advance(const Duration(days: 9)); // longer than course-service accepts for an attempt
      (c, db) = await launch();
      final s = (await exam(c))!;
      expect((s.attemptId, s.submitted, s.timeUp), (id, true, true));
      expect(s.submittedAt, t0.add(const Duration(minutes: 45)));
      expect(s.result!.markText, '3.00');
      final row = (await ExamStore(db).exam(id))!;
      expect((row.status, row.submittedAt!.toUtc()), ('submitted', t0.add(const Duration(minutes: 45))));
      await kill(c, db);

      (c, db) = await launch(); // and once submitted it is not reopened again
      expect(await exam(c), isNull);
    });

    test('a submitted exam stays submitted: the paper can be taken again as a new attempt', () async {
      final (c, db) = await launch();
      final first = await startPaper(c);
      await controller(c).submit();
      final second = await controller(c).start(paperText(), courseId: 'DU-A-en', demo: false);
      expect(second, isNot(first));
      expect((await ExamStore(db).exam(first))!.status, 'submitted');
      expect((await ExamStore(db).running())!.attemptId, second);
    });
  });

  group('submitting', () {
    test('graded on the phone: right +1, wrong -0.25, blank 0, held not scored, bonus +1', () async {
      final (c, db) = await launch();
      final id = await startPaper(c);
      await controller(c).choose('q1', 'A'); // right
      await controller(c).choose('q2', 'C'); // wrong
      // q3 blank
      await controller(c).choose('q4', 'D'); // held: answered, never scored
      await controller(c).choose('q5', 'B'); // bonus
      clock.advance(const Duration(minutes: 20, seconds: 15));
      final s = (await controller(c).submit())!;
      expect((s.submitted, s.timeUp), (true, false));
      expect((s.result!.markText, s.result!.percentText, s.result!.scoredTotal), ('1.75', '43.8', 4));
      expect((s.result!.counts.held, s.result!.counts.bonus, s.result!.counts.blank), (1, 1, 1));
      expect(s.submittedAt, t0.add(const Duration(minutes: 20, seconds: 15)));
      final result = jsonDecode((await ExamStore(db).result(id))!.resultJson) as Map<String, Object?>;
      expect(result['mark'], '1.75');
      expect(result['percent'], '43.8');
      expect(result['time_taken_seconds'], 1215);
      expect(result['time_up'], false);
      expect((result['outcomes']! as Map)['q4'], 'held');
      expect((await ExamStore(db).result(id))!.source, 'local');
    });

    test('submitted_at is never before started_at, even with the wall clock set back a day', () async {
      final (c, _) = await launch();
      await startPaper(c);
      clock
        ..advance(const Duration(minutes: 5))
        ..setWall(t0.subtract(const Duration(days: 1)));
      final s = (await controller(c).submit())!;
      expect(s.submittedAt, t0.add(const Duration(minutes: 5)));
    });

    test('after submitting nothing changes: taps and a second submit are ignored', () async {
      final (c, db) = await launch();
      final id = await startPaper(c);
      final s = (await controller(c).submit())!;
      expect(await controller(c).choose('q1', 'A'), isFalse);
      expect(await ExamStore(db).answers(id), isEmpty);
      expect(await controller(c).submit(), same(s));
      expect(await db.select(db.attemptResults).get(), hasLength(1));
    });

    test('the store refuses answers and clock readings for a submitted exam', () async {
      final (c, db) = await launch();
      final id = await startPaper(c);
      await controller(c).submit();
      final store = ExamStore(db);
      await expectLater(
        store.saveAnswer(
          attemptId: id,
          questionId: 'q1',
          choice: 'A',
          flagged: false,
          at: t0,
          seen: Duration.zero,
          boot: null,
        ),
        throwsA(isA<ExamNotRunning>()),
      );
      await expectLater(store.saveSeen(id, const Duration(hours: 1), null), throwsA(isA<ExamNotRunning>()));
      expect(await store.answers(id), isEmpty);
      expect((await store.exam(id))!.seenMs, 0);
    });

    test('the store submits an exam once', () async {
      final (c, db) = await launch();
      final id = await startPaper(c);
      await controller(c).submit();
      await expectLater(
        ExamStore(db).submit(attemptId: id, submittedAt: t0, seen: Duration.zero, resultJson: '{}'),
        throwsA(isA<ExamNotRunning>()),
      );
    });

    test('a real demo paper is graded against its own key (all right = every scored question)', () async {
      final (c, _) = await launch();
      final text = File('assets/demo/DU_B_2025-26@v1-2026-12-14.json').readAsStringSync();
      await startPaper(c, text: text);
      final paper = (await exam(c))!.paper;
      for (final q in paper.questions) {
        await controller(c).choose(q.id, q.answer ?? 'A');
      }
      final s = (await controller(c).submit())!;
      final scored = paper.questions.where((q) => !q.held).length;
      expect(s.result!.scoredTotal, scored);
      expect(s.result!.percentText, '100.0');
      expect(s.result!.counts.held, paper.questions.where((q) => q.held).length);
    });
  });

  group('sign-out', () {
    test('the wipe removes every exam, answer and result, and the running exam is dropped', () async {
      final (c, db) = await launch();
      final done = await startPaper(c);
      await controller(c).submit();
      await controller(c).start(paperText(), courseId: 'DU-A-en', demo: false);
      await controller(c).choose('q1', 'A');
      await c.read(examStoreProvider).clear();
      expect(await exam(c), isNull);
      expect(await db.select(db.examSessions).get(), isEmpty);
      expect(await db.select(db.examAnswers).get(), isEmpty);
      expect(await db.select(db.attemptResults).get(), isEmpty);
      expect(await ExamStore(db).result(done), isNull);
      expect(await controller(c).choose('q1', 'A'), isFalse);
    });

    test('a tap or tick racing the wipe writes nothing', () async {
      final (c, db) = await launch();
      final id = await startPaper(c);
      final store = ExamStore(db);
      await store.clear();
      await expectLater(
        store.saveAnswer(
          attemptId: id,
          questionId: 'q1',
          choice: 'A',
          flagged: false,
          at: t0,
          seen: Duration.zero,
          boot: null,
        ),
        throwsA(isA<ExamNotRunning>()),
      );
      await expectLater(store.saveSeen(id, Duration.zero, null), throwsA(isA<ExamNotRunning>()));
      expect(await db.select(db.examAnswers).get(), isEmpty);
    });
  });

  group('the drift write comes first', () {
    test('a start whose save fails shows no exam', () async {
      final (c, db) = await launch(store: (db) => FailingExamStore(db)..failCreate = true);
      await exam(c);
      await expectLater(startPaper(c), throwsA(isA<StorageBroke>()));
      expect(c.read(examControllerProvider).value, isNull);
      expect(await db.select(db.examSessions).get(), isEmpty);
    });

    test('a tap whose save fails is not shown', () async {
      late FailingExamStore store;
      final (c, _) = await launch(store: (db) => store = FailingExamStore(db));
      await startPaper(c);
      await controller(c).choose('q1', 'A');
      store.failAnswer = true;
      await expectLater(controller(c).choose('q2', 'B'), throwsA(isA<StorageBroke>()));
      await expectLater(controller(c).toggleFlag('q1'), throwsA(isA<StorageBroke>()));
      await expectLater(controller(c).choose('q1', 'A'), throwsA(isA<StorageBroke>())); // a clear, too
      final s = (await exam(c))!;
      expect(s.answers, {'q1': 'A'});
      expect(s.flags, isEmpty);
    });

    test('the last state the screens see matches what drift holds', () async {
      final (c, db) = await launch();
      final seen = <ExamState>[];
      c.listen(examControllerProvider, (_, next) {
        if (next.value case final s?) seen.add(s);
      });
      await startPaper(c);
      await controller(c).choose('q1', 'A');
      await controller(c).choose('q2', 'C');
      await controller(c).toggleFlag('q2');
      await controller(c).choose('q1', 'A');
      final store = ExamStore(db);
      // Each snapshot's answers and flags are a state drift held at that point: the final rows agree with the last,
      // and no snapshot shows a choice drift never stored.
      final rows = {for (final a in await store.answers(seen.last.attemptId)) a.questionId: a};
      expect(seen.last.answers, {
        for (final r in rows.values)
          if (r.choice != null) r.questionId: r.choice,
      });
      expect(seen.last.flags, {
        for (final r in rows.values)
          if (r.flagged) r.questionId,
      });
      expect(seen.first.answers, isEmpty);
    });
  });

  group('with Android\'s boot clock', () {
    setUp(() => clock = FakeExamClock.android(t0));

    test('killed, clock set back an hour, 50 minutes pass: reopened, the exam is over and submitted', () async {
      var (c, db) = await launch();
      final id = await startPaper(c);
      await controller(c).choose('q1', 'A');
      clock.advance(const Duration(minutes: 10));
      await controller(c).tick();
      await kill(c, db);

      clock
        ..setWall(clock.now().subtract(const Duration(hours: 1)))
        ..advance(const Duration(minutes: 50));
      (c, db) = await launch();
      final s = (await exam(c))!;
      expect((s.attemptId, s.submitted, s.timeUp), (id, true, true));
      expect(s.submittedAt, t0.add(const Duration(minutes: 45)));
      expect(s.answers, {'q1': 'A'});
    });

    test('the boot clock is saved with every tick and tap', () async {
      final (c, db) = await launch();
      final id = await startPaper(c);
      final store = ExamStore(db);
      final atStart = (await store.exam(id))!;
      expect((atStart.bootCount, atStart.bootMs), (7, const Duration(hours: 5).inMilliseconds));
      clock.advance(const Duration(minutes: 3));
      await controller(c).tick();
      var row = (await store.exam(id))!;
      expect((row.seenMs, row.bootMs), (180000, const Duration(hours: 5, minutes: 3).inMilliseconds));
      clock.advance(const Duration(minutes: 1));
      await controller(c).choose('q1', 'B');
      row = (await store.exam(id))!;
      expect((row.seenMs, row.bootMs), (240000, const Duration(hours: 5, minutes: 4).inMilliseconds));
    });

    test('asleep with the clock set back, the next tick counts the sleep', () async {
      final (c, _) = await launch();
      await startPaper(c);
      clock
        ..advance(const Duration(minutes: 5))
        ..setWall(t0.subtract(const Duration(hours: 2)))
        ..sleep(const Duration(minutes: 30));
      await controller(c).tick();
      expect((await exam(c))!.remaining, const Duration(minutes: 10));
    });

    test(
      'asleep past the end with the clock set back, then Submit before any tick: time up, at the end time',
      () async {
        final (c, _) = await launch();
        await startPaper(c);
        clock
          ..advance(const Duration(minutes: 5))
          ..setWall(t0.subtract(const Duration(hours: 2)))
          ..sleep(const Duration(hours: 1));
        final s = (await controller(c).submit())!;
        expect((s.timeUp, s.submittedAt), (true, t0.add(const Duration(minutes: 45))));
      },
    );

    test('the clock moved forward while the app was killed takes no time away', () async {
      var (c, db) = await launch();
      await startPaper(c);
      clock.advance(const Duration(minutes: 10));
      await controller(c).tick();
      await kill(c, db);

      clock
        ..advance(const Duration(minutes: 2))
        ..advanceWallOnly(const Duration(hours: 1));
      (c, db) = await launch();
      final s = (await exam(c))!;
      expect((s.submitted, s.remaining), (false, const Duration(minutes: 33)));
    });

    test('a forward time correction while the exam runs takes no time away', () async {
      final (c, _) = await launch();
      await startPaper(c);
      clock
        ..advance(const Duration(minutes: 5))
        ..advanceWallOnly(const Duration(hours: 1));
      await controller(c).tick();
      final s = (await exam(c))!;
      expect((s.submitted, s.remaining), (false, const Duration(minutes: 40)));
    });
  });

  group('an exam the phone can no longer run', () {
    test('rules changed by an update: reopened after the end, the answers are handed in ungraded', () async {
      var (c, db) = await launch();
      final id = await startPaper(c); // negative marking 0.25
      await controller(c).choose('q1', 'A');
      await kill(c, db);

      final stricter = GradingRules.fromJson({
        ...jsonDecode(File('assets/grading/rules.json').readAsStringSync()) as Map<String, Object?>,
        'mark_decimals': 1,
      });
      clock.advance(const Duration(hours: 1));
      (c, db) = await launch(withRules: stricter);
      final s = (await exam(c))!;
      expect((s.submitted, s.result), (true, null));
      expect(s.answers, {'q1': 'A'});
      final store = ExamStore(db);
      expect((await store.exam(id))!.status, 'submitted');
      expect(await store.result(id), isNull, reason: 'course-service grades it (F039)');
      expect((await store.answers(id)).single.choice, 'A');
      await controller(c).start(paperText(negativeMarking: 0.5), courseId: 'DU-A-en', demo: false); // not blocked
    });

    test('a stored paper the parser refuses: handed in ungraded on reopen, a new mock can start', () async {
      var (c, db) = await launch();
      final id = await startPaper(c);
      await controller(c).choose('q2', 'D');
      await kill(c, db);

      final raw = AppDatabase(NativeDatabase(file));
      await raw.customStatement("UPDATE exam_sessions SET bundle = '{\"schema\": 9}'");
      await raw.close();
      (c, db) = await launch();
      expect(await exam(c), isNull);
      final store = ExamStore(db);
      final row = (await store.exam(id))!;
      expect((row.status, row.submittedAt?.toUtc(), await store.result(id)), ('submitted', t0, null));
      expect((await store.answers(id)).single.choice, 'D');
      // Course home says so, with its own reason (its time wasn't up).
      expect(
        c.read(handInNoticeProvider),
        isA<HandIn>().having((h) => (h.attemptId, h.reason), 'hand-in', (id, HandInReason.unreadable)),
      );
      expect(await controller(c).start(paperText(), courseId: 'DU-A-en', demo: false), isNot(id));
    });

    test('the rules file broken (a bad build): reopened after the end, the answers are handed in ungraded', () async {
      var (c, db) = await launch();
      final id = await startPaper(c);
      await controller(c).choose('q3', 'B');
      await kill(c, db);

      clock.advance(const Duration(hours: 1));
      (c, db) = await launch(brokenRules: true);
      final s = (await exam(c))!;
      expect((s.submitted, s.timeUp, s.result), (true, true, null));
      expect((await ExamStore(db).exam(id))!.status, 'submitted');
      expect((await ExamStore(db).answers(id)).single.choice, 'B');
    });

    test('the database failing at the reopen submit: the exam stays open and the next tick submits it', () async {
      var (c, db) = await launch();
      final id = await startPaper(c);
      await kill(c, db);

      clock.advance(const Duration(hours: 1));
      late FailingExamStore store;
      (c, db) = await launch(store: (db) => store = FailingExamStore(db)..failSubmit = true);
      expect((await exam(c))!.submitted, isFalse);
      store.failSubmit = false;
      await controller(c).tick();
      expect((await exam(c))!.timeUp, isTrue);
      expect((await ExamStore(db).exam(id))!.status, 'submitted');
    });
  });

  test('a tap and a tick still in flight when the wipe runs leave nothing behind', () async {
    for (final delay in [0, 1, 50, 500]) {
      final (c, db) = await launch();
      await startPaper(c);
      final tap = controller(c).choose('q1', 'A');
      final tick = controller(c).tick();
      await Future<void>.delayed(Duration(microseconds: delay));
      await c.read(examStoreProvider).clear();
      await Future.wait([tap.then((_) {}, onError: (_) {}), tick.then((_) {}, onError: (_) {})]);
      expect(await exam(c), isNull, reason: 'delay $delay µs');
      expect(await db.select(db.examSessions).get(), isEmpty);
      expect(await db.select(db.examAnswers).get(), isEmpty);
      c.dispose();
      await db.close();
    }
  });
}
