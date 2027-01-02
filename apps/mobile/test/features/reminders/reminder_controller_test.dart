// F059, F127: the reminders' setting (FR-9.2): every three hours by default; the phone is asked once; saved on this
// phone; planned again with the app's words, the guide's dates and the student's answers. The notifications are faked.
import 'dart:async';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/features/reminders/data/reminder_controller.dart';
import 'package:studyroom_course/features/reminders/data/reminder_scheduler.dart';
import 'package:studyroom_course/features/reminders/domain/reminder_plan.dart';
import 'package:studyroom_course/features/reminders/domain/reminder_time.dart';
import 'package:studyroom_course/core/auth/session.dart';
import 'package:studyroom_course/features/course_home/data/course_home_data.dart';
import 'package:studyroom_course/features/onboarding/data/target_controller.dart';
import 'package:studyroom_course/features/universities/data/guide_repository.dart';

import '../../helpers/exam_fakes.dart';
import '../../helpers/guide_fakes.dart';
import '../../helpers/reminder_fakes.dart';

/// Words that only say which message and which language.
ReminderWords words(String language) => (
  note: (m) => (title: '$language ${m.runtimeType}', body: 'b'),
  channel: '$language channel',
  channelDescription: 'd',
);

/// A database whose preference writes fail once [broken] is set.
class _Db extends AppDatabase {
  _Db() : super(NativeDatabase.memory());

  bool broken = false;
  bool unreadable = false;

  @override
  Future<String?> preference(Preference key) =>
      unreadable ? Future.error(StateError('unreadable')) : super.preference(key);

  @override
  Future<void> setPreference(Preference key, String value) =>
      broken ? Future.error(StateError('disk full')) : super.setPreference(key, value);
}

class _SignedIn extends SessionController {
  @override
  Future<Session> build() async => const SignedOut();
}

class _Target extends TargetController {
  @override
  Future<String?> build() async => null;
}

