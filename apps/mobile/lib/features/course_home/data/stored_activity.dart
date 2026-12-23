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
///   drill session's at most [drillCap], Q-15).
///
/// A question is "right" by grading the stored answers against the paper the mock ran (the same engine as the
/// result); held questions of that paper never count. As course-service counts it, only questions scored in the
/// set's **current** release count: a mock on an older release counts only its questions the current release still
/// scores (one since held or removed doesn't), when the current bundle is on the phone. Without it the older
/// release's are counted (until F043 reads course-service's progress; D-037).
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

  /// attempt id → (note code, ids answered right): a submitted attempt never changes.
  final _right = <String, (String, Set<String>)>{};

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
    return CourseActivity(
      mocks: mocks,
      coveragePercent: await _coverage([...submitted.map((e) => e.$1), ...drills], sets),
      minutesLast7Days: seconds ~/ 60,
    );
  }

  AttemptResult? _read(StoredResult? result) {
    if (result == null) return null;
    try {
      return AttemptResult.fromJson(jsonDecode(result.resultJson));
    } on FormatException {
      return null; // never stored by this app; an unreadable result doesn't count
    }
  }

  Future<Exact> _coverage(Iterable<StoredExam> exams, List<SetSummary> sets) async {
    final scorable = sets.fold(0, (sum, s) => sum + (s.questionCount - s.heldCount));
    if (scorable <= 0) return Exact.zero;
    final current = {for (final s in sets) s.noteCode: s.release};
    final covered = <(String, String)>{};
    for (final exam in exams) {
      final release = current[exam.noteCode];
      if (release == null) continue; // not in this course
      final (String, Set<String>) graded;
      try {
        graded = _right[exam.attemptId] ??= await _rightIn(exam);
      } on Object {
        continue; // the answers or the rules can't be read now: not counted this time, tried again next read
      }
      final (noteCode, right) = graded;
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
  Future<(String, Set<String>)> _rightIn(StoredExam exam) async {
    final ExamPaper paper;
    try {
      paper = ExamPaper.parse(exam.bundle);
    } on ExamPaperError {
      return (exam.noteCode, <String>{}); // a paper this build can't read: nothing counted from it, ever
    }
    final answers = {for (final a in await _store.answers(exam.attemptId)) a.questionId: ?a.choice};
    final rules = await _rules();
    final Map<String, Outcome> outcomes;
    try {
      outcomes = paper.grade(answers, rules).outcomes;
    } on Object {
      return (exam.noteCode, <String>{}); // a paper these rules can't grade: as above
    }
    return (
      exam.noteCode,
      {
        for (final e in outcomes.entries)
          if (e.value == Outcome.right) e.key,
      },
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
            if (!q.held) q.id,
        };
      }
    } on Object {
      ids = null; // unreadable: as not on the phone
    }
    if (ids != null) _scored[key] = ids;
    return ids;
  }
}
