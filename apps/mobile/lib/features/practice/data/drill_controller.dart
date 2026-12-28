import 'dart:async';
import 'dart:math';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/session.dart';
import '../../../core/auth/token_store.dart';
import '../../../core/content/rules_asset.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/exam_store.dart';
import '../../../domain/grading.dart';
import '../../exam/data/exam_controller.dart' show newAttemptId;
import '../../exam/domain/exam_paper.dart';
import '../../mistakes/domain/mistakes.dart';
import '../../papers/data/catalog.dart';
import '../../result/data/attempt_sync.dart';
import '../../result/domain/attempt_payload.dart';
import '../domain/drill.dart';

/// Now, for drill times (overridden in tests).
final drillClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// A new random source for each drill's order (tests pass a seeded one).
final drillRandomProvider = Provider<Random Function()>((ref) => Random.new);

/// A subject drill in progress or just finished (FR-6.1, FR-4.7): the questions drawn, what was answered, and the
/// outcome of each answer by the result's engine.
final class DrillState {
  const DrillState({
    required this.courseId,
    required this.subject,
    required this.count,
    required this.demo,
    required this.questions,
    required this.sessions,
    required this.index,
    required this.answers,
    required this.outcomes,
    required this.finished,
    this.paper,
    this.quick = false,
  });

  final String courseId;

  /// The subject drilled; null for a "Fix my mistakes" session (F053), one paper practised (F093) or a quick quiz
  /// (F096), which mix subjects.
  final String? subject;

  /// A quick quiz (F096): [count] questions from every subject.
  final bool quick;

  /// The paper practised without a timer from its details (F093); null for a subject drill or "Fix my mistakes".
  final SetSummary? paper;

  /// The count asked for (a smaller pool gives fewer [questions]).
  final int count;
  final bool demo;
  final List<DrillQuestion> questions;

  /// note code → the attempt id of this drill's session for that set (one attempt per set, API_Design §3).
  final Map<String, String> sessions;

  /// The question shown.
  final int index;

  /// question index → the choice (null: skipped), for every question answered or skipped.
  final Map<int, String?> answers;

  /// question index → right/wrong (absent: skipped or not answered yet).
  final Map<int, Outcome> outcomes;

  /// Ended (every question done, or ended early): the summary is shown.
  final bool finished;

  DrillQuestion get current => questions[index];
  bool get currentDone => answers.containsKey(index);
  bool get last => index == questions.length - 1;
  int get right => outcomes.values.where((o) => o == Outcome.right).length;
  int get wrong => outcomes.values.where((o) => o == Outcome.wrong).length;
  int get skipped => answers.values.where((c) => c == null).length;

  DrillState copyWith({int? index, Map<int, String?>? answers, Map<int, Outcome>? outcomes, bool? finished}) =>
      DrillState(
        courseId: courseId,
        subject: subject,
        count: count,
        demo: demo,
        questions: questions,
        sessions: sessions,
        index: index ?? this.index,
        answers: answers ?? this.answers,
        outcomes: outcomes ?? this.outcomes,
        finished: finished ?? this.finished,
        paper: paper,
        quick: quick,
      );
}

/// There is nothing to drill: no downloaded question in that subject (or no mistake to fix).
class DrillEmpty implements Exception {
  const DrillEmpty();
}

/// Runs subject drills. Every answer is saved (as a `drill` session of its set, D-039) before the screen shows how it
/// went, so the order of the next drill counts it even if the app is closed. Ending a drill closes its sessions with
/// what was answered and queues them for course-service (never in the demo); sessions left open by a closed app are
/// closed the same way at the next drill or practice screen.
class DrillController extends Notifier<DrillState?> {
  late ExamStore _store;
  Future<void> _queue = Future.value();

  @override
  DrillState? build() {
    _store = ref.watch(examStoreProvider);
    // A drill belongs to one session: demo or not, and whose (a sign-out and another student's sign-in).
    ref.watch(sessionProvider.select((s) => (s.value is GuestSession, s.value is SignedOut)));
    final wiped = _store.cleared.listen((_) => state = null);
    ref.onDispose(wiped.cancel);
    return null;
  }

  bool get _demo => ref.read(sessionProvider).value is GuestSession;

