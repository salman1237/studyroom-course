import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../domain/reminder_plan.dart';

/// A notification's words, in the app's language when it is scheduled.
typedef ReminderNote = ({String title, String body});

/// How the presentation writes each message, and the Android channel's names.
typedef ReminderWords = ({
  ReminderNote Function(ReminderMessage message) note,
  String channel,
  String channelDescription,
});

/// The phone's notifications for the study reminders (FR-9.2, F059, F127): all of them planned ahead on the phone, and
/// planned again whenever something they speak of changes. Faked in tests.
abstract interface class ReminderScheduler {
  /// Asks the phone for permission to notify (Android 13+, iOS) and says whether it is granted. Older Android: true.
  Future<bool> requestPermission();

  /// Whether a reminder would show now: false when the student has since turned this app's notifications off, or
  /// blocked the reminder's channel, in the phone's settings. True when the phone can't say.
  Future<bool> notificationsAllowed();

  /// Exactly these reminders, at their local times, in place of every earlier one. Each leaves the phone when the next
  /// one comes, so they never pile up. Inexact on Android (no exact-alarm permission, Q-30): a few minutes late at
  /// most.
  Future<void> schedule(List<(DateTime, ReminderNote)> notes, ReminderWords words);

  /// Whether any reminder is planned on the phone now.
  Future<bool> planned();

  Future<void> cancel();
}

/// [ReminderScheduler] on flutter_local_notifications 23 (+ timezone, flutter_timezone; approved by the human,
/// 2026-12-25, Q-30). Set up on first use: the time zone database, the phone's zone (Asia/Dhaka if it can't be read,
/// where the course's students are), then the plugin.
class PluginReminderScheduler implements ReminderScheduler {
  PluginReminderScheduler([FlutterLocalNotificationsPlugin? plugin])
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  /// The reminders are numbered from here; 1 was the repeating daily one of before F127.
  static const _firstId = 2;
  static const _channel = 'study_reminder';
  static const _fallbackZone = 'Asia/Dhaka';

  final FlutterLocalNotificationsPlugin _plugin;
  Future<void>? _ready;

  Future<void> _setUp() => _ready ??= () async {
    tz_data.initializeTimeZones();
    try {
      tz.setLocalLocation(tz.getLocation((await FlutterTimezone.getLocalTimezone()).identifier));
    } on Object {
      tz.setLocalLocation(tz.getLocation(_fallbackZone));
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        // the logo in one colour (res/drawable/ic_stat_reminder.xml); tapping the notification opens the app
        android: AndroidInitializationSettings('ic_stat_reminder'),
        // asked for once after the introduction, and when the student turns the reminders on (D-099)
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
  }();

  @override
  Future<bool> requestPermission() async {
    await _setUp();
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) return await android.requestNotificationsPermission() ?? true;
    final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    if (ios != null) return await ios.requestPermissions(alert: true, sound: true) ?? false;
    return false;
  }

  @override
  Future<bool> notificationsAllowed() async {
    await _setUp();
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) {
      if (await android.areNotificationsEnabled() == false) return false;
      final channels = await android.getNotificationChannels() ?? const <AndroidNotificationChannel>[];
      return !channels.any((c) => c.id == _channel && c.importance == Importance.none);
    }
    final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    if (ios != null) return (await ios.checkPermissions())?.isEnabled ?? true;
    return true;
  }

  @override
  Future<void> schedule(List<(DateTime, ReminderNote)> notes, ReminderWords words) async {
    await _setUp();
    // Written over the old ones first, the rest taken away after: killed midway, the phone still has reminders. Dated
    // ones only: a repeating one (`matchDateTimeComponents`) starts today whatever date it is given.
    for (final (i, (at, note)) in notes.indexed) {
      final next = i + 1 < notes.length ? notes[i + 1].$1 : null;
      await _plugin.zonedSchedule(
        id: _firstId + i,
        title: note.title,
        body: note.body,
        scheduledDate: tz.TZDateTime(tz.local, at.year, at.month, at.day, at.hour, at.minute),
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _channel,
            words.channel,
            channelDescription: words.channelDescription,
            category: AndroidNotificationCategory.reminder,
            timeoutAfter: next?.difference(at).inMilliseconds,
          ),
          iOS: const DarwinNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
    for (final old in await _plugin.pendingNotificationRequests()) {
      if (old.id < _firstId || old.id >= _firstId + notes.length) await _plugin.cancel(id: old.id);
    }
  }

  @override
  Future<bool> planned() async {
    await _setUp();
    return (await _plugin.pendingNotificationRequests()).any((r) => r.id >= _firstId);
  }

  @override
  Future<void> cancel() async {
    await _setUp();
    await _plugin.cancelAllPendingNotifications();
  }
}

final reminderSchedulerProvider = Provider<ReminderScheduler>((ref) => PluginReminderScheduler());

/// Whether a reminder would show now ([ReminderScheduler.notificationsAllowed]). Read again when Settings asks (on
/// opening, after turning the reminder on, and when the app comes back from the phone's settings). Unknown: allowed.
final notificationsAllowedProvider = FutureProvider.autoDispose<bool>((ref) async {
  try {
    return await ref.watch(reminderSchedulerProvider).notificationsAllowed();
  } on Object {
    return true;
  }
}, retry: (_, _) => null);
