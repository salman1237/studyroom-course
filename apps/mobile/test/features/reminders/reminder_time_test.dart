// F059: the reminder time as saved in Settings.
import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/features/reminders/domain/reminder_time.dart';

void main() {
  test('saved as HH:MM and read back', () {
    expect(const ReminderTime(7, 5).format(), '07:05');
    expect(ReminderTime.evening.format(), '20:00');
    expect(ReminderTime.parse('07:05'), const ReminderTime(7, 5));
    expect(ReminderTime.parse('23:59'), const ReminderTime(23, 59));
    expect(ReminderTime.parse('00:00'), const ReminderTime(0, 0));
  });

  test('anything else reads as no reminder', () {
    for (final bad in ['', '7:05', '24:00', '12:60', 'on', '20:00:00', ' 20:00']) {
      expect(ReminderTime.parse(bad), isNull, reason: bad);
    }
  });
}
