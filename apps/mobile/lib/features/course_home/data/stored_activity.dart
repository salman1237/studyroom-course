import 'dart:convert';

import '../../../core/db/app_database.dart';
import '../../../core/db/exam_store.dart';
import '../../../domain/exact.dart';
import '../../../domain/grading.dart';
import '../../exam/domain/exam_paper.dart';
import '../../papers/data/catalog.dart';
import '../../result/domain/attempt_result.dart';
import '../domain/home.dart';
import 'course_home_data.dart';

/// What the student has done in a course, from the mocks stored on this phone (F039), the way course-service's
/// progress counts it (Exam_Engine_Spec §6, D-027): demo mocks in demo mode, the signed-in student's otherwise.
///
/// - mocks: every submitted mock with a result (the server's once it arrives), with its stored percent;
/// - coverage: questions answered right at least once in any mock or drill (F041), over the course's non-held
///   questions;
/// - minutes: time taken in mocks and drills submitted in the last 7 days (a mock's time is at most its duration, a
///   drill session's at most [drillCap], Q-15);
/// - subjects: right and wrong answers per subject over every mock and drill, by the paper each ran (a blank or a
///   held question is not an answer), as course-service's `by_subject` (F042).
///
/// A question is "right" by grading the stored answers against the paper the mock ran (the same engine as the
/// result); held questions of that paper never count. As course-service counts it, only questions scored in the
/// set's **current** release count: a mock on an older release counts only its questions the current release still
/// scores (one since held or removed doesn't), when the current bundle is on the phone. Without it the older
/// release's are counted (until the app reads course-service's progress, P1; D-040).
class StoredActivity implements CourseActivitySource {
  StoredActivity({
    required this._store,
    required this._rules,
    required this._demo,
    required this._now,
    required this._currentBundle,
  });

  final ExamStore _store;
  final Future<GradingRules> Function() _rules;
  final bool _demo;
  final DateTime Function() _now;

  /// The stored bundle text of a set at a release, or null when that release isn't on the phone.
  final Future<String?> Function(String noteCode, String release) _currentBundle;

  /// attempt id → how it was graded: a submitted attempt never changes.
  final _graded = <String, _Graded>{};

  /// (note code, release) → the ids that release scores (not held). Only a bundle found is remembered: one not on
  /// the phone yet is looked for again at the next read (it may have been downloaded since).
  final _scored = <(String, String), Set<String>>{};

  static const _window = Duration(days: 7);

  /// The most one practice or drill attempt counts as studied (Q-15, as course-service).
  static const drillCap = Duration(minutes: 180);

  @override
  Future<CourseActivity> read(String courseId, List<SetSummary> sets) async {
    final submitted = await _store.submittedMocks(courseId, demo: _demo);
    final mocks = <MockRecord>[];
    var seconds = 0;
    final now = _now();
    final since = now.subtract(_window);
    for (final (exam, result) in submitted) {
      final read = _read(result);
      final submittedAt = exam.submittedAt;
      if (read?.percentValue case final percent? when submittedAt != null) {
        mocks.add(
          MockRecord(
            attemptId: exam.attemptId,
            noteCode: exam.noteCode,
            percent: percent,
            submittedAt: submittedAt,
            mark: read?.markValue,
          ),
        );
      }
      if (submittedAt != null && !submittedAt.isBefore(since) && !submittedAt.isAfter(now)) {
        final end = submittedAt.isBefore(exam.endAt) ? submittedAt : exam.endAt;
        seconds += end.difference(exam.startedAt).inSeconds.clamp(0, 1 << 31);
      }
    }
    final drills = await _store.submittedDrills(courseId, demo: _demo);
    for (final drill in drills) {
      final submittedAt = drill.submittedAt;
      if (submittedAt == null || submittedAt.isBefore(since) || submittedAt.isAfter(now)) continue;
      final taken = submittedAt.difference(drill.startedAt);
      seconds += (taken > drillCap ? drillCap : taken).inSeconds.clamp(0, 1 << 31);
    }
    final graded = <(StoredExam, _Graded)>[];
    for (final exam in [...submitted.map((e) => e.$1), ...drills]) {
      try {
        graded.add((exam, _graded[exam.attemptId] ??= await _grade(exam)));
      } on Object {
        // the answers or the rules can't be read now: not counted this time, tried again next read
      }
    }
    return CourseActivity(
      mocks: mocks,
      coveragePercent: await _coverage(graded, sets),
      minutesLast7Days: seconds ~/ 60,
      subjects: _subjects(graded),
      drillsSubmittedAt: [for (final d in drills) ?d.submittedAt],
      mocksSubmittedAt: [for (final (exam, _) in submitted) ?exam.submittedAt],
      answeredBy: [
        for (final (exam, g) in graded)
          if (exam.submittedAt case final at?) (at: at, count: g.answered),
      ],
    );
  }

