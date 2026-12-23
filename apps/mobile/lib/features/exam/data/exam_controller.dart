import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/content/rules_asset.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/exam_store.dart';
import '../../../core/platform/exam_clock.dart';
import '../../../domain/grading.dart';
import '../../../domain/timer.dart';
import '../domain/exam_paper.dart';

/// The phone's clocks for the exam timer (a fake in tests).
final examClockProvider = Provider<ExamClock>((ref) => SystemExamClock());

/// How often a running exam reads the clock, saves the elapsed time and checks for time up.
final examTickProvider = Provider<Duration>((ref) => const Duration(seconds: 1));

/// A new attempt id: a random UUID v4 (API_Design: the client generates it; course-service keys on it).
String newAttemptId([Random? random]) {
  final r = random ?? Random.secure();
  final bytes = List<int>.generate(16, (_) => r.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40; // version 4
  bytes[8] = (bytes[8] & 0x3f) | 0x80; // RFC 4122 variant
  final hex = [for (final b in bytes) b.toRadixString(16).padLeft(2, '0')].join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-'
      '${hex.substring(16, 20)}-${hex.substring(20)}';
}

/// One exam as the screens see it. Immutable; the controller replaces it after each saved change.
final class ExamState {
  const ExamState({
    required this.attemptId,
    required this.courseId,
    required this.paper,
    required this.startedAt,
    required this.endAt,
    required this.answers,
    required this.flags,
    required this.remaining,
    this.submittedAt,
    this.result,
    this.timeUp = false,
  });

  final String attemptId;
  final String courseId;
  final ExamPaper paper;
  final DateTime startedAt;
  final DateTime endAt;

  /// Question id → A-D, only the answered ones.
  final Map<String, String> answers;
  final Set<String> flags;
  final Duration remaining;
  final DateTime? submittedAt;

  /// The phone's grading of the submitted answers; null when it couldn't grade them (rules changed by an update):
  /// course-service grades them then (F039).
  final GradeResult? result;

  /// Submitted by the timer (the result says "Time's up").
  final bool timeUp;

  bool get submitted => submittedAt != null;
  int get answeredCount => answers.length;

  ExamState _copy({Map<String, String>? answers, Set<String>? flags, Duration? remaining}) => ExamState(
    attemptId: attemptId,
    courseId: courseId,
    paper: paper,
    startedAt: startedAt,
    endAt: endAt,
    answers: answers ?? this.answers,
    flags: flags ?? this.flags,
    remaining: remaining ?? this.remaining,
  );

  ExamState _submitted(GradeResult? result, DateTime submittedAt, {required bool timeUp}) => ExamState(
    attemptId: attemptId,
    courseId: courseId,
    paper: paper,
    startedAt: startedAt,
    endAt: endAt,
    answers: answers,
    flags: flags,
    remaining: Duration.zero,
    submittedAt: submittedAt,
    result: result,
    timeUp: timeUp,
  );
}

/// Owns the phone's one running mock (Mobile_Guidelines: every change is written to drift before the state changes).
///
/// - [build] reopens a running exam saved on the phone (after the app was killed) with its answers and end time,
///   and submits it at once if the end time has passed (FR-4.4/4.5, NFR-R2). Null when none is running.
/// - [start] saves `started_at`, `end_at` and the paper before the state shows question 1.
/// - [choose] and [toggleFlag] save each tap; [tick] (every [examTickProvider]) saves the elapsed time and submits
///   at zero; [submit] hands the answers in.
/// Changes run one after the other, so two quick taps on one option choose, then clear.
class ExamController extends AsyncNotifier<ExamState?> {
  late ExamStore _store;
  late ExamClock _clock;
  ExamTimer? _timer;
  Timer? _ticker;
  Future<void> _queue = Future.value();

  @override
  Future<ExamState?> build() async {
    _store = ref.watch(examStoreProvider);
    _clock = ref.watch(examClockProvider);
    final cleared = _store.cleared.listen((_) => ref.invalidateSelf()); // signed out: the exam is gone
    ref.onDispose(() {
      cleared.cancel();
      _stopTicking();
    });
    _timer = null;
    _queue = Future.value();
    final stored = await _store.running();
    if (stored == null) return null;
    final savedBoot = switch ((stored.bootCount, stored.bootMs)) {
      (final int boot, final int ms) => BootReading(boot, Duration(milliseconds: ms)),
      _ => null,
    };
    final timer = ExamTimer.resume(
      _clock,
      startedAt: stored.startedAt,
      endAt: stored.endAt,
      seen: Duration(milliseconds: stored.seenMs),
      savedBoot: savedBoot,
      boot: await _clock.boot(), // killed with the clock set back: the boot clock still counted
    );
    final ExamPaper paper;
    try {
      paper = ExamPaper.parse(stored.bundle);
    } on ExamPaperError {
      // (If this write fails too, build fails and the exam stays running until the next launch tries again.)
      // An update can no longer read the paper it started: hand the saved answers in ungraded (course-service grades
      // them, F039) rather than leave an exam running that no one can submit, which would block every new mock.
      await _store.submit(
        attemptId: stored.attemptId,
        submittedAt: timer.submittedAt(),
        seen: timer.seen,
        resultJson: null,
      );
      return null;
    }
    final answers = <String, String>{};
    final flags = <String>{};
    for (final a in await _store.answers(stored.attemptId)) {
      if (a.choice case final choice?) answers[a.questionId] = choice;
      if (a.flagged) flags.add(a.questionId);
    }
    _timer = timer;
    final running = ExamState(
      attemptId: stored.attemptId,
      courseId: stored.courseId,
      paper: paper,
      startedAt: timer.startedAt,
      endAt: timer.endAt,
      answers: Map.unmodifiable(answers),
      flags: Set.unmodifiable(flags),
      remaining: timer.remaining(),
    );
    _startTicking();
    if (!timer.isOver) return running;
    try {
      return await _finish(running, await _rules(), timeUp: true); // reopened after the end
    } on Exception {
      return running; // e.g. the database busy: the ticker submits it on the next tick (a rules asset broken for good
      // would keep it open: the shipped asset is checked by the asset tests)
    }
  }

  /// Starts [bundleText] (a set's bundle as stored) as a timed mock for [courseId]. Saves the end time and the paper
  /// before the state shows question 1, and returns the attempt id. Throws [ExamPaperError] for a paper that can't be
  /// graded and [ExamAlreadyRunning] while another exam runs.
  Future<String> start(String bundleText, {required String courseId, required bool demo}) => _serial(() async {
    if (state.value case final current? when !current.submitted) throw const ExamAlreadyRunning();
    final paper = ExamPaper.parse(bundleText)..checkGradable(await ref.read(gradingRulesProvider.future));
    final timer = ExamTimer.start(_clock, paper.durationMin, boot: await _clock.boot());
    final attemptId = newAttemptId();
    await _store.create(
      ExamSessionsCompanion.insert(
        attemptId: attemptId,
        courseId: courseId,
        noteCode: paper.noteCode,
        release: paper.release,
        mode: 'mock',
        demo: demo,
        startedAt: timer.startedAt,
        endAt: timer.endAt,
        seenMs: 0,
        bootCount: Value(timer.lastBoot?.boot),
        bootMs: Value(timer.lastBoot?.elapsed.inMilliseconds),
        status: ExamStatus.running.name,
        bundle: bundleText,
      ),
    );
    _timer = timer;
    state = AsyncData(
      ExamState(
        attemptId: attemptId,
        courseId: courseId,
        paper: paper,
        startedAt: timer.startedAt,
        endAt: timer.endAt,
        answers: const {},
        flags: const {},
        remaining: timer.remaining(),
      ),
    );
    _startTicking();
    return attemptId;
  });

  /// A tap on option [choice] (A-D) of [questionId]: chosen, or cleared when it was already chosen (FR-4.2). Saved
  /// before the state changes. Returns false when nothing can change: no running exam, or time is up (then the exam
  /// submits itself).
  Future<bool> choose(String questionId, String choice) {
    if (!choices.contains(choice)) throw ArgumentError.value(choice, 'choice', 'A-D');
    return _change(questionId, (s) {
      final answers = Map.of(s.answers);
      if (answers[questionId] == choice) {
        answers.remove(questionId);
      } else {
        answers[questionId] = choice;
      }
      return s._copy(answers: Map.unmodifiable(answers));
    });
  }

  /// Flags or unflags [questionId]; the answer is unchanged (Exam_Engine_Spec §4).
  Future<bool> toggleFlag(String questionId) => _change(questionId, (s) {
    final flags = Set.of(s.flags);
    if (!flags.remove(questionId)) flags.add(questionId);
    return s._copy(flags: Set.unmodifiable(flags));
  });

  /// Reads the clock, saves the elapsed time and submits at zero. Called by the ticker and when the app returns to
  /// the foreground.
  Future<void> tick() => _serial(() async {
    final s = _runningState;
    final timer = _timer;
    if (s == null || timer == null) return;
    timer.observe(await _clock.boot());
    final remaining = timer.remaining();
    try {
      await _store.saveSeen(s.attemptId, timer.seen, timer.lastBoot);
    } on ExamNotRunning {
      return; // wiped: the cleared listener rebuilds
    } on Object {
      // keep the time running on screen; the next tick saves again
    }
    if (remaining == Duration.zero) {
      state = AsyncData(await _finish(s, await _rules(), timeUp: true));
    } else {
      state = AsyncData(s._copy(remaining: remaining));
    }
  });

  /// Hands the answers in (after the screen's confirmation, FR-4.6). Returns the submitted state, or null when no
  /// exam is running.
  Future<ExamState?> submit() => _serial(() async {
    final s = _runningState;
    final timer = _timer;
    if (s == null || timer == null) return state.value;
    timer.observe(await _clock.boot());
    final submitted = await _finish(s, await _rules(), timeUp: timer.isOver);
    state = AsyncData(submitted);
    return submitted;
  });

  /// The shipped grading rules, or null if they can't be read (a broken build): the exam is then handed in ungraded,
  /// never kept open (content re-review).
  Future<GradingRules?> _rules() async {
    try {
      return await ref.read(gradingRulesProvider.future);
    } on Object {
      return null;
    }
  }

  ExamState? get _runningState {
    final s = state.value;
    return s == null || s.submitted ? null : s;
  }

  Future<bool> _change(String questionId, ExamState Function(ExamState) apply) => _serial(() async {
    final s = _runningState;
    final timer = _timer;
    if (s == null || timer == null) return false;
    if (s.paper.question(questionId) == null) throw ArgumentError.value(questionId, 'questionId', 'not in the paper');
    timer.observe(await _clock.boot());
    if (timer.isOver) {
      state = AsyncData(await _finish(s, await _rules(), timeUp: true));
      return false;
    }
    final next = apply(s);
    try {
      await _store.saveAnswer(
        attemptId: s.attemptId,
        questionId: questionId,
        choice: next.answers[questionId],
        flagged: next.flags.contains(questionId),
        at: _clock.now(),
        seen: timer.elapsed(),
        boot: timer.lastBoot,
      );
    } on ExamNotRunning {
      return false; // wiped at sign-out: the cleared listener rebuilds
    }
    state = AsyncData(next._copy(remaining: timer.remaining()));
    return true;
  });

  /// Grades on the phone and stores the session as submitted with its result, then stops the clock. Answers the phone
  /// can't grade (rules changed by an update since the exam started) are still handed in, without a local result.
  Future<ExamState> _finish(ExamState s, GradingRules? rules, {required bool timeUp}) async {
    final timer = _timer!;
    GradeResult? result;
    try {
      result = rules == null ? null : s.paper.grade(s.answers, rules);
    } on GradingError {
      result = null; // course-service grades it (F039)
    }
    final submittedAt = timer.submittedAt();
    await _store.submit(
      attemptId: s.attemptId,
      submittedAt: submittedAt,
      seen: timer.seen,
      resultJson: result == null
          ? null
          : jsonEncode({
              ...result.toJson(),
              'outcomes': {for (final e in result.outcomes.entries) e.key: e.value.name},
              'time_taken_seconds': submittedAt.difference(s.startedAt).inSeconds,
              'time_up': timeUp,
            }),
    );
    _stopTicking();
    return s._submitted(result, submittedAt, timeUp: timeUp);
  }

  void _startTicking() {
    _stopTicking();
    _ticker = Timer.periodic(ref.read(examTickProvider), (_) => unawaited(tick().catchError((_) {})));
  }

  void _stopTicking() {
    _ticker?.cancel();
    _ticker = null;
  }

  Future<T> _serial<T>(Future<T> Function() op) {
    final next = _queue.then((_) => op());
    _queue = next.then((_) {}, onError: (_) {});
    return next;
  }
}

final examControllerProvider = AsyncNotifierProvider<ExamController, ExamState?>(
  ExamController.new,
  retry: (_, _) => null,
);
