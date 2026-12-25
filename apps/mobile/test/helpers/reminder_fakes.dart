import 'package:studyroom_course/features/reminders/data/reminder_scheduler.dart';
import 'package:studyroom_course/features/reminders/domain/reminder_time.dart';

/// The phone's notifications, faked (F059): permission answers [granted]; every schedule and cancel is recorded.
/// [onSchedule] can throw to fail one.
class FakeReminderScheduler implements ReminderScheduler {
  bool granted = true;

  /// What the phone's settings allow now ([notificationsAllowed]); a fresh grant turns it on.
  bool allowed = true;
  var allowedReads = 0;
  var permissionAsks = 0;
  final scheduled = <(ReminderTime, ReminderText)>[];
  var cancels = 0;
  void Function(ReminderTime time) onSchedule = (_) {};

  /// The time the phone would remind at now, or null (none scheduled since the last cancel).
  ReminderTime? active;

  @override
  Future<bool> requestPermission() async {
    permissionAsks++;
    if (granted) allowed = true;
    return granted;
  }

  @override
  Future<bool> notificationsAllowed() async {
    allowedReads++;
    return allowed;
  }

  @override
  Future<void> scheduleDaily(ReminderTime time, ReminderText text) async {
    onSchedule(time);
    scheduled.add((time, text));
    active = time;
  }

  @override
  Future<void> cancel() async {
    cancels++;
    active = null;
  }
}
