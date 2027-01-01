/// Course home's choices (FR-2.2, FR-7.4): what "Continue" offers and the readiness estimate's inputs. Pure Dart.
library;

import '../../../domain/exact.dart';
import '../../../domain/readiness.dart';
import '../../papers/data/catalog.dart';

/// An exam started and not yet submitted (one at a time on the phone, Data_Model §2).
class RunningExam {
  const RunningExam({required this.attemptId, required this.noteCode, required this.endAt});

  final String attemptId;
  final String noteCode;

  /// Fixed when the exam starts (Exam_Engine_Spec §1); the time left always comes from it and the clock.
  final DateTime endAt;
  @override
  bool operator ==(Object other) =>
      other is RunningExam && other.attemptId == attemptId && other.noteCode == noteCode && other.endAt == endAt;

  @override
  int get hashCode => Object.hash(attemptId, noteCode, endAt);
}

/// A submitted mock in this course.
class MockRecord {
  const MockRecord({
    required this.attemptId,
    required this.noteCode,
    required this.percent,
    required this.submittedAt,
    this.mark,
  });

  /// Breaks ties between mocks submitted at the same instant, as course-service does (`submitted_at`, `attempt_id`).
  final String attemptId;
  final String noteCode;

  /// The stored percent, exact (Exam_Engine_Spec §6, D-027).
  final Exact percent;
  final DateTime submittedAt;

  /// The stored mark, exact: a paper's best attempt is the one with the highest mark (course-service's
  /// `progress._sets`); null when not known (then the percent decides).
  final Exact? mark;
}

/// Each paper's best mock: the one with the highest mark, the latest on a tie (course-service's `progress._sets`);
/// by percent when a mark is not known. Marks, not percents, decide: releases with another number of scored
/// questions give the same mark another percent.
Map<String, MockRecord> bestMocks(Iterable<MockRecord> mocks) {
  final best = <String, MockRecord>{};
  for (final m in oldestFirst(mocks)) {
    final seen = best[m.noteCode];
    if (seen == null) {
      best[m.noteCode] = m;
      continue;
    }
    final (mine, theirs) = (m.mark, seen.mark);
    final notWorse = mine != null && theirs != null ? !(mine < theirs) : !(m.percent < seen.percent);
    if (notWorse) best[m.noteCode] = m; // later and as good: the latest wins a tie
  }
  return best;
}

/// [mocks] by the time they were submitted, then by attempt id (as course-service orders them).
List<MockRecord> oldestFirst(Iterable<MockRecord> mocks) => [...mocks]
  ..sort((a, b) {
    final byTime = a.submittedAt.compareTo(b.submittedAt);
    return byTime != 0 ? byTime : a.attemptId.compareTo(b.attemptId);
  });

/// Right and wrong answers in one subject over every mock and drill (FR-7.1): a blank or a held question is not an
/// answer (course-service's `by_subject`).
class SubjectTally {
  const SubjectTally({required this.subject, this.right = 0, this.wrong = 0});

  final String subject;
  final int right;
  final int wrong;

  int get answered => right + wrong;

  /// Share answered right, 0–100, rounded half-up to 1 decimal as course-service reports it; null before an answer.
  Exact? get percent => _share?.halfUp(1);

  /// The same as a whole number, rounded once from the counts (rounding [percent] again would turn 49.45 into 50).
  Exact? get wholePercent => _share?.halfUp(0);

  Exact? get _share => answered == 0 ? null : Exact.fraction(BigInt.from(right * 100), BigInt.from(answered));

  @override
  bool operator ==(Object other) =>
      other is SubjectTally && other.subject == subject && other.right == right && other.wrong == wrong;

  @override
  int get hashCode => Object.hash(subject, right, wrong);

  @override
  String toString() => 'SubjectTally($subject, $right right, $wrong wrong)';
}

/// One submitted mock or drill: when it was handed in and how many of its questions were answered (F097).
typedef AnsweredBatch = ({DateTime at, int count});

/// What the student has done that Course home needs. [mocks] in any order.
class CourseActivity {
  CourseActivity({
    this.running,
    this.mocks = const [],
    Exact? coveragePercent,
    this.minutesLast7Days = 0,
    this.subjects = const [],
    this.drillsSubmittedAt = const [],
    List<DateTime>? mocksSubmittedAt,
    this.answeredBy = const [],
  }) : coveragePercent = coveragePercent ?? Exact.zero,
       mocksSubmittedAt = mocksSubmittedAt ?? [for (final m in mocks) m.submittedAt];

  /// Nothing yet: a new student.
  static final none = CourseActivity();

  /// The phone's one running exam, whatever its course (a target may change mid-exam): never filtered by course.
  final RunningExam? running;
  final List<MockRecord> mocks;

