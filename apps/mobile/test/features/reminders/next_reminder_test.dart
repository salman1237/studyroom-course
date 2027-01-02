// F059, F127: what is handed to the phone's notifications: each reminder once, at its local time in the phone's zone
// (across midnight, the year's end and a daylight-saving change), in place of the earlier plan. The plugin is faked.
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/features/reminders/data/reminder_scheduler.dart';
import 'package:timezone/timezone.dart' as tz;

typedef _Set = ({int id, String title, tz.TZDateTime at, int? shownForMs, DateTimeComponents? repeats});

/// The plugin: what is pending, in order of the calls.
class _Plugin implements FlutterLocalNotificationsPlugin {
  final pending = <int, _Set>{};
  final calls = <String>[];

  /// Throws at this many schedules from now: the app killed midway.
  int? dieAfter;

  @override
  Future<bool?> initialize({
    required InitializationSettings settings,
    DidReceiveNotificationResponseCallback? onDidReceiveNotificationResponse,
    DidReceiveBackgroundNotificationResponseCallback? onDidReceiveBackgroundNotificationResponse,
  }) async => true;

  @override
  Future<void> zonedSchedule({
    required int id,
    required tz.TZDateTime scheduledDate,
    required NotificationDetails notificationDetails,
    required AndroidScheduleMode androidScheduleMode,
    String? title,
    String? body,
    String? payload,
    DateTimeComponents? matchDateTimeComponents,
  }) async {
    if (dieAfter case final n?) {
      if (n == 0) throw StateError('killed');
      dieAfter = n - 1;
    }
    calls.add('set $id');
    pending[id] = (
      id: id,
      title: title!,
      at: scheduledDate,
      shownForMs: notificationDetails.android!.timeoutAfter,
      repeats: matchDateTimeComponents,
    );
  }

  @override
  Future<List<PendingNotificationRequest>> pendingNotificationRequests() async => [
    for (final p in pending.values) PendingNotificationRequest(p.id, p.title, '', null),
  ];

  @override
  Future<void> cancel({required int id, String? tag}) async {
    calls.add('cancel $id');
    pending.remove(id);
  }

  @override
  Future<void> cancelAllPendingNotifications() async => pending.clear();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Plugin plugin;
  late PluginReminderScheduler phone;
  final ReminderWords words = (note: (_) => (title: '', body: ''), channel: 'c', channelDescription: 'd');

  void zone(String name) => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('flutter_timezone'),
    (call) async => name,
  );

  setUp(() {
    plugin = _Plugin();
    phone = PluginReminderScheduler(plugin);
  });

  List<(DateTime, ReminderNote)> notes(List<DateTime> times) => [
    for (final (i, t) in times.indexed) (t, (title: 'n$i', body: 'b')),
  ];

  test("each once, at its local time in Dhaka; none repeats; each leaves when the next comes", () async {
    zone('Asia/Dhaka');
    await phone.schedule(notes([DateTime(2026, 12, 31, 21), DateTime(2027, 1, 1, 9), DateTime(2027, 1, 1, 12)]), words);
    final set = plugin.pending.values.toList();
    expect(
      [for (final p in set) p.at.toUtc()],
      [
        DateTime.utc(2026, 12, 31, 15), DateTime.utc(2027, 1, 1, 3), DateTime.utc(2027, 1, 1, 6), //
      ],
    );
    expect([for (final p in set) p.repeats], everyElement(isNull), reason: 'a repeating one would start today');
    expect([for (final p in set) p.shownForMs], [12 * 3600 * 1000, 3 * 3600 * 1000, null]);
  });

  test('a new plan takes the place of the old one, and of the repeating one of before F127', () async {
    plugin.pending[1] = (
      id: 1,
      title: 'old daily',
      at: tz.TZDateTime.utc(2026),
      shownForMs: null,
      repeats: DateTimeComponents.time,
    );
    await phone.schedule(notes([for (var h = 9; h <= 21; h += 3) DateTime(2027, 1, 2, h)]), words);
    expect(plugin.pending.keys, [2, 3, 4, 5, 6]);
    await phone.schedule(notes([DateTime(2027, 1, 3, 9)]), words);
    expect(plugin.pending.keys, [2]);
    await phone.cancel();
    expect(plugin.pending, isEmpty);
  });

  test('killed midway: the phone still has reminders, the new ones so far and the old', () async {
    await phone.schedule(notes([for (var h = 9; h <= 21; h += 3) DateTime(2027, 1, 2, h)]), words);
    plugin.dieAfter = 2;
    await expectLater(
      phone.schedule(notes([for (var h = 9; h <= 21; h += 3) DateTime(2027, 1, 3, h)]), words),
      throwsStateError,
    );
    expect(plugin.pending, hasLength(5));
  });

  test('a zone with daylight saving keeps the wall-clock time across the change', () async {
    zone('Europe/London'); // clocks go forward on 28 March 2027 at 01:00
    await phone.schedule(notes([DateTime(2027, 3, 27, 21), DateTime(2027, 3, 28, 9)]), words);
    final [before, after] = plugin.pending.values.map((p) => p.at).toList();
    expect((before.hour, before.timeZoneOffset), (21, Duration.zero));
    expect((after.hour, after.timeZoneOffset), (9, const Duration(hours: 1)));
  });
}