  static List<SubjectTally> _subjects(List<(StoredExam, _Graded)> graded) {
    final right = <String, int>{};
    final wrong = <String, int>{};
    for (final (_, g) in graded) {
      for (final MapEntry(key: subject, value: (r, w)) in g.bySubject.entries) {
        right[subject] = (right[subject] ?? 0) + r;
        wrong[subject] = (wrong[subject] ?? 0) + w;
      }
    }
    final subjects = {...right.keys}.where((s) => right[s]! + wrong[s]! > 0).toList()..sort();
    return [for (final s in subjects) SubjectTally(subject: s, right: right[s]!, wrong: wrong[s]!)];
  }

  AttemptResult? _read(StoredResult? result) {
    if (result == null) return null;
    try {
      return AttemptResult.fromJson(jsonDecode(result.resultJson));
    } on FormatException {
      return null; // never stored by this app; an unreadable result doesn't count
    }
  }

  Future<Exact> _coverage(List<(StoredExam, _Graded)> graded, List<SetSummary> sets) async {
    // bonus only (Q-14, F078): never answerable right, so not in the denominator, as course-service counts it
    final scorable = sets.fold(0, (sum, s) => sum + (s.questionCount - s.heldCount - s.bonusOnlyCount));
    if (scorable <= 0) return Exact.zero;
    final current = {for (final s in sets) s.noteCode: s.release};
    final covered = <(String, String)>{};
    for (final (exam, g) in graded) {
      final release = current[exam.noteCode];
      if (release == null) continue; // not in this course
      final (noteCode, right) = (exam.noteCode, g.right);
      final scored = exam.release == release ? null : await _scoredIn(noteCode, release);
      covered.addAll([
        for (final id in right)
          if (scored == null || scored.contains(id)) (noteCode, id),
      ]);
    }
    final count = covered.length > scorable ? scorable : covered.length;
    return Exact.fraction(BigInt.from(count * 100), BigInt.from(scorable)).halfUp(1);
  }

  /// Throws when the answers or the rules can't be read (not cached then).
  Future<_Graded> _grade(StoredExam exam) async {
    final ExamPaper paper;
    try {
      paper = ExamPaper.parse(exam.bundle);
    } on ExamPaperError {
      return _Graded.nothing; // a paper this build can't read: nothing counted from it, ever
    }
    final answers = {for (final a in await _store.answers(exam.attemptId)) a.questionId: ?a.choice};
    final rules = await _rules();
    final Map<String, Outcome> outcomes;
    try {
      outcomes = paper.grade(answers, rules).outcomes;
    } on Object {
      return _Graded.nothing; // a paper these rules can't grade: as above
    }
    final bySubject = <String, (int, int)>{};
    for (final q in paper.questions) {
      final outcome = outcomes[q.id];
      if (outcome != Outcome.right && outcome != Outcome.wrong) continue; // blank or held: not an answer
      final (r, w) = bySubject[q.subject] ?? (0, 0);
      bySubject[q.subject] = outcome == Outcome.right ? (r + 1, w) : (r, w + 1);
    }
    return _Graded(
      right: {
        for (final e in outcomes.entries)
          if (e.value == Outcome.right) e.key,
      },
      bySubject: bySubject,
    );
  }

  Future<Set<String>?> _scoredIn(String noteCode, String release) async {
    final key = (noteCode, release);
    if (_scored[key] case final known?) return known;
    Set<String>? ids;
    try {
      final text = await _currentBundle(noteCode, release);
      if (text != null) {
        ids = {
          for (final q in ExamPaper.parse(text).questions)
            // scored and answerable: not held, not bonus only (Q-14, F078), as course-service counts coverage
            if (!q.held && !(q.bonus && q.answer == null)) q.id,
        };
      }
    } on Object {
      ids = null; // unreadable: as not on the phone
    }
    if (ids != null) _scored[key] = ids;
    return ids;
  }
}

/// One submitted attempt graded by the paper it ran: the ids answered right, and (right, wrong) per subject.
class _Graded {
  const _Graded({required this.right, required this.bySubject});

  static const nothing = _Graded(right: {}, bySubject: {});

  final Set<String> right;
  final Map<String, (int, int)> bySubject;

  /// Questions answered (right or wrong) in this attempt.
  int get answered => bySubject.values.fold(0, (sum, rw) => sum + rw.$1 + rw.$2);
}
