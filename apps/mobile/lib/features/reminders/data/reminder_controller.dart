import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/app_database.dart';
import '../../../core/db/preference_revision.dart';
import '../../course_home/data/course_home_data.dart';
import '../domain/reminder_plan.dart';
import '../domain/reminder_time.dart';
import 'reminder_facts.dart';
import 'reminder_scheduler.dart';

/// The study reminders (FR-9.2, F059, F127): how often, every three hours from the first launch until the student says
/// otherwise. Kept as preferences of this phone. The reminders are planned ahead on the phone and planned again at every
/// launch, when the app is left, when the guide arrives and when the language changes ([resync]), so they speak of what
/// is true then.
class ReminderController extends AsyncNotifier<ReminderSetting> {
  ReminderScheduler get _scheduler => ref.read(reminderSchedulerProvider);
  AppDatabase get _db => ref.read(appDatabaseProvider);

  /// One change or plan at a time, each reading the setting when its turn comes: a plan begun before "off" must not
  /// bring the reminders back after it.
  Future<void> _last = Future.value();

  Future<T> _inTurn<T>(Future<T> Function() job) {
    final done = _last.then((_) => job());
    _last = done.then((_) {}, onError: (Object _) {});
    return done;
  }

  @override
  Future<ReminderSetting> build() async {
    ref.watch(preferenceRevisionProvider); // it may come back with the account (F134)
    try {
      final saved = await _db.preference(Preference.reminderFrequency);
      final time = switch (await _db.preference(Preference.reminderTime)) {
        final text? => ReminderTime.parse(text),
        null => null,
      };
      final frequency = saved == null ? null : ReminderFrequency.parse(saved);
      if (frequency != null) return ReminderSetting(frequency, time: time ?? ReminderTime.evening);
      // from before F127: a daily reminder the student had turned on stays as it was
      return time == null ? ReminderSetting.byDefault : ReminderSetting(ReminderFrequency.daily, time: time);
    } on Object {
      return const ReminderSetting(ReminderFrequency.off); // unreadable: nothing is sent that couldn't be turned off
    }
  }

  /// The first start after the introduction: asks the phone for permission, once ever, while the reminders are on (the
  /// human, 2027-01-02), then plans them. A no leaves the setting on and Settings says what blocks it.
  Future<void> start(ReminderWords words) async {
    try {
      if ((await future).on && await _db.preference(Preference.reminderAsked) == null) {
        await _db.setPreference(Preference.reminderAsked, 'yes');
        await _scheduler.requestPermission();
      }
    } on Object {
      // not asked now: Settings asks when the student touches the switch
    }
    await resync(words);
  }

  /// A new [setting]. Turning the reminders on asks the phone first: false (and nothing changes) when it says no.
  /// Throws when they can't be planned or saved; then the old setting stays.
  Future<bool> set(ReminderSetting setting, ReminderWords words) => _inTurn(() async {
    final before = await future;
    if (setting.on && !before.on && !await _scheduler.requestPermission()) return false;
    await _plan(setting, words);
    try {
      await _db.setPreference(Preference.reminderTime, setting.time.format());
      await _db.setPreference(Preference.reminderFrequency, setting.frequency.name);
    } on Object {
      try {
        await _plan(before, words); // not saved: the phone back to what Settings will show
      } on Object {
        // nothing more to do
      }
      rethrow;
    }
    state = AsyncData(setting);
    return true;
  });

  /// Plans the reminders again with [words]. Best effort: when it fails the last plan stays. It stays too while the
  /// guide or the target is still on its way: the app opened and left at once must not lose "exam tomorrow".
  Future<void> resync(ReminderWords words) async {
    try {
      await _inTurn(() async {
        final setting = await future;
        if (setting.on && reminderFactsComing(ref) && await _scheduler.planned()) return;
        await _plan(setting, words);
      });
    } on Object {
      // keep the last plan
    }
  }

  Future<void> _plan(ReminderSetting setting, ReminderWords words) async {
    if (!setting.on) return _scheduler.cancel();
    final facts = await reminderFacts(ref);
    final plan = planReminders(setting, facts, ref.read(homeClockProvider)().toLocal());
    await _scheduler.schedule([for (final p in plan) (p.at, words.note(p.message))], words);
  }
}

final reminderProvider = AsyncNotifierProvider<ReminderController, ReminderSetting>(
  ReminderController.new,
  retry: (_, _) => null,
);