  /// Draws a drill of [count] questions in [subject] from [papers] (the target's downloaded papers; [texts]: note code
  /// → the bundle text each was read from, kept with its session) and opens it; with no [subject], a quick quiz from
  /// every subject (F096). Throws [DrillEmpty] when nothing can be drawn.
  Future<void> start({
    required String courseId,
    required String? subject,
    required int count,
    required List<ExamPaper> papers,
    required Map<String, String> texts,
  }) => _serial(() async {
    await _closeOpen();
    final demo = _demo;
    final rules = await ref.read(gradingRulesProvider.future);
    final history = lastOutcomes(await pastAttempts(_store, courseId, demo: demo), rules);
    final drawn = drawDrill(
      papers: papers,
      subject: subject,
      count: count,
      history: history,
      random: ref.read(drillRandomProvider)(),
    );
    await _open(
      courseId: courseId,
      subject: subject,
      count: count,
      demo: demo,
      drawn: drawn,
      texts: texts,
      quick: subject == null,
    );
  });

  /// Opens a "Fix my mistakes" session (FR-6.2, F053): the oldest questions the student last got wrong or left blank,
  /// in any mode, that [papers] (the target's downloaded papers, as in [start]) can still drill; at most
  /// [mistakesPerSession]. Throws [DrillEmpty] when there is none. Its answers are saved and sent as drill answers, so
  /// a question answered right leaves the list.
  Future<void> startMistakes({
    required String courseId,
    required List<ExamPaper> papers,
    required Map<String, String> texts,
  }) => _serial(() async {
    await _closeOpen();
    final demo = _demo;
    final rules = await ref.read(gradingRulesProvider.future);
    final drawn = mistakeQuestions(mistakes(await pastAttempts(_store, courseId, demo: demo), rules), papers);
    await _open(courseId: courseId, subject: null, count: mistakesPerSession, demo: demo, drawn: drawn, texts: texts);
  });

  /// Opens one paper's practice without a timer (F093, from its details): every question of [paper] a drill can ask
  /// ([drillable]), in the paper's order, one at a time with the answer and explanation after each, as a subject
  /// drill. [set] is the paper as the course lists it (its name on the summary); [text] the bundle text [paper] was
  /// read from. Throws [DrillEmpty] when it has none (a ranked paper, whose answers stay on course-service).
  Future<void> startPaper({
    required String courseId,
    required SetSummary set,
    required ExamPaper paper,
    required String text,
  }) => _serial(() async {
    await _closeOpen();
    final drawn = paperDrill(paper);
    await _open(
      courseId: courseId,
      subject: null,
      count: drawn.length,
      demo: _demo,
      drawn: drawn,
      texts: {paper.noteCode: text},
      paper: set,
    );
  });

  Future<void> _open({
    required String courseId,
    required String? subject,
    required int count,
    required bool demo,
    required List<DrillQuestion> drawn,
    required Map<String, String> texts,
    SetSummary? paper,
    bool quick = false,
  }) async {
    if (drawn.isEmpty) throw const DrillEmpty();
    final owner = demo ? null : await _owner();
    final now = _now();
    final sessions = <String, String>{};
    final rows = <ExamSessionsCompanion>[];
    for (final q in drawn) {
      if (sessions.containsKey(q.noteCode)) continue;
      final id = newAttemptId();
      sessions[q.noteCode] = id;
      rows.add(
        ExamSessionsCompanion.insert(
          attemptId: id,
          courseId: courseId,
          noteCode: q.paper.noteCode,
          release: q.paper.release,
          mode: 'drill',
          demo: demo,
          ownerUid: Value(owner),
          startedAt: now,
          endAt: now, // untimed
          seenMs: 0,
          status: ExamStatus.drilling.name,
          bundle: texts[q.noteCode]!,
        ),
      );
    }
    await _store.createDrill(rows);
    state = DrillState(
      courseId: courseId,
      subject: subject,
      count: count,
      demo: demo,
      questions: drawn,
      sessions: sessions,
      index: 0,
      answers: const {},
      outcomes: const {},
      finished: false,
      paper: paper,
      quick: quick,
    );
  }

  /// Answers the question shown with [choice] (one of its options: A-D, or A-E, F105), or skips it (null). Saved
  /// first; then the outcome is shown with the correct answer and the explanation. A question is answered once.
  Future<void> answer(String? choice) => _serial(() async {
    final s = state;
    if (s == null || s.finished || s.currentDone) return;
    final q = s.current;
    if (choice != null && !q.question.options.contains(choice)) {
      throw ArgumentError.value(choice, 'choice', 'not an option of ${q.question.id}');
    }
    await _store.saveDrillAnswer(
      attemptId: s.sessions[q.noteCode]!,
      questionId: q.question.id,
      choice: choice,
      at: _now(),
    );
    final rules = await ref.read(gradingRulesProvider.future);
    final outcome = drillOutcome(q, choice, rules);
    if (!identical(state, s)) return; // wiped (sign-out) or replaced meanwhile: never bring an old drill back
    state = s.copyWith(answers: {...s.answers, s.index: choice}, outcomes: {...s.outcomes, s.index: ?outcome});
  });

