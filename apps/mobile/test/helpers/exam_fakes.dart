import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/db/exam_store.dart';
import 'package:studyroom_course/domain/timer.dart';

/// A wall clock, a stopwatch and (with [bootClock], as on Android) a boot clock the test moves. [advance] moves all,
/// as time passing does; [sleep] moves the wall and boot clocks but not the stopwatch (deep sleep); the others move
/// one alone (a clock set back or forward).
class FakeExamClock implements ExamClock {
  FakeExamClock(DateTime wall, [this._monotonic = Duration.zero, bool bootClock = false])
    : _wall = wall.toUtc(),
      _bootElapsed = bootClock ? const Duration(hours: 5) : null;

  DateTime _wall;
  Duration _monotonic;
  Duration? _bootElapsed;
  int _boot = 7;

  /// Like the constructor, with a boot clock.
  factory FakeExamClock.android(DateTime wall) => FakeExamClock(wall, Duration.zero, true);

  void advance(Duration by) {
    _wall = _wall.add(by);
    _monotonic += by;
    if (_bootElapsed case final b?) _bootElapsed = b + by;
  }

  /// The phone asleep: the stopwatch stops, the wall and boot clocks run.
  void sleep(Duration by) {
    _wall = _wall.add(by);
    if (_bootElapsed case final b?) _bootElapsed = b + by;
  }

  /// The phone restarted (the app with it): a new boot whose clock starts again.
  void reboot() {
    _boot++;
    if (_bootElapsed != null) _bootElapsed = const Duration(seconds: 30);
  }

  void advanceWallOnly(Duration by) => _wall = _wall.add(by);

  void advanceMonotonicOnly(Duration by) => _monotonic += by;

  void setWall(DateTime wall) => _wall = wall.toUtc();

  @override
  DateTime now() => _wall;

  @override
  Duration monotonic() => _monotonic;

  @override
  Future<BootReading?> boot() async => switch (_bootElapsed) {
    final b? => BootReading(_boot, b),
    null => null,
  };
}

/// A small `studyroom.bundle/1` paper. [questions] are (id, subject, answer, held, bonus); options A-D are filled in.
String paperText({
  String noteCode = 'TEST_2025-26',
  String release = 'v1-test',
  int durationMin = 45,
  Object negativeMarking = 0.25,
  String language = 'en',
  List<(String, String, String?, bool, bool)>? questions,
  Map<String, String> explanations = const {},
}) {
  final qs =
      questions ??
      [
        ('q1', 'physics', 'A', false, false),
        ('q2', 'physics', 'B', false, false),
        ('q3', 'chemistry', 'C', false, false),
        ('q4', 'chemistry', 'D', true, false), // held: never scored
        ('q5', 'math', null, false, true), // bonus without a key: +1 whatever the choice
      ];
  var num = 0;
  return jsonEncode({
    'schema': 'studyroom.bundle/1',
    'note_code': noteCode,
    'release': release,
    'language': language,
    'duration_min': durationMin,
    'negative_marking': negativeMarking,
    'source': {'en': 'Test University admission test $noteCode', 'bn': 'পরীক্ষা বিশ্ববিদ্যালয় $noteCode'},
    'questions': [
      for (final (id, subject, answer, held, bonus) in qs)
        {
          'id': id,
          'num': ++num,
          'subject': subject,
          'answer': answer,
          'held': held,
          'bonus_reason': bonus ? 'no correct option' : null,
          'stem': {'html': 'Question $id', 'latex_ok': true},
          'options': {
            for (final c in ['A', 'B', 'C', 'D']) c: {'html': '$c of $id', 'latex_ok': true},
          },
          'explanation': explanations[id] == null ? null : {'html': explanations[id], 'latex_ok': true},
          'svg': null,
        },
    ],
  });
}

/// An exam left running on the phone (as if started before the app was closed), ending at [endAt]; [drill]: a drill.
Future<void> seedRunningExam(
  AppDatabase db, {
  String attemptId = 'attempt-1',
  required String noteCode,
  required DateTime endAt,
  int durationMin = 45,
  String courseId = 'DU-A-bn',
  String? bundle,
  bool drill = false,
}) {
  final exam = ExamSessionsCompanion.insert(
    attemptId: attemptId,
    courseId: courseId,
    noteCode: noteCode,
    release: 'v1-test',
    mode: drill ? 'drill' : 'mock',
    demo: false,
    startedAt: endAt.toUtc().subtract(Duration(minutes: durationMin)),
    endAt: endAt.toUtc(),
    seenMs: 0,
    status: ExamStatus.running.name, // the store writes its own
    bundle: bundle ?? paperText(noteCode: noteCode, durationMin: durationMin),
  );
  return drill ? ExamStore(db).createDrill([exam]) : ExamStore(db).create(exam);
}

