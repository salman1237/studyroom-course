// F059: when the daily reminder first comes, in the phone's time zone (daylight saving included).
import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/features/reminders/data/reminder_scheduler.dart';
import 'package:studyroom_course/features/reminders/domain/reminder_time.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

void main() {
  setUpAll(tz_data.initializeTimeZones);

  test('later today when the time is still ahead, else tomorrow (Dhaka)', () {
    final dhaka = tz.getLocation('Asia/Dhaka');
    final morning = tz.TZDateTime(dhaka, 2026, 12, 25, 9, 15);
    expect(nextReminder(morning, ReminderTime.evening), tz.TZDateTime(dhaka, 2026, 12, 25, 20));
    final late = tz.TZDateTime(dhaka, 2026, 12, 25, 20, 0, 0, 1);
    expect(nextReminder(late, ReminderTime.evening), tz.TZDateTime(dhaka, 2026, 12, 26, 20));
    final exactly = tz.TZDateTime(dhaka, 2026, 12, 25, 20);
    expect(nextReminder(exactly, ReminderTime.evening), tz.TZDateTime(dhaka, 2026, 12, 26, 20), reason: 'not now');
  });

  test('across a month and year end', () {
    final dhaka = tz.getLocation('Asia/Dhaka');
    expect(
      nextReminder(tz.TZDateTime(dhaka, 2026, 12, 31, 23), const ReminderTime(7, 0)),
      tz.TZDateTime(dhaka, 2027, 1, 1, 7),
    );
  });

  test('a zone with daylight saving keeps the wall-clock time across the change', () {
    final london = tz.getLocation('Europe/London');
    final before = tz.TZDateTime(london, 2027, 3, 27, 21); // clocks go forward on the 28th at 01:00
    final next = nextReminder(before, ReminderTime.evening);
    expect((next.year, next.month, next.day, next.hour, next.minute), (2027, 3, 28, 20, 0));
    expect(next.timeZoneOffset, const Duration(hours: 1));
  });
}