  /// The next question, or the summary after the last one.
  Future<void> next() async {
    final s = state;
    if (s == null || s.finished || !s.currentDone) return;
    if (s.last) return end();
    state = s.copyWith(index: s.index + 1);
  }

  /// Ends the drill (after the last question, or early): its sessions are closed with what was answered.
  Future<void> end() => _serial(() async {
    final s = state;
    if (s == null || s.finished) return;
    await _close(s.sessions.values.toList(), demo: s.demo);
    if (identical(state, s)) state = s.copyWith(finished: true);
    _changed(demo: s.demo);
  });

  /// Forgets a finished drill (back to the setup).
  void clear() {
    if (state?.finished ?? false) state = null;
  }

  /// Closes drill sessions a closed app left open (they keep what was answered).
  Future<void> closeLeftovers() => _serial(_closeOpen);

  Future<void> _closeOpen() async {
    final current = state;
    final mine = current == null || current.finished ? const <String>{} : current.sessions.values.toSet();
    // One drill's sessions were opened together: same course, owner, session kind and start.
    final drills = <(String, String?, bool, DateTime), List<String>>{};
    for (final exam in await _store.openDrills()) {
      if (mine.contains(exam.attemptId)) continue;
      drills.putIfAbsent((exam.courseId, exam.ownerUid, exam.demo, exam.startedAt), () => []).add(exam.attemptId);
    }
    var sent = false;
    var closed = false;
    for (final MapEntry(key: (_, _, demo, _), value: ids) in drills.entries) {
      final kept = await _close(ids, demo: demo);
      closed = closed || kept.isNotEmpty;
      sent = sent || (kept.isNotEmpty && !demo);
    }
    if (closed) _changed(demo: !sent);
  }

  Future<List<String>> _close(List<String> attemptIds, {required bool demo}) => _store.closeDrill(
    attemptIds,
    payload: demo
        ? null
        : (exam, answers) => drillPayload(
            attemptId: exam.attemptId,
            noteCode: exam.noteCode,
            release: exam.release,
            startedAt: exam.startedAt,
            submittedAt: exam.submittedAt!,
            answers: {for (final a in answers) a.questionId: a.choice},
          ),
  );

  void _changed({required bool demo}) {
    ref.read(syncRevisionProvider.notifier).bump(); // Course home and progress read their numbers again
    if (!demo) unawaited(ref.read(attemptSyncProvider).run());
  }

  Future<String?> _owner() async {
    if (ref.read(sessionProvider).value case SignedIn(:final user?)) return user.uid;
    try {
      return await ref.read(uidStoreProvider).read();
    } on Object {
      return null;
    }
  }

  /// Whole seconds in UTC, as exams are stored.
  DateTime _now() {
    final now = ref.read(drillClockProvider)();
    return DateTime.fromMillisecondsSinceEpoch(now.millisecondsSinceEpoch ~/ 1000 * 1000, isUtc: true);
  }

  Future<T> _serial<T>(Future<T> Function() work) {
    final run = _queue.then((_) => work());
    _queue = run.then<void>((_) {}, onError: (_) {});
    return run;
  }
}

final drillControllerProvider = NotifierProvider<DrillController, DrillState?>(DrillController.new);

/// Every submitted attempt of [courseId] started in a demo session or not ([demo]), mocks and drills, with its answers
/// and paper (a mock as showing its whole paper). One whose paper this build can't read is left out.
Future<List<PastAttempt>> pastAttempts(ExamStore store, String courseId, {required bool demo}) async {
  final exams = [
    for (final (exam, _) in await store.submittedMocks(courseId, demo: demo)) exam,
    ...await store.submittedDrills(courseId, demo: demo),
  ];
  final past = <PastAttempt>[];
  for (final exam in exams) {
    final ExamPaper paper;
    try {
      paper = ExamPaper.parse(exam.bundle);
    } on ExamPaperError {
      continue; // a paper this build can't read: its answers don't count
    }
    if (paper.answersWithheld) continue; // a ranked mock not marked yet: no answers to judge them by (F050)
    past.add(
      PastAttempt(
        paper: paper,
        answers: {for (final a in await store.answers(exam.attemptId)) a.questionId: a.choice},
        at: exam.submittedAt ?? exam.startedAt,
        wholePaper: exam.mode != 'drill',
      ),
    );
  }
  return past;
}
