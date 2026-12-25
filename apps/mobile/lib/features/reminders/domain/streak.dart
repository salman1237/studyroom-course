/// The study streak (FR-17, F059, Q-30 ASSUMED): consecutive local days with at least one answered question (a mock or
/// a drill answer with a choice). Today counts once the student answers; until then a streak that ran to yesterday
/// still stands ("answer today to keep it"). Pure: the caller gives local times and today's local date.
library;

/// A streak as Course home shows it.
class Streak {
  const Streak({required this.days, required this.studiedToday});

  static const none = Streak(days: 0, studiedToday: false);

  /// Consecutive days, ending today or yesterday; 0 when the last answer is older.
  final int days;

  /// An answer today already counts it.
  final bool studiedToday;

  @override
  bool operator ==(Object other) => other is Streak && other.days == days && other.studiedToday == studiedToday;

  @override
  int get hashCode => Object.hash(days, studiedToday);

  @override
  String toString() => 'Streak($days, today: $studiedToday)';
}

/// The streak of the [answeredAt] times (local; any order, repeats fine) as of [today] (its date is used, local).
/// Times after today (a clock moved back since) count as today.
Streak streakOf(Iterable<DateTime> answeredAt, DateTime today) {
  final todayDay = _day(today);
  final days = <DateTime>{
    for (final t in answeredAt)
      if (_day(t).isAfter(todayDay)) todayDay else _day(t),
  };
  final studiedToday = days.contains(todayDay);
  var day = studiedToday ? todayDay : _previous(todayDay);
  var count = 0;
  while (days.contains(day)) {
    count++;
    day = _previous(day);
  }
  return Streak(days: count, studiedToday: studiedToday);
}

/// Midnight of [t]'s local date, as a UTC date so day steps never meet a daylight-saving gap.
DateTime _day(DateTime t) => DateTime.utc(t.year, t.month, t.day);

DateTime _previous(DateTime day) => DateTime.utc(day.year, day.month, day.day - 1);
