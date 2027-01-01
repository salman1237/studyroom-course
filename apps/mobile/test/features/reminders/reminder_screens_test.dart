// F059: Settings → Reminder (FR-9.2) and the streak on Course home (FR-17), EN and BN, text scale 2.0. The phone's
// notifications are faked; the streak reads the exams stored on this phone.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/locale.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/db/exam_store.dart';
import 'package:studyroom_course/core/widgets/switch_row.dart';
import 'package:studyroom_course/features/course_home/data/course_home_data.dart';
import 'package:studyroom_course/features/course_home/presentation/course_home_screen.dart';
import 'package:studyroom_course/features/progress/presentation/progress_screen.dart';
import 'package:studyroom_course/features/reminders/data/streak_data.dart';
import 'package:studyroom_course/features/reminders/domain/reminder_time.dart';
import 'package:studyroom_course/features/reminders/domain/streak.dart';
import 'package:studyroom_course/features/settings/presentation/settings_screen.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/exam_fakes.dart';
import '../../helpers/reminder_fakes.dart';

void main() {
  late AppDatabase db;
  late FakeReminderScheduler phone;
  final now = DateTime(2026, 12, 25, 18); // local

  setUp(() {
    db = memoryDatabase();
    phone = FakeReminderScheduler();
  });

  Future<void> app(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    double textScale = 1,
    bool demo = false,
  }) => pumpApp(
    tester,
    locale: locale,
    textScale: textScale,
    token: demo ? null : 'test-token',
    database: db,
    reminders: phone,
    overrides: [homeClockProvider.overrideWithValue(() => now)],
  );

  Future<void> openReminderSettings(WidgetTester tester, {bool bn = false}) async {
    await openProfile(tester, bn: bn);
    await tester.tap(find.byTooltip(bn ? 'সেটিংস' : 'Settings'));
    await tester.pumpAndSettle();
    final row = find.text(bn ? 'রোজ পড়ার ডাক' : 'Daily reminder');
    await tester.scrollUntilVisible(row, 200, scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
  }

  Finder reminderSwitch() => find.byKey(const Key('reminder-switch'));

  group('Settings → Reminder', () {
    testWidgets('off by default; turning it on asks the phone, then reminds every day at 8 in the evening', (
      tester,
    ) async {
      await app(tester);
      await openReminderSettings(tester);
      expect(find.text('Off'), findsOneWidget);
      expect(tester.widget<SwitchRow>(reminderSwitch()).value, isFalse);
      expect(phone.permissionAsks, 0, reason: 'never asked before the student turns it on');
      await tester.tap(reminderSwitch());
      await tester.pumpAndSettle();
      expect(phone.permissionAsks, 1);
      expect(phone.active, ReminderTime.evening);
      expect(phone.scheduled.single.$2.title, 'Time to study');
      expect(find.text('Every day at 8:00 PM'), findsOneWidget);
      expect(find.text("We will remind you every day at 8:00 PM."), findsOneWidget);
      expect(find.text('Change the time'), findsOneWidget);
      expect(await tester.runAsync(() => db.preference(Preference.reminderTime)), '20:00');
    });

    testWidgets("the phone says no: it says how to allow notifications, and stays off", (tester) async {
      phone.granted = false;
      await app(tester);
      await openReminderSettings(tester);
      await tester.tap(reminderSwitch());
      await tester.pumpAndSettle();
      expect(find.textContaining('Notifications are off for this app'), findsOneWidget);
      expect(tester.widget<SwitchRow>(reminderSwitch()).value, isFalse);
      expect(phone.active, isNull);
    });

    testWidgets("the time: one of the eight bubbles, or any other on the phone's own picker; off cancels it", (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.runAsync(() => db.setPreference(Preference.reminderTime, '20:00'));
      await app(tester);
      await openReminderSettings(tester);
      expect(find.text('Every day at 8:00 PM'), findsOneWidget);
      await tester.tap(find.text('Change the time'));
      await tester.pumpAndSettle();
      Finder bubble(int hour) => find.byKey(ValueKey('reminder-$hour'));
      expect(tester.getSemantics(bubble(20)), isSemantics(label: '8:00 PM', isChecked: true, hasCheckedState: true));
      expect(tester.getSemantics(bubble(6)), isSemantics(label: '6:00 AM', isChecked: false, hasCheckedState: true));
      await tester.tap(bubble(6));
      await tester.pumpAndSettle();
      expect(tester.getSemantics(bubble(6)), isSemantics(label: '6:00 AM', isChecked: true, hasCheckedState: true));
      expect(phone.active, isNot(const ReminderTime(6, 0)), reason: 'nothing changes before the button');
      await tester.tap(find.byKey(const Key('reminder-done')));
      await tester.pumpAndSettle();
      expect(phone.active, const ReminderTime(6, 0));
      expect(find.text('Every day at 6:00 AM'), findsOneWidget);
      await tester.tap(find.text('Change the time'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('reminder-other')));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Switch to text input mode'));
      await tester.pumpAndSettle();
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), '6');
      await tester.enterText(fields.at(1), '30');
      await tester.tap(find.text('PM'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(phone.active, const ReminderTime(18, 30));
      expect(find.text('Every day at 6:30 PM'), findsOneWidget);
      expect(await tester.runAsync(() => db.preference(Preference.reminderTime)), '18:30');
      await tester.tap(reminderSwitch());
      await tester.pumpAndSettle();
      expect((phone.cancels, phone.active), (1, null));
      expect(find.text('Off'), findsOneWidget);
      expect(find.text('Change the time'), findsNothing);
      semantics.dispose();
    });

    testWidgets("on, but the phone's settings now block notifications: it says so, and checks again on return", (
      tester,
    ) async {
      await tester.runAsync(() => db.setPreference(Preference.reminderTime, '20:00'));
      phone.allowed = false;
      await app(tester);
      await openReminderSettings(tester);
      const blocked = "Reminders are turned off in your phone's settings, so the reminder can't show.";
      expect(find.text('Every day at 8:00 PM'), findsOneWidget);
      expect(find.text(blocked), findsOneWidget);
      // the student turns them on in the phone's settings and comes back
      phone.allowed = true;
      final reads = phone.allowedReads;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(phone.allowedReads, greaterThan(reads));
      expect(find.text(blocked), findsNothing);
    });

    testWidgets('off, the blocked line never shows; turning on with a fresh grant clears it', (tester) async {
      phone.allowed = false;
      await app(tester);
      await openReminderSettings(tester);
      const blocked = "Reminders are turned off in your phone's settings, so the reminder can't show.";
      expect(find.text(blocked), findsNothing);
      await tester.tap(reminderSwitch());
      await tester.pumpAndSettle();
      expect(find.text('Every day at 8:00 PM'), findsOneWidget);
      expect(find.text(blocked), findsNothing);
    });

    testWidgets("a change that fails says so", (tester) async {
      phone.onSchedule = (_) => throw StateError('no alarms');
      await app(tester);
      await openReminderSettings(tester);
      await tester.tap(reminderSwitch());
      await tester.pumpAndSettle();
      expect(find.text("The reminder couldn't be changed. Try again."), findsOneWidget);
      expect(tester.widget<SwitchRow>(reminderSwitch()).value, isFalse);
    });

    testWidgets('Bangla: the words and the time in Bangla digits; the notification in Bangla', (tester) async {
      await app(tester, locale: const Locale('bn'));
      await openReminderSettings(tester, bn: true);
      expect(find.text('বন্ধ'), findsOneWidget);
      await tester.tap(reminderSwitch());
      await tester.pumpAndSettle();
      // Material's Bangla time format is 24-hour, as its time picker shows it
      expect(find.text('প্রতিদিন ২০:০০'), findsOneWidget);
      expect(phone.scheduled.last.$2.title, 'পড়ার সময় হয়েছে');
    });

    testWidgets('a saved reminder is scheduled again at launch, and again in the new language when it changes', (
      tester,
    ) async {
      await tester.runAsync(() => db.setPreference(Preference.reminderTime, '07:45'));
      await app(tester);
      expect(phone.scheduled.last.$1, const ReminderTime(7, 45));
      expect(phone.scheduled.last.$2.title, 'Time to study');
      final container = ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
      await container.read(appLocaleProvider.notifier).set(const Locale('bn'));
      await tester.pumpAndSettle();
      expect(phone.scheduled.last.$1, const ReminderTime(7, 45));
      expect(phone.scheduled.last.$2.title, 'পড়ার সময় হয়েছে');
      expect(phone.permissionAsks, 0);
    });

    for (final locale in const [Locale('en'), Locale('bn')]) {
      testWidgets('text scale 2.0 on a 360×690 phone: the switch and the time row fit (${locale.languageCode})', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(360, 690);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.runAsync(() => db.setPreference(Preference.reminderTime, '20:00'));
        await app(tester, locale: locale, textScale: 2);
        await openReminderSettings(tester, bn: locale.languageCode == 'bn');
        expect(tester.takeException(), isNull);
        final time = find.text(locale.languageCode == 'bn' ? 'সময় বদলাও' : 'Change the time');
        await tester.scrollUntilVisible(time, 200, scrollable: find.byType(Scrollable).last);
        await tester.pumpAndSettle();
        expect(time.hitTestable(), findsOneWidget);
        expect(find.byType(SettingsScreen), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(time);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'the sheet of times');
        for (final button in ['reminder-done', 'reminder-other']) {
          await tester.ensureVisible(find.byKey(Key(button)));
          await tester.pumpAndSettle();
          expect(find.byKey(Key(button)).hitTestable(), findsOneWidget, reason: button);
        }
      });
    }
  });

  group('the streak on Course home', () {
    /// The flame beside the avatar, which says the streak in words to TalkBack; none when there is no streak.
    void expectStreak(WidgetTester tester, String? words, {String? number}) {
      final flame = find.byKey(const Key('home-streak'));
      if (words == null) {
        expect(flame, findsNothing);
        return;
      }
      expect(find.bySemanticsLabel(words), findsOneWidget);
      expect(find.descendant(of: flame, matching: find.text(number!)), findsOneWidget);
      expect(tester.getSize(flame).height, greaterThanOrEqualTo(48));
    }

    Future<void> answeredOn(DateTime day, String id) =>
        seedSubmittedExam(db, attemptId: id, startedAt: day, answers: const {'q1': 'A'}, result: resultText());

    testWidgets('a streak that cannot be read never holds Course home on loading; the card stays away', (tester) async {
      await pumpApp(
        tester,
        database: db,
        reminders: phone,
        overrides: [
          homeClockProvider.overrideWithValue(() => now),
          streakProvider.overrideWith((ref) => Stream<Streak>.error(StateError('unreadable'))),
        ],
      );
      expect(find.byType(CourseHomeScreen), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byKey(const Key('home-streak'), skipOffstage: false), findsNothing);
    });

    testWidgets('nothing answered: no flame', (tester) async {
      await app(tester);
      expectStreak(tester, null);
    });

    testWidgets('answered yesterday and the day before: 2 days; a tap opens Progress', (tester) async {
      await tester.runAsync(() async {
        await answeredOn(DateTime(2026, 12, 23, 10), 'a1');
        await answeredOn(DateTime(2026, 12, 24, 22), 'a2');
      });
      await app(tester);
      expectStreak(tester, '2 days in a row', number: '2');
      await tester.tap(find.byKey(const Key('home-streak')));
      await tester.pumpAndSettle();
      expect(find.byType(ProgressScreen), findsOneWidget);
    });

    testWidgets('an answer today counts at once, while Course home is open', (tester) async {
      await tester.runAsync(() => answeredOn(DateTime(2026, 12, 24, 22), 'a1'));
      await app(tester);
      expectStreak(tester, '1 day in a row', number: '1');
      await tester.runAsync(() async {
        await ExamStore(db).create(
          ExamSessionsCompanion.insert(
            attemptId: 'a2',
            courseId: 'DU-A-bn',
            noteCode: 'DU_A_2025-26',
            release: 'v1-test',
            mode: 'mock',
            demo: false,
            startedAt: now.toUtc(),
            endAt: now.toUtc().add(const Duration(minutes: 45)),
            seenMs: 0,
            status: 'running',
            bundle: paperText(),
          ),
        );
      });
      final store = ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(examStoreProvider);
      await tester.runAsync(
        () => store.saveAnswer(
          attemptId: 'a2',
          questionId: 'q1',
          choice: 'B',
          flagged: false,
          at: now.toUtc(),
          seen: Duration.zero,
          boot: null,
        ),
      );
      await tester.pumpAndSettle();
      expectStreak(tester, '2 days in a row', number: '2');
    });

    testWidgets("the demo's own exams never count for a signed-in student", (tester) async {
      await tester.runAsync(
        () => seedSubmittedExam(
          db,
          attemptId: 'demo1',
          startedAt: DateTime(2026, 12, 25, 9),
          demo: true,
          answers: const {'q1': 'A'},
          result: resultText(),
        ),
      );
      await app(tester);
      expectStreak(tester, null);
    });

    testWidgets("in the demo, the demo's own exams make the streak", (tester) async {
      await tester.runAsync(() async {
        for (final (id, day) in [('demo1', DateTime(2026, 12, 24, 9)), ('demo2', DateTime(2026, 12, 25, 9))]) {
          await seedSubmittedExam(
            db,
            attemptId: id,
            startedAt: day,
            demo: true,
            answers: const {'q1': 'A'},
            result: resultText(),
          );
        }
        // a signed-in student's exam on this phone never counts in the demo
        await answeredOn(DateTime(2026, 12, 23, 9), 'a1');
      });
      await app(tester, demo: true);
      final tryDemo = find.text('Look around first');
      await tester.ensureVisible(tryDemo);
      await tester.tap(tryDemo);
      await tester.pumpAndSettle();
      expectStreak(tester, '2 days in a row', number: '2');
    });

    testWidgets('a question left blank is not an answer', (tester) async {
      await tester.runAsync(
        () => seedSubmittedExam(db, attemptId: 'a1', startedAt: DateTime(2026, 12, 25, 9), flags: const {'q2'}),
      );
      await app(tester);
      expectStreak(tester, null);
    });

    testWidgets('Bangla: the count in Bangla digits', (tester) async {
      await tester.runAsync(() async {
        await answeredOn(DateTime(2026, 12, 24, 10), 'a1');
        await answeredOn(DateTime(2026, 12, 25, 8), 'a2');
      });
      await app(tester, locale: const Locale('bn'));
      expectStreak(tester, 'টানা ২ দিন', number: '২');
    });
  });
}
