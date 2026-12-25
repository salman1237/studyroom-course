import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/app_database.dart';
import '../domain/reminder_time.dart';
import 'reminder_scheduler.dart';

/// The daily study reminder (FR-9.2, F059): its time, or null when off (the default). Kept as a preference of this
/// phone; the notification is scheduled again at every launch and language change ([resync]), so its words follow the
/// app's language and a reinstalled or updated app gets it back.
class ReminderController extends AsyncNotifier<ReminderTime?> {
  ReminderScheduler get _scheduler => ref.read(reminderSchedulerProvider);
  AppDatabase get _db => ref.read(appDatabaseProvider);

  @override
  Future<ReminderTime?> build() async {
    try {
      final saved = await _db.preference(Preference.reminderTime);
      return saved == null ? null : ReminderTime.parse(saved);
    } on Object {
      return null; // unreadable: off
    }
  }

  /// Turns the reminder on at [time]: asks the phone first; false (and nothing changes) when the student or the phone
  /// says no. Throws when it can't be scheduled or saved (then it is off again).
  Future<bool> turnOn(ReminderTime time, ReminderText text) async {
    if (!await _scheduler.requestPermission()) return false;
    await _set(time, text);
    return true;
  }

  /// A new time for a reminder that is on. Throws when it can't be scheduled or saved (the old time stays).
  Future<void> changeTime(ReminderTime time, ReminderText text) => _set(time, text);

  /// Off: the notification is cancelled first, so a failure never leaves a reminder that Settings shows as off.
  Future<void> turnOff() async {
    await _scheduler.cancel();
    await _db.clearPreference(Preference.reminderTime);
    state = const AsyncData(null);
  }

  /// Schedules the saved reminder again with [text] (launch, a language change). Best effort: nothing to say if it
  /// fails, the last schedule stays.
  Future<void> resync(ReminderText text) async {
    try {
      final time = await future;
      if (time != null) await _scheduler.scheduleDaily(time, text);
    } on Object {
      // keep the last schedule
    }
  }

  Future<void> _set(ReminderTime time, ReminderText text) async {
    final before = state.value;
    await _scheduler.scheduleDaily(time, text);
    try {
      await _db.setPreference(Preference.reminderTime, time.format());
    } on Object {
      // not saved: put the phone back as Settings will show it
      try {
        if (before == null) {
          await _scheduler.cancel();
        } else {
          await _scheduler.scheduleDaily(before, text);
        }
      } on Object {
        // nothing more to do
      }
      rethrow;
    }
    state = AsyncData(time);
  }
}

final reminderProvider = AsyncNotifierProvider<ReminderController, ReminderTime?>(
  ReminderController.new,
  retry: (_, _) => null,
);
