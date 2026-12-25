// F059: the daily reminder's setting (FR-9.2): off by default; on asks the phone first; saved on this phone; scheduled
// again with the app's words at launch. The phone's notifications are faked.
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/features/reminders/data/reminder_controller.dart';
import 'package:studyroom_course/features/reminders/data/reminder_scheduler.dart';
import 'package:studyroom_course/features/reminders/domain/reminder_time.dart';

import '../../helpers/reminder_fakes.dart';

const ReminderText en = (title: 'Time to study', body: 'body', channel: 'Study reminder', channelDescription: 'd');
const ReminderText bn = (title: 'পড়ার সময় হয়েছে', body: 'b', channel: 'c', channelDescription: 'd');

/// A database whose preference writes fail once [broken] is set.
class _Db extends AppDatabase {
  _Db() : super(NativeDatabase.memory());

  bool broken = false;

  @override
  Future<void> setPreference(Preference key, String value) =>
      broken ? Future.error(StateError('disk full')) : super.setPreference(key, value);
}

void main() {
  late _Db db;
  late FakeReminderScheduler phone;

  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    db = _Db();
    phone = FakeReminderScheduler();
  });

  ProviderContainer app() {
    final c = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(db), reminderSchedulerProvider.overrideWithValue(phone)],
    );
    addTearDown(() async {
      c.dispose();
      await db.close();
    });
    return c;
  }

  ReminderController controller(ProviderContainer c) => c.read(reminderProvider.notifier);

  test('off by default: nothing asked, nothing scheduled', () async {
    final c = app();
    expect(await c.read(reminderProvider.future), isNull);
    expect(phone.permissionAsks, 0);
    expect(phone.scheduled, isEmpty);
  });

  test('on: asks the phone, schedules it daily with the words given, saves the time', () async {
    final c = app();
    await c.read(reminderProvider.future);
    expect(await controller(c).turnOn(ReminderTime.evening, en), isTrue);
    expect(phone.permissionAsks, 1);
    expect(phone.scheduled.single, (ReminderTime.evening, en));
    expect(c.read(reminderProvider).value, ReminderTime.evening);
    expect(await db.preference(Preference.reminderTime), '20:00');
  });

  test('the phone says no: false, nothing scheduled or saved, still off', () async {
    phone.granted = false;
    final c = app();
    await c.read(reminderProvider.future);
    expect(await controller(c).turnOn(ReminderTime.evening, en), isFalse);
    expect(phone.scheduled, isEmpty);
    expect(await db.preference(Preference.reminderTime), isNull);
    expect(c.read(reminderProvider).value, isNull);
  });

  test('a new time replaces the old one; off cancels it and forgets the time', () async {
    final c = app();
    await c.read(reminderProvider.future);
    await controller(c).turnOn(ReminderTime.evening, en);
    await controller(c).changeTime(const ReminderTime(6, 30), en);
    expect(phone.active, const ReminderTime(6, 30));
    expect(await db.preference(Preference.reminderTime), '06:30');
    await controller(c).turnOff();
    expect((phone.cancels, phone.active), (1, null));
    expect(await db.preference(Preference.reminderTime), isNull);
    expect(c.read(reminderProvider).value, isNull);
  });

  test("on, but the time can't be saved: the phone is put back to no reminder, and it throws", () async {
    final c = app();
    await c.read(reminderProvider.future);
    db.broken = true;
    await expectLater(controller(c).turnOn(ReminderTime.evening, en), throwsStateError);
    expect(phone.active, isNull, reason: 'Settings shows it off, so the phone must not remind');
    expect(c.read(reminderProvider).value, isNull);
  });

  test("a new time that can't be saved: the old time is scheduled again, and it throws", () async {
    final c = app();
    await c.read(reminderProvider.future);
    await controller(c).turnOn(ReminderTime.evening, en);
    db.broken = true;
    await expectLater(controller(c).changeTime(const ReminderTime(7, 0), en), throwsStateError);
    expect(phone.active, ReminderTime.evening);
    expect(c.read(reminderProvider).value, ReminderTime.evening);
  });

  test("a schedule that fails: it throws and nothing is saved", () async {
    phone.onSchedule = (_) => throw StateError('no alarms');
    final c = app();
    await c.read(reminderProvider.future);
    await expectLater(controller(c).turnOn(ReminderTime.evening, en), throwsStateError);
    expect(await db.preference(Preference.reminderTime), isNull);
  });

  test('launch: a saved reminder is scheduled again with the words of the app language; none, nothing', () async {
    await db.setPreference(Preference.reminderTime, '21:15');
    final c = app();
    await controller(c).resync(bn);
    expect(phone.scheduled.single, (const ReminderTime(21, 15), bn));
    expect(phone.permissionAsks, 0, reason: 'never asked at launch');
  });

  test('nothing saved: resync schedules nothing; a damaged value reads as off', () async {
    final c = app();
    await controller(c).resync(en);
    expect(phone.scheduled, isEmpty);
    await db.setPreference(Preference.reminderTime, 'soon');
    c.invalidate(reminderProvider);
    expect(await c.read(reminderProvider.future), isNull);
  });

  test('resync is best effort: a failing schedule throws nothing', () async {
    await db.setPreference(Preference.reminderTime, '21:15');
    phone.onSchedule = (_) => throw StateError('no alarms');
    final c = app();
    await controller(c).resync(en);
  });
}
