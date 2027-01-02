import 'package:studyroom_course/features/reminders/data/reminder_scheduler.dart';

/// One plan handed to the phone: the reminders and the words of the channel.
typedef FakePlan = ({List<(DateTime, ReminderNote)> notes, String channel});

/// The phone's notifications, faked (F059, F127): permission answers [granted]; every plan and cancel is recorded.
/// [onSchedule] can throw to fail one.
class FakeReminderScheduler implements ReminderScheduler {
  bool granted = true;

  /// What the phone's settings allow now ([notificationsAllowed]); a fresh grant turns it on.
  bool allowed = true;
  var allowedReads = 0;
  var permissionAsks = 0;
  final plans = <FakePlan>[];
  var cancels = 0;
  void Function() onSchedule = () {};

  /// The plan the phone follows now, or null (none since the last cancel).
  FakePlan? active;

  /// The times of the active plan's reminders.
  List<DateTime> get times => [for (final (at, _) in active?.notes ?? const <(DateTime, ReminderNote)>[]) at];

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
  Future<void> schedule(List<(DateTime, ReminderNote)> notes, ReminderWords words) async {
    onSchedule();
    active = (notes: notes, channel: words.channel);
    plans.add(active!);
  }

  @override
  Future<bool> planned() async => active?.notes.isNotEmpty ?? false;

  @override
  Future<void> cancel() async {
    cancels++;
    active = null;
  }
}
