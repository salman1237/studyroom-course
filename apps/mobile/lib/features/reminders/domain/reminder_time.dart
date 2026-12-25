/// The time of day of the daily study reminder (FR-9.2, F059), as saved in Settings ("20:00"). Pure.
library;

class ReminderTime {
  const ReminderTime(this.hour, this.minute)
    : assert(hour >= 0 && hour < 24, 'hour'),
      assert(minute >= 0 && minute < 60, 'minute');

  /// The time offered when the reminder is first turned on: 8 in the evening.
  static const evening = ReminderTime(20, 0);

  final int hour;
  final int minute;

  /// "20:00" back to a time; null for anything else (a damaged or older value: the reminder reads as off).
  static ReminderTime? parse(String saved) {
    final match = RegExp(r'^(\d{2}):(\d{2})$').firstMatch(saved);
    if (match == null) return null;
    final hour = int.parse(match[1]!);
    final minute = int.parse(match[2]!);
    if (hour > 23 || minute > 59) return null;
    return ReminderTime(hour, minute);
  }

  String format() => '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  @override
  bool operator ==(Object other) => other is ReminderTime && other.hour == hour && other.minute == minute;

  @override
  int get hashCode => Object.hash(hour, minute);

  @override
  String toString() => 'ReminderTime(${format()})';
}
