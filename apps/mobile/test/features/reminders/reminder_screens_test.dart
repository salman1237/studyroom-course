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
import 'package:studyroom_course/features/onboarding/data/onboarding_controller.dart';
import 'package:studyroom_course/features/reminders/domain/reminder_plan.dart';
import 'package:studyroom_course/features/reminders/domain/streak.dart';
import 'package:studyroom_course/features/reminders/presentation/reminder_settings.dart';
import 'package:studyroom_course/features/settings/presentation/settings_screen.dart';
import 'package:studyroom_course/l10n/generated/app_localizations.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/auth_fakes.dart';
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
    final row = find.text(bn ? 'রিমাইন্ডার' : 'Reminders');
    await tester.scrollUntilVisible(row, 200, scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
  }

  Finder reminderSwitch() => find.byKey(const Key('reminder-switch'));

  group('Settings → Reminder', () {
    testWidgets('on every three hours from the first launch, the phone asked once; off cancels; on again asks', (
      tester,
    ) async {
      await app(tester);
      expect(phone.permissionAsks, 1, reason: 'after the introduction, by itself, once');
      expect(phone.times.take(2), [DateTime(2026, 12, 25, 21), DateTime(2026, 12, 26, 9)]);
      await openReminderSettings(tester);
      expect(tester.widget<SwitchRow>(reminderSwitch()).value, isTrue);
      expect(find.text('Every 3 hours'), findsOneWidget);
      expect(find.text('From 9 in the morning to 9 in the evening'), findsOneWidget);
      expect(find.text('Change the time'), findsNothing, reason: 'only the once-a-day one has a time');
      await tester.tap(reminderSwitch());
      await tester.pumpAndSettle();
      expect((phone.cancels, phone.active), (1, null));
      expect(find.text('Off'), findsOneWidget);
      expect(find.byKey(const Key('reminder-often')), findsNothing);
      await tester.tap(reminderSwitch());
      await tester.pumpAndSettle();
      expect(phone.permissionAsks, 2);
      expect(find.text('We will remind you every 3 hours.'), findsOneWidget);
      expect(await tester.runAsync(() => db.preference(Preference.reminderFrequency)), 'threeHours');
    });

    testWidgets('how often: five choices, the chosen one filled; a tap changes the plan', (tester) async {
      final semantics = tester.ensureSemantics();
      await app(tester);
      await openReminderSettings(tester);
      await tester.tap(find.byKey(const Key('reminder-often')));
      await tester.pumpAndSettle();
      for (final (key, label, chosen) in [
        ('hourly', 'Every hour', false),
        ('threeHours', 'Every 3 hours', true),
        ('sixHours', 'Every 6 hours', false),
        ('twelveHours', 'Every 12 hours', false),
        ('daily', 'Once a day', false),
      ]) {
        expect(
          tester.getSemantics(find.byKey(ValueKey('reminder-often-$key'))),
          isSemantics(label: label, isChecked: chosen, hasCheckedState: true),
        );
      }
      await tester.tap(find.byKey(const ValueKey('reminder-often-sixHours')));
      await tester.pumpAndSettle();
      expect(find.text('Every 6 hours'), findsOneWidget);
      expect(phone.times.take(3), [
        DateTime(2026, 12, 25, 21), DateTime(2026, 12, 26, 9), DateTime(2026, 12, 26, 15), //
      ]);
      semantics.dispose();
    });

    testWidgets("the phone says no: it says how to allow notifications, and stays off", (tester) async {
      await tester.runAsync(() => db.setPreference(Preference.reminderFrequency, 'off'));
      phone.granted = false;
      await app(tester);
      expect(phone.permissionAsks, 0, reason: 'off: nothing to ask for');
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
      expect(phone.times.first.hour, 20, reason: 'nothing changes before the button');
      await tester.tap(find.byKey(const Key('reminder-done')));
      await tester.pumpAndSettle();
      expect(phone.times.first, DateTime(2026, 12, 26, 6));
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
      expect(phone.times.first, DateTime(2026, 12, 25, 18, 30));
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
      await tester.runAsync(() => db.setPreference(Preference.reminderAsked, 'yes')); // at an earlier launch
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
      await tester.runAsync(() => db.setPreference(Preference.reminderFrequency, 'off'));
      phone.allowed = false;
      await app(tester);
      await openReminderSettings(tester);
      const blocked = "Reminders are turned off in your phone's settings, so the reminder can't show.";
      expect(find.text(blocked), findsNothing);
      await tester.tap(reminderSwitch());
      await tester.pumpAndSettle();
      expect(find.text('Every 3 hours'), findsOneWidget);
      expect(find.text(blocked), findsNothing);
    });

    testWidgets("a change that fails says so", (tester) async {
      await tester.runAsync(() => db.setPreference(Preference.reminderFrequency, 'off'));
      phone.onSchedule = () => throw StateError('no alarms');
      await app(tester);
      await openReminderSettings(tester);
      await tester.tap(reminderSwitch());
      await tester.pumpAndSettle();
      expect(find.text("The reminder couldn't be changed. Try again."), findsOneWidget);
      expect(tester.widget<SwitchRow>(reminderSwitch()).value, isFalse);
    });

    testWidgets('Bangla: the words in Bangla digits; the notifications in Bangla', (tester) async {
      await app(tester, locale: const Locale('bn'));
      await openReminderSettings(tester, bn: true);
      expect(find.text('প্রতি ৩ ঘণ্টায়'), findsOneWidget);
      expect(find.text('সকাল ৯টা থেকে রাত ৯টা পর্যন্ত'), findsOneWidget);
      expect(phone.active!.notes.map((n) => n.$2.title), contains('পড়ার সময় হয়েছে'));
      expect(phone.active!.channel, 'পড়ার রিমাইন্ডার');
    });

    testWidgets('planned again in the new language when it changes, and when the app is left; asked only once', (
      tester,
    ) async {
      await tester.runAsync(() => db.setPreference(Preference.reminderTime, '07:45')); // chosen before F127
      await app(tester);
      expect(phone.times.first, DateTime(2026, 12, 26, 7, 45));
      expect(phone.active!.notes.map((n) => n.$2.title), contains('Time to study'));
      final container = ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
      await container.read(appLocaleProvider.notifier).set(const Locale('bn'));
      await tester.pumpAndSettle();
      expect(phone.times.first, DateTime(2026, 12, 26, 7, 45));
      expect(phone.active!.notes.map((n) => n.$2.title), contains('পড়ার সময় হয়েছে'));
      final plans = phone.plans.length;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pumpAndSettle();
      expect(phone.plans.length, greaterThan(plans));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(phone.permissionAsks, 1);
    });

    testWidgets('a fresh install: nothing is asked or planned before the introduction is over', (tester) async {
      await pumpApp(tester, database: db, reminders: phone, onboarded: false, token: null, target: MemoryTargetStore());
      expect((phone.permissionAsks, phone.plans.length), (0, 0));
      final container = ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
      await tester.runAsync(() => container.read(onboardingProvider.notifier).markSeen());
      await tester.pumpAndSettle();
      expect(phone.permissionAsks, 1);
      expect(phone.active, isNotNull);
    });

    testWidgets('every message has words in both languages, the days and dates in them', (tester) async {
      final exam = ReminderDate(day: DateTime.utc(2027, 1, 10), en: 'JU Unit D', bn: 'জাবি ডি ইউনিট');
      final en = reminderWords(lookupAppLocalizations(const Locale('en'))).note;
      final bn = reminderWords(lookupAppLocalizations(const Locale('bn'))).note;
      expect(en(ExamAhead(exam, 8)), (
        title: 'JU Unit D: 8 days to go',
        body: 'The exam is on 10 January 2027. Take a mock today.',
      ));
      expect(bn(ExamAhead(exam, 8)).title, 'জাবি ডি ইউনিট: আর ৮ দিন');
      expect(bn(ExamAhead(exam, 8)).body, 'পরীক্ষা ১০ জানুয়ারী ২০২৭। আজ একটা মক দাও।');
      expect(en(ExamAhead(exam, 1)).title, 'Exam tomorrow: JU Unit D');
      expect(en(ExamAhead(exam, 0)).title, 'Exam today: JU Unit D');
      expect(en(ExamComing(exam)), (
        title: 'Next exam: JU Unit D',
        body: 'It is on 10 January 2027. Sitting for it? Take a mock today.',
      ));
      expect(bn(ExamComing(exam)).title, 'সামনের পরীক্ষা: জাবি ডি ইউনিট');
      expect(en(FormCloses(exam, 1)).title, 'JU Unit D: 1 day left to apply');
      expect(bn(FormCloses(exam, 3)).title, 'জাবি ডি ইউনিট: আবেদনের আর ৩ দিন');
      expect(bn(FormCloses(exam, 0)).title, 'আজ আবেদনের শেষ দিন: জাবি ডি ইউনিট');
      expect(en(const MistakesWait(6)).title, '6 mistakes are waiting');
      expect(bn(const StreakEnds(4)).title, 'টানা ৪ দিন চলছে');
      final practice = {for (var v = 0; v < PracticeNow.variants; v++) bn(PracticeNow(v)).title};
      expect(practice, hasLength(PracticeNow.variants));
      expect(en(const ComeBack()).body, isNotEmpty);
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
