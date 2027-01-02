/// What the reminders say and when (FR-9.2, F127): every few hours of the day, about the next exam, the next form to
/// fill in, and practice. Pure: the caller gives the clock, the dates and what the phone knows of the student's work;
/// the words are the presentation's. Times are the phone's local ones.
library;

import 'reminder_time.dart';

/// How often to remind; [hours] apart, or once a day at the student's own time.
enum ReminderFrequency {
  hourly(1),
  threeHours(3),
  sixHours(6),
  twelveHours(12),
  daily(null),
  off(null);

  const ReminderFrequency(this.hours);

  final int? hours;

  /// As it is saved; null for anything else.
  static ReminderFrequency? parse(String saved) {
    for (final f in values) {
      if (f.name == saved) return f;
    }
    return null;
  }

  /// The hours of the day it reminds at: from 9 in the morning, never after 9 in the evening.
  List<int> get hoursOfDay => switch (hours) {
    final step? => [for (var h = firstHour; h <= lastHour; h += step) h],
    null => const [],
  };

  static const firstHour = 9;
  static const lastHour = 21;
}

/// The setting: how often, and the time of the daily one.
class ReminderSetting {
  const ReminderSetting(this.frequency, {this.time = ReminderTime.evening});

  /// On from the first launch (the human, 2027-01-02).
  static const byDefault = ReminderSetting(ReminderFrequency.threeHours);

  final ReminderFrequency frequency;
  final ReminderTime time;

  bool get on => frequency != ReminderFrequency.off;

  @override
  bool operator ==(Object other) => other is ReminderSetting && other.frequency == frequency && other.time == time;

  @override
  int get hashCode => Object.hash(frequency, time);

  @override
  String toString() => 'ReminderSetting(${frequency.name}, $time)';
}

/// A date of the admission guide worth a reminder: [name] is whose, in each language ("JU Unit D").
class ReminderDate {
  const ReminderDate({required this.day, required this.en, required this.bn, this.own = false});

  /// Midnight of the day, as a UTC date (only the date counts).
  final DateTime day;
  final String en;
  final String bn;

  /// The very exam the student chose as the target. Only then may a reminder say "your admit card", or keep quiet on
  /// the day: someone else's exam is news, no more.
  final bool own;

  String nameIn(String languageCode) => languageCode == 'bn' ? bn : en;

  @override
  bool operator ==(Object other) =>
      other is ReminderDate && other.day == day && other.en == en && other.bn == bn && other.own == own;

  @override
  int get hashCode => Object.hash(day, en, bn, own);

  @override
  String toString() => '$en ${day.toIso8601String().substring(0, 10)}';
}

/// One reminder's subject; the presentation writes it in the app's language.
sealed class ReminderMessage {
  const ReminderMessage();
}

/// The student's own next exam, [days] away (0: today, 1: tomorrow).
final class ExamAhead extends ReminderMessage {
  const ExamAhead(this.exam, this.days);
  final ReminderDate exam;
  final int days;
}

/// An exam to come that isn't known to be the student's.
final class ExamComing extends ReminderMessage {
  const ExamComing(this.exam);
  final ReminderDate exam;
}

/// The last day to apply, [days] away (0: today).
final class FormCloses extends ReminderMessage {
  const FormCloses(this.form, this.days);
  final ReminderDate form;
  final int days;
}

/// Practice, in one of a few wordings that say nothing of the student.
final class PracticeNow extends ReminderMessage {
  const PracticeNow(this.variant);
  final int variant;
  static const variants = 4;
}

/// [count] questions answered wrong still wait.
final class MistakesWait extends ReminderMessage {
  const MistakesWait(this.count);
  final int count;
}

/// Nothing answered today, and a streak of [days] would end.
final class StreakEnds extends ReminderMessage {
  const StreakEnds(this.days);
  final int days;
}

/// Three days or more without an answer.
final class ComeBack extends ReminderMessage {
  const ComeBack();
}

/// A message and its moment.
class PlannedReminder {
  const PlannedReminder(this.at, this.message);
  final DateTime at;
  final ReminderMessage message;
}

/// What the phone knows when the reminders are planned.
class ReminderFacts {
  const ReminderFacts({
    this.exams = const [],
    this.forms = const [],
    this.lastAnswered,
    this.streakDays = 0,
    this.studiedToday = false,
    this.mistakes = 0,
  });

  /// Exams to come, the ones that matter most first when two fall on one day.
  final List<ReminderDate> exams;

  /// Last days to apply, still to come.
  final List<ReminderDate> forms;
  final DateTime? lastAnswered;
  final int streakDays;
  final bool studiedToday;
  final int mistakes;
}

/// An exam is mentioned from this many days before, a form from this many.
const examWithinDays = 30;
const formWithinDays = 7;

/// How far ahead reminders come as often as chosen; after that one a day, for a student who doesn't open the app. Opening
/// it plans again. At most [planAtMost] in all: iOS keeps 64.
const planDays = 7;
const planAtMost = 60;

/// Of them, this many at least are kept for the one-a-day ones, so an hourly choice doesn't end in silence.
const planTail = 14;