void main() {
  late _Db db;
  late FakeReminderScheduler phone;

  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    db = _Db();
    phone = FakeReminderScheduler();
  });

  ProviderContainer app({GuideRepository? guide}) {
    final c = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        reminderSchedulerProvider.overrideWithValue(phone),
        homeClockProvider.overrideWithValue(() => DateTime(2027, 1, 2, 8)),
        sessionProvider.overrideWith(_SignedIn.new),
        targetProvider.overrideWith(_Target.new),
        guideRepositoryProvider.overrideWithValue(
          guide ??
              FakeGuideRepository.of(
                guideJson([
                  university(
                    'JU',
                    extra: {
                      'sources': [source('s1'), source('circ')],
                      'units': [unit('D', closes: '2027-01-05', exam: '2027-01-10')],
                    },
                  ),
                ]),
              ),
        ),
      ],
    );
    addTearDown(() async {
      c.dispose();
      await db.close();
    });
    return c;
  }

  ReminderController controller(ProviderContainer c) => c.read(reminderProvider.notifier);

  const daily = ReminderSetting(ReminderFrequency.daily, time: ReminderTime(6, 30));
  const off = ReminderSetting(ReminderFrequency.off);

  test('on every three hours by default; only reading it asks and plans nothing', () async {
    final c = app();
    expect(await c.read(reminderProvider.future), ReminderSetting.byDefault);
    expect((phone.permissionAsks, phone.plans.length), (0, 0));
  });

  test('the first start asks the phone once ever, then plans the days', () async {
    final c = app();
    await controller(c).start(words('en'));
    expect(phone.permissionAsks, 1);
    expect(
      [for (final t in phone.times.take(3)) t],
      [
        DateTime(2027, 1, 2, 9), DateTime(2027, 1, 2, 12), DateTime(2027, 1, 2, 15), //
      ],
    );
    await controller(c).start(words('en'));
    expect((phone.permissionAsks, phone.plans.length), (1, 2));
  });

  test(
    'the phone says no at the first start: still planned and on, Settings tells what blocks it; not asked again',
    () async {
      phone.granted = false;
      final c = app();
      await controller(c).start(words('en'));
      await controller(c).start(words('en'));
      expect((phone.permissionAsks, c.read(reminderProvider).value), (1, ReminderSetting.byDefault));
    },
  );

  test('a new choice is planned and saved; off cancels it all and is remembered', () async {
    final c = app();
    expect(await controller(c).set(daily, words('en')), isTrue);
    expect(phone.permissionAsks, 0, reason: 'they were on already');
    expect(phone.times.first, DateTime(2027, 1, 3, 6, 30));
    expect(await db.preference(Preference.reminderFrequency), 'daily');
    expect(await db.preference(Preference.reminderTime), '06:30');
    expect(await controller(c).set(off, words('en')), isTrue);
    expect((phone.cancels, phone.active), (1, null));
    c.invalidate(reminderProvider);
    expect((await c.read(reminderProvider.future)).on, isFalse);
    await controller(c).start(words('en'));
    expect((phone.permissionAsks, phone.active), (0, null), reason: 'off: nothing asked, nothing planned');
  });

  test('on again asks the phone; a no changes nothing', () async {
    final c = app();
    await controller(c).set(off, words('en'));
    phone.granted = false;
    expect(await controller(c).set(ReminderSetting.byDefault, words('en')), isFalse);
    expect((phone.permissionAsks, phone.active, c.read(reminderProvider).value!.on), (1, null, false));
    expect(await db.preference(Preference.reminderFrequency), 'off');
  });

  test("a change that can't be saved: the phone is put back to the old one, and it throws", () async {
    final c = app();
    await controller(c).set(daily, words('en'));
    db.broken = true;
    await expectLater(controller(c).set(ReminderSetting.byDefault, words('en')), throwsStateError);
    expect(phone.times.first, DateTime(2027, 1, 3, 6, 30));
    expect(c.read(reminderProvider).value, daily);
    await expectLater(controller(c).set(off, words('en')), throwsStateError);
    expect(phone.active, isNotNull, reason: 'Settings shows it on, so the phone must remind');
  });

  test('a plan that fails: it throws and nothing is saved', () async {
    phone.onSchedule = () => throw StateError('no alarms');
    final c = app();
    await expectLater(controller(c).set(daily, words('en')), throwsStateError);
    expect(await db.preference(Preference.reminderFrequency), isNull);
  });

  test('from before F127: a daily reminder the student had chosen stays as it was', () async {
    await db.setPreference(Preference.reminderTime, '21:15');
    final c = app();
    await controller(c).resync(words('bn'));
    expect(c.read(reminderProvider).value, const ReminderSetting(ReminderFrequency.daily, time: ReminderTime(21, 15)));
    expect(phone.times.first, DateTime(2027, 1, 2, 21, 15));
    expect(phone.active!.notes.first.$2.title, startsWith('bn '));
    expect(phone.active!.channel, 'bn channel');
  });

  test('a damaged value reads as the default; a store that cannot be read as off', () async {
    await db.setPreference(Preference.reminderTime, 'soon');
    await db.setPreference(Preference.reminderFrequency, 'often');
    final c = app();
    expect(await c.read(reminderProvider.future), ReminderSetting.byDefault);
    db.unreadable = true;
    c.invalidate(reminderProvider);
    expect((await c.read(reminderProvider.future)).on, isFalse);
  });

  test('resync is best effort: a failing plan throws nothing, and the next one still runs', () async {
    phone.onSchedule = () => throw StateError('no alarms');
    final c = app();
    await controller(c).resync(words('en'));
    phone.onSchedule = () {};
    await controller(c).resync(words('en'));
    expect(phone.active, isNotNull);
  });

  test("the guide's dates and the answers on this phone are in the plan", () async {
    await seedSubmittedExam(
      db,
      attemptId: 'a1',
      startedAt: DateTime(2027, 1, 1, 20),
      answers: const {'q1': 'A'},
      result: resultText(),
    );
    final c = app();
    c
      ..listen(guideProvider, (_, _) {}) // both, as ReminderSync does
      ..listen(targetProvider, (_, _) {});
    await c.read(guideProvider.future);
    await controller(c).resync(words('en'));
    final titles = [
      for (final (at, note) in phone.active!.notes)
        if (at.month == 1 && at.day == 2) note.title,
    ];
    expect(titles, ['en ExamComing', 'en PracticeNow', 'en FormCloses', 'en PracticeNow', 'en StreakEnds']);
  });

  test('a guide that never comes holds nothing up: the plan is practice, and off still works', () async {
    final c = app(guide: FakeGuideRepository(() => Completer<GuideCopy>().future));
    c
      ..listen(guideProvider, (_, _) {}) // both, as ReminderSync does
      ..listen(targetProvider, (_, _) {});
    await controller(c).resync(words('en'));
    expect(phone.active!.notes.first.$2.title, 'en PracticeNow');
    await controller(c).set(off, words('en'));
    expect(phone.active, isNull);
  });

  test('opened and left before the guide is there: the good plan stays; nothing planned yet: practice', () async {
    final slow = Completer<GuideCopy>();
    final c = app(guide: FakeGuideRepository(() => slow.future));
    c
      ..listen(guideProvider, (_, _) {}) // both, as ReminderSync does
      ..listen(targetProvider, (_, _) {});
    await controller(c).resync(words('en')); // a first launch: better practice than silence
    expect(phone.plans, hasLength(1));
    await controller(c).resync(words('en'));
    expect(phone.plans, hasLength(1), reason: 'still coming: the plan there is stays');
    await controller(c).set(daily, words('en'));
    expect(phone.plans, hasLength(2), reason: 'a change is planned at once');
    slow.completeError(StateError('offline'));
    await expectLater(c.read(guideProvider.future), throwsStateError);
    await controller(c).resync(words('en'));
    expect(phone.plans, hasLength(3));
  });

  test('off while a plan is being made: it stays off', () async {
    final c = app();
    await c.read(reminderProvider.future);
    final turned = controller(c).set(off, words('en'));
    final left = controller(c).resync(words('en')); // the app is left before the save is done
    await Future.wait([turned, left]);
    expect((phone.active, c.read(reminderProvider).value!.on), (null, false));
  });
}