/// The real store, whose first read of the running exam waits for [gate] (the app still reopening a saved exam).
class GatedExamStore extends ExamStore {
  GatedExamStore(super.db, this.gate);

  final Future<void> gate;

  @override
  Future<StoredExam?> running() async {
    await gate;
    return super.running();
  }
}

/// The real store, which can't be read while [broken] (the exam controller fails to build).
class FlakyOpenExamStore extends ExamStore {
  FlakyOpenExamStore(super.db);

  bool broken = true;

  @override
  Future<StoredExam?> running() => broken ? Future.error(StorageBroke()) : super.running();
}

/// A storage failure the tests inject.
class StorageBroke implements Exception {}

/// The real store over a real database, whose writes fail on demand.
class FailingExamStore extends ExamStore {
  FailingExamStore(super.db);

  bool failCreate = false;
  bool failAnswer = false;
  bool failSubmit = false;

  @override
  Future<void> create(ExamSessionsCompanion exam) => failCreate ? Future.error(StorageBroke()) : super.create(exam);

  @override
  Future<void> saveAnswer({
    required String attemptId,
    required String questionId,
    required String? choice,
    required bool flagged,
    required DateTime at,
    required Duration seen,
    required BootReading? boot,
  }) => failAnswer
      ? Future.error(StorageBroke())
      : super.saveAnswer(
          attemptId: attemptId,
          questionId: questionId,
          choice: choice,
          flagged: flagged,
          at: at,
          seen: seen,
          boot: boot,
        );

  @override
  Future<void> submit({
    required String attemptId,
    required DateTime submittedAt,
    required Duration seen,
    required String? resultJson,
    String? payload,
  }) => failSubmit
      ? Future.error(StorageBroke())
      : super.submit(
          attemptId: attemptId,
          submittedAt: submittedAt,
          seen: seen,
          resultJson: resultJson,
          payload: payload,
        );
}

/// A result as stored (the phone's or course-service's shape: the fields the result screen reads).
String resultText({
  String mark = '61.75',
  String percent = '68.6',
  int scored = 90,
  int right = 66,
  int wrong = 17,
  int blank = 7,
  int bonus = 0,
  int held = 0,
  int seconds = 2580,
  String? fullMarks,
  Map<String, Map<String, Object>>? bySubject,
}) => jsonEncode({
  'mark': mark,
  'percent': percent,
  'scored_total': scored,
  'full_marks': ?fullMarks,
  'counts': {'right': right, 'wrong': wrong, 'blank': blank, 'bonus': bonus, 'held': held},
  'by_subject':
      bySubject ??
      {
        'physics': {'mark': '11.50', 'percent': '76.7', 'right': 12, 'wrong': 2, 'blank': 1},
        'chemistry': {'mark': '9.00', 'percent': '60.0', 'right': 10, 'wrong': 4, 'blank': 1},
      },
  'time_taken_seconds': seconds,
});

/// A submitted mock as the exam controller stores it: [result] null = handed in ungraded; [source] `local` (queued
/// unless [demo]) or `server` (synced). Submitted [minutes] after it started; at its end when [timeUp].
Future<void> seedSubmittedExam(
  AppDatabase db, {
  required String attemptId,
  required DateTime startedAt,
  String noteCode = 'DU_A_2025-26',
  String release = 'v1-test',
  String courseId = 'DU-A-bn',
  int durationMin = 45,
  int minutes = 43,
  bool timeUp = false,
  bool demo = false,
  String? result,
  String source = 'local',
  String? ownerUid,
  String? bundle,
  Map<String, String> answers = const {},
  Set<String> flags = const {},
}) async {
  final store = ExamStore(db);
  final start = startedAt.toUtc();
  final end = start.add(Duration(minutes: durationMin));
  await store.create(
    ExamSessionsCompanion.insert(
      attemptId: attemptId,
      courseId: courseId,
      noteCode: noteCode,
      release: release,
      mode: 'mock',
      demo: demo,
      ownerUid: Value(ownerUid),
      startedAt: start,
      endAt: end,
      seenMs: 0,
      status: ExamStatus.running.name,
      bundle: bundle ?? paperText(noteCode: noteCode, release: release, durationMin: durationMin),
    ),
  );
  for (final question in {...answers.keys, ...flags}) {
    await store.saveAnswer(
      attemptId: attemptId,
      questionId: question,
      choice: answers[question],
      flagged: flags.contains(question),
      at: start,
      seen: Duration.zero,
      boot: null,
    );
  }
  await store.submit(
    attemptId: attemptId,
    submittedAt: timeUp ? end : start.add(Duration(minutes: minutes)),
    seen: Duration(minutes: minutes),
    resultJson: source == 'local' ? result : null,
    payload: demo ? null : '{"attempt_id":"$attemptId"}',
  );
  if (source == 'server' && result != null) {
    if (!await store.storeServerResult(attemptId, result)) throw StateError('$attemptId: not queued');
  }
}