/// The reminders from [now] on for [setting], in time order.
///
/// In a day of several: the exam, practice, the form, practice, and so on; the last says what can't wait (tomorrow's
/// exam, a streak about to end). On the day of the student's own exam there is one reminder only, in the morning. A
/// reminder within one step of the student's last answer is left out: they have just practised.
List<PlannedReminder> planReminders(ReminderSetting setting, ReminderFacts facts, DateTime now) {
  if (!setting.on) return const [];
  final plan = <PlannedReminder>[];
  final day = _DayPlanner(facts, now);
  final step = setting.frequency.hours;
  if (step == null) {
    for (var offset = 0; plan.length < planAtMost && offset <= planAtMost; offset++) {
      plan.addAll(day.once(offset, setting.time));
    }
    return plan;
  }
  final times = [for (final h in setting.frequency.hoursOfDay) ReminderTime(h, 0)];
  var offset = 0;
  for (; offset < planDays; offset++) {
    final some = day.several(offset, times, step);
    if (plan.length + some.length > planAtMost - planTail) break; // whole days only
    plan.addAll(some);
  }
  for (final end = offset + planAtMost; plan.length < planAtMost && offset < end; offset++) {
    plan.addAll(day.once(offset, ReminderTime.evening));
  }
  return plan;
}

class _DayPlanner {
  _DayPlanner(this.facts, this.now) : _turn = now.day; // not the same words first every time it is planned

  final ReminderFacts facts;
  final DateTime now;
  int _turn;

  ReminderMessage _practice() {
    final turn = _turn++;
    if (facts.mistakes > 0 && turn % 3 == 1) return MistakesWait(facts.mistakes);
    return PracticeNow(turn % PracticeNow.variants);
  }

  DateTime _at(int offset, ReminderTime time) =>
      DateTime(now.year, now.month, now.day + offset, time.hour, time.minute);

  /// The nearest of [dates] within [within] days of day [offset], and how many days away it is then. [todayToo]: whether
  /// one on that very day counts (someone else's exam of today must not hide the next one).
  (ReminderDate, int)? _next(
    List<ReminderDate> dates,
    int offset,
    int within, {
    bool Function(ReminderDate)? todayToo,
  }) {
    final date = DateTime(now.year, now.month, now.day + offset);
    final today = DateTime.utc(date.year, date.month, date.day);
    (ReminderDate, int)? best;
    for (final d in dates) {
      final days = d.day.difference(today).inDays;
      if (days < 0 || days > within || (days == 0 && !(todayToo?.call(d) ?? true))) continue;
      if (best == null || days < best.$2) best = (d, days);
    }
    return best;
  }

  (ReminderDate, int)? _nextExam(int offset) =>
      _next(facts.exams, offset, examWithinDays, todayToo: (exam) => exam.own);

  ReminderMessage? _exam((ReminderDate, int)? next) => switch (next) {
    null => null,
    (final exam, final days) when exam.own => ExamAhead(exam, days),
    (final exam, _) => ExamComing(exam),
  };

  ReminderMessage? _form((ReminderDate, int)? next) => next == null ? null : FormCloses(next.$1, next.$2);

  ReminderMessage? _comeBack(DateTime at) {
    final answered = facts.lastAnswered;
    return answered != null && at.difference(answered).inDays >= 3 ? const ComeBack() : null;
  }

  /// The day's only reminder: what presses most.
  List<PlannedReminder> once(int offset, ReminderTime time) {
    final at = _at(offset, time);
    if (!at.isAfter(now)) return const [];
    final exam = _nextExam(offset);
    final form = _next(facts.forms, offset, formWithinDays);
    final own = exam != null && exam.$1.own;
    if (own && exam.$2 == 0 && time.hour >= 12) return const []; // the exam is over
    final pressing = switch ((own ? exam.$2 : null, form?.$2)) {
      (final e?, _) when e <= 1 => _exam(exam),
      (_, final f?) when f <= 1 => _form(form),
      (final e?, _) when e <= 7 => _exam(exam),
      _ => switch (offset % 3) {
        0 => _exam(exam) ?? _form(form),
        1 => _form(form),
        _ => null,
      },
    };
    return [PlannedReminder(at, pressing ?? _comeBack(at) ?? _practice())];
  }

  /// A day of several, at [times], [step] hours apart.
  List<PlannedReminder> several(int offset, List<ReminderTime> times, int step) {
    final exam = _nextExam(offset);
    final form = _next(facts.forms, offset, formWithinDays);
    final examIn = exam != null && exam.$1.own ? exam.$2 : null;
    final answered = facts.lastAnswered;
    // the form's place: the third of the day, or the second of three; of two, the first, by turns with the exam
    final formAt = times.length > 3 ? 2 : times.length - 2;
    final formLeads = form != null && (form.$2 <= 1 || offset.isOdd || exam == null);
    return [
      for (final (i, time) in times.indexed)
        if (_at(offset, time) case final at
            when at.isAfter(now) &&
                (answered == null || !at.isBefore(answered.add(Duration(hours: step)))) &&
                !(examIn == 0 && (i > 0 || time.hour >= 12))) // in the exam hall, or after it
          PlannedReminder(
            at,
            _of(
                  offset: offset,
                  exam: exam,
                  form: form,
                  examIn: examIn,
                  last: i == times.length - 1,
                  asExam: i % 4 == 0 && !(formAt == 0 && i == 0 && formLeads),
                  asForm: i == formAt ? formAt > 0 || formLeads : i > 2 && i % 4 == 2,
                ) ??
                (i == 0 ? _comeBack(at) : null) ??
                _practice(),
          ),
    ];
  }

  ReminderMessage? _of({
    required int offset,
    required (ReminderDate, int)? exam,
    required (ReminderDate, int)? form,
    required int? examIn,
    required bool last,
    required bool asExam,
    required bool asForm,
  }) {
    if (examIn == 0) return _exam(exam);
    if (last) {
      if (examIn == 1) return _exam(exam);
      if (form?.$2 == 0) return _form(form);
      // whether it still stands another evening, nobody knows yet
      return offset == 0 && !facts.studiedToday && facts.streakDays > 0 ? StreakEnds(facts.streakDays) : null;
    }
    if (asExam) return _exam(exam);
    return asForm ? _form(form) : null;
  }
}