  /// Share of the course's non-held, non-bonus-only questions answered right at least once, 0–100,
  /// **already rounded half-up to 1 decimal** as it is shown (Exam_Engine_Spec §6, D-027): the engine
  /// takes it as given.
  final Exact coveragePercent;

  /// Whole minutes studied in this course in the last 7 days, a practice/drill capped as Q-15 says.
  final int minutesLast7Days;

  /// Subjects with at least one answer, by subject id (as course-service sorts them).
  final List<SubjectTally> subjects;

  /// When each drill in this course was finished, any order (today's mission, F092).
  final List<DateTime> drillsSubmittedAt;

  /// When each mock in this course was handed in, any order, a result stored or not (F092: "Mocks taken" and today's
  /// mission count a mock handed in without a result too). Defaults to [mocks]' times.
  final List<DateTime> mocksSubmittedAt;

  /// Each submitted mock and drill in this course with its questions answered (as [subjects] counts them: a blank or
  /// a held question is not an answer) and when it was handed in, any order (Progress's chart, F097). Every attempt
  /// [subjects] counts is here, so these add up to [answered].
  final List<AnsweredBatch> answeredBy;

  /// Questions answered in this course over every mock and drill (a blank or a held question is not an answer).
  int get answered => subjects.fold(0, (sum, s) => sum + s.answered);

  /// The estimate 0–100, or null before the first mock (shown as "—", never 0).
  int? readinessWith(ReadinessRules rules) =>
      readiness([for (final m in oldestFirst(mocks)) m.percent], coveragePercent, minutesLast7Days, rules);
}

/// What "Continue" offers.
sealed class NextStep {
  const NextStep();
}

/// Go back to the unfinished exam. [set] is null when it belongs to another course (a target changed mid-exam): it
/// is still offered, so an exam is never lost from view.
final class ContinueExam extends NextStep {
  const ContinueExam(this.exam, this.set);

  final RunningExam exam;
  final SetSummary? set;

  /// Whole minutes left, rounded up; 0 once the end time has passed.
  int minutesLeft(DateTime now) {
    final left = exam.endAt.difference(now).inMicroseconds;
    if (left <= 0) return 0;
    const minute = 60 * 1000 * 1000;
    return (left + minute - 1) ~/ minute;
  }
}

/// Take this paper next. [first] when the student has no mock yet (the friendly first step, FR-7.4).
final class NextPaper extends NextStep {
  const NextPaper(this.set, {required this.first});

  final SetSummary set;
  final bool first;
}

/// The course has no paper to suggest.
final class NoPaper extends NextStep {
  const NoPaper();
}

/// The suggestion (Open_Questions Q-17, ASSUMED): the running exam first; else the newest paper (course-service
/// order, newest first) with no mock yet; else, when every paper has one, the paper whose latest mock is the oldest.
NextStep nextStep(List<SetSummary> setsNewestFirst, CourseActivity activity) {
  final running = activity.running;
  if (running != null) {
    return ContinueExam(running, setsNewestFirst.where((s) => s.noteCode == running.noteCode).firstOrNull);
  }
  if (setsNewestFirst.isEmpty) return const NoPaper();
  final first = activity.mocks.isEmpty;
  final latest = <String, DateTime>{};
  for (final m in activity.mocks) {
    final seen = latest[m.noteCode];
    if (seen == null || m.submittedAt.isAfter(seen)) latest[m.noteCode] = m.submittedAt;
  }
  final untaken = setsNewestFirst.where((s) => !latest.containsKey(s.noteCode)).firstOrNull;
  if (untaken != null) return NextPaper(untaken, first: first);
  var pick = setsNewestFirst.first;
  for (final s in setsNewestFirst.skip(1)) {
    if (latest[s.noteCode]!.isBefore(latest[pick.noteCode]!)) pick = s;
  }
  return NextPaper(pick, first: first);
}

/// Today's mission (F092, Q-48 ASSUMED): three things a student can do today, each ticked from what is stored on the
/// phone, never from a goal number: an answer today ([answeredToday], the streak's own reading), a mock in this course
/// handed in today and a drill in this course finished today. "Today" is the phone's local date of [now], and each time
/// is compared as a local date too (a 01:00 answer in Dhaka is today, though it is yesterday in UTC).
class TodayMission {
  TodayMission({required this.answered, required this.mock, required this.drill});

  factory TodayMission.of(CourseActivity activity, {required bool answeredToday, required DateTime now}) {
    final today = now.toLocal();
    bool isToday(DateTime t) {
      final l = t.toLocal();
      return l.year == today.year && l.month == today.month && l.day == today.day;
    }

    return TodayMission(
      answered: answeredToday,
      mock: activity.mocksSubmittedAt.any(isToday),
      drill: activity.drillsSubmittedAt.any(isToday),
    );
  }

  final bool answered;
  final bool mock;
  final bool drill;

  static const total = 3;

  int get done => [answered, mock, drill].where((d) => d).length;

  bool get complete => done == total;
}
