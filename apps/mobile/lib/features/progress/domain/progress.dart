/// The Progress screen's numbers (FR-7.1–FR-7.4), from what is stored on this phone, counted as course-service's
/// `GET /me/progress` counts them (API_Design §3, D-027). Pure Dart.
library;

import '../../../domain/exact.dart';
import '../../../domain/readiness.dart';
import '../../course_home/domain/home.dart';
import '../../papers/data/catalog.dart';

/// Answers a subject needs before it can be named the weakest (FR-7.3).
const weakestMinAnswers = 10;

/// One paper's mocks: how many, the best (highest mark, latest on a tie) and the last.
class SetProgress {
  const SetProgress({required this.set, required this.mockCount, required this.best, required this.last});

  /// The set as the course lists it now; null when the course no longer lists it (its mocks still count).
  final SetSummary? set;
  final int mockCount;
  final MockRecord best;
  final MockRecord last;

  String get noteCode => last.noteCode;
}

/// Everything the Progress screen shows for one course.
class Progress {
  Progress({required this.activity, required List<SetSummary> sets, required ReadinessRules rules})
    : readiness = activity.readinessWith(rules),
      recentAverage = _recentAverage(activity.mocks, rules.lastMocks),
      averagedMocks = activity.mocks.length < rules.lastMocks ? activity.mocks.length : rules.lastMocks,
      sets = _sets(activity.mocks, sets),
      weakest = weakestSubject(activity.subjects);

  final CourseActivity activity;

  /// 0–100, or null before the first mock (shown as "—").
  final int? readiness;

  /// A: the mean percent of the last mocks (rules `last_mocks`), half-up to 1 decimal as shown; null before a mock.
  final Exact? recentAverage;

  /// How many mocks [recentAverage] is the mean of.
  final int averagedMocks;

  /// Papers with a mock, the one mocked most recently first (course-service's order).
  final List<SetProgress> sets;

  /// The subject to practise, or null while no subject has [weakestMinAnswers] answers.
  final SubjectTally? weakest;

  int get mockCount => activity.mocks.length;

  /// A new student: no mock and no answer yet (FR-7.4: the first step, not empty charts).
  bool get isEmpty => activity.mocks.isEmpty && activity.subjects.isEmpty;

  static Exact? _recentAverage(List<MockRecord> mocks, int lastMocks) {
    if (mocks.isEmpty) return null;
    final ordered = oldestFirst(mocks);
    final last = ordered.length > lastMocks ? ordered.sublist(ordered.length - lastMocks) : ordered;
    return (last.fold(Exact.zero, (a, m) => a + shownPercent(m.percent)) / Exact.integer(last.length)).halfUp(1);
  }

  static List<SetProgress> _sets(List<MockRecord> mocks, List<SetSummary> sets) {
    final listed = {for (final s in sets) s.noteCode: s};
    final best = bestMocks(mocks);
    final last = <String, MockRecord>{};
    final count = <String, int>{};
    for (final m in oldestFirst(mocks)) {
      last[m.noteCode] = m;
      count[m.noteCode] = (count[m.noteCode] ?? 0) + 1;
    }
    // The paper mocked most recently first; on the same instant by note code, descending (course-service's `_sets`).
    final latestFirst = [...last.values]
      ..sort((a, b) {
        final byTime = b.submittedAt.compareTo(a.submittedAt);
        return byTime != 0 ? byTime : b.noteCode.compareTo(a.noteCode);
      });
    return [
      for (final m in latestFirst)
        SetProgress(set: listed[m.noteCode], mockCount: count[m.noteCode]!, best: best[m.noteCode]!, last: m),
    ];
  }
}

/// A stored percent as shown: never below 0 (both engines clamp at `percent_floor`; one that isn't is shown as 0, not
/// left to break the screen) and half-up to 1 decimal.
Exact shownPercent(Exact percent) => percent.isNegative ? Exact.zero : percent;

/// The subject with the lowest share right among those with at least [weakestMinAnswers] answers; on a tie the one
/// with more answers (more evidence), then the first by subject id. Null when none has enough answers.
SubjectTally? weakestSubject(List<SubjectTally> subjects) => weakSubjects(subjects).firstOrNull;

/// The subjects with at least [weakestMinAnswers] answers, the weakest first, in [weakestSubject]'s order: the lower
/// share right, then more answers, then by subject id (the Practice hub's recommendations, F096).
List<SubjectTally> weakSubjects(List<SubjectTally> subjects) => [
  for (final s in subjects)
    if (s.answered >= weakestMinAnswers) s,
]..sort(_weakerFirst);

int _weakerFirst(SubjectTally a, SubjectTally b) {
  // right/answered compared exactly: a.right · b.answered vs b.right · a.answered
  final byShare = (a.right * b.answered).compareTo(b.right * a.answered);
  if (byShare != 0) return byShare;
  final byEvidence = b.answered.compareTo(a.answered);
  if (byEvidence != 0) return byEvidence;
  return a.subject.compareTo(b.subject);
}

/// Weeks in Progress's calendar (F109).
const calendarWeeks = 7;

/// One local day (midnight as a UTC date) and the questions answered in the attempts handed in on it.
class AnsweredDay {
  const AnsweredDay({required this.day, required this.count});

  final DateTime day;
  final int count;

  @override
  bool operator ==(Object other) => other is AnsweredDay && other.day == day && other.count == count;

  @override
  int get hashCode => Object.hash(day, count);

  @override
  String toString() => 'AnsweredDay($day: $count)';
}

/// The days of the last [calendarWeeks] weeks, Saturday to Friday as in Bangladesh, from the first week's Saturday to
/// [today] (its local date), oldest first: the last week may be short. Each attempt in [answered] counts on the local
/// date it was handed in (a mock that runs past midnight counts on the day it ended). A time after today (the clock
/// moved back since) counts today, as the streak counts it; older ones fall outside. Never invented: a day with
/// nothing is 0.
List<AnsweredDay> answeredCalendar(Iterable<AnsweredBatch> answered, DateTime today) {
  final end = _localDay(today);
  final intoWeek = (end.weekday - DateTime.saturday) % 7;
  final first = _shift(end, -(intoWeek + 7 * (calendarWeeks - 1)));
  final counts = List<int>.filled(end.difference(first).inDays + 1, 0); // UTC dates: whole days
  for (final a in answered) {
    var day = _localDay(a.at);
    if (day.isAfter(end)) day = end;
    final index = day.difference(first).inDays;
    if (index >= 0) counts[index] += a.count;
  }
  return [for (final (i, count) in counts.indexed) AnsweredDay(day: _shift(first, i), count: count)];
}

/// Midnight of [t]'s local date, as a UTC date.
DateTime _localDay(DateTime t) {
  final l = t.toLocal();
  return DateTime.utc(l.year, l.month, l.day);
}

DateTime _shift(DateTime day, int days) => DateTime.utc(day.year, day.month, day.day + days);
