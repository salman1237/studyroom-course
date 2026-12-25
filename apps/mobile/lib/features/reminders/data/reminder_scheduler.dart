import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../domain/reminder_time.dart';

/// The words of the reminder, in the app's language when it is scheduled. Nothing about the student (Rule B).
typedef ReminderText = ({String title, String body, String channel, String channelDescription});

/// The phone's notifications for the daily study reminder (FR-9.2, F059). One notification, rescheduled whenever the
/// time or the app language changes. Faked in tests.
abstract interface class ReminderScheduler {
  /// Asks the phone for permission to notify (Android 13+, iOS) and says whether it is granted. Older Android: true.
  Future<bool> requestPermission();

  /// Whether a reminder would show now: false when the student has since turned this app's notifications off, or
  /// blocked the reminder's channel, in the phone's settings. True when the phone can't say.
  Future<bool> notificationsAllowed();

  /// The reminder every day at [time], local (daylight saving included), replacing any earlier one. Inexact on
  /// Android (no exact-alarm permission, Q-30): it may come a few minutes late.
  Future<void> scheduleDaily(ReminderTime time, ReminderText text);

  Future<void> cancel();
}

/// [ReminderScheduler] on flutter_local_notifications 23 (+ timezone, flutter_timezone; approved by the human,
/// 2026-12-25, Q-30). Set up on first use: the time zone database, the phone's zone (Asia/Dhaka if it can't be read,
/// where the course's students are), then the plugin.
class PluginReminderScheduler implements ReminderScheduler {
  PluginReminderScheduler([FlutterLocalNotificationsPlugin? plugin])
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const _id = 1;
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
        // asked for in Settings when the student turns the reminder on, never at launch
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
  Future<void> scheduleDaily(ReminderTime time, ReminderText text) async {
    await _setUp();
    await _plugin.zonedSchedule(
      id: _id,
      title: text.title,
      body: text.body,
      scheduledDate: nextReminder(tz.TZDateTime.now(tz.local), time),
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _channel,
          text.channel,
          channelDescription: text.channelDescription,
          category: AndroidNotificationCategory.reminder,
        ),
        iOS: const DarwinNotificationDetails(),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time, // then every day at that time
    );
  }

  @override
  Future<void> cancel() async {
    await _setUp();
    await _plugin.cancel(id: _id);
  }
}

/// The first [time] after [now], in [now]'s zone: later today, else tomorrow. A time that a daylight-saving change
/// skips falls where the zone puts it.
tz.TZDateTime nextReminder(tz.TZDateTime now, ReminderTime time) {
  var at = tz.TZDateTime(now.location, now.year, now.month, now.day, time.hour, time.minute);
  if (!at.isAfter(now)) at = tz.TZDateTime(now.location, now.year, now.month, now.day + 1, time.hour, time.minute);
  return at;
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
