import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/app.dart';
import 'package:studyroom_course/app/locale.dart';
import 'package:studyroom_course/core/api/campus365_api.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/auth/private_data.dart';
import 'package:studyroom_course/core/auth/token_store.dart';
import 'package:studyroom_course/core/config/app_config.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/db/exam_store.dart';
import 'package:studyroom_course/core/db/target_store.dart';
import 'package:studyroom_course/core/widgets/sheet_hero.dart';
import 'package:studyroom_course/domain/timer.dart';
import 'package:studyroom_course/features/bank/data/bank_repository.dart';
import 'package:studyroom_course/features/course_home/data/course_home_data.dart';
import 'package:studyroom_course/features/exam/data/exam_controller.dart';
import 'package:studyroom_course/features/onboarding/data/onboarding_controller.dart';
import 'package:studyroom_course/features/papers/data/papers_repository.dart';
import 'package:studyroom_course/features/reminders/data/reminder_scheduler.dart';
import 'package:studyroom_course/features/result/data/attempt_sync.dart';
import 'package:studyroom_course/features/universities/data/guide_repository.dart';

import 'auth_fakes.dart';
import 'bank_fakes.dart';
import 'guide_fakes.dart';
import 'papers_fakes.dart';
import 'reminder_fakes.dart';

class FixedLocale extends AppLocale {
  FixedLocale(this._locale);
  final Locale _locale;

  @override
  Locale? build() => _locale;
}

/// The introduction already seen on this phone (F091), known at once: most app tests start past it.
class SeenOnboarding extends OnboardingController {
  @override
  bool build() => true;
}

/// The one note under every question, paper and result (D-095).
const practiceNoteEn =
    'These practice questions were collected from the internet and prepared with AI. AI can make mistakes, so please check with your books too.';
const practiceNoteBn =
    'অনুশীলনের এই প্রশ্নগুলো ইন্টারনেট থেকে সংগ্রহ করে AI-এর সাহায্যে প্রস্তুত করা। AI ভুল করতে পারে, তাই বইয়ের সঙ্গেও মিলিয়ে নিও।';

/// An empty on-device database in memory, closed when the test ends (the real one needs the phone's file system).
AppDatabase memoryDatabase() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final db = AppDatabase(NativeDatabase.memory());
  addTearDown(db.close);
  return db;
}

const testConfig = AppConfig(courseApiBase: 'http://course.test', c365ApiBase: 'https://c365.test', demoMode: true);

/// The whole app (router, session, theme) with fake Campus365, token and target storage. A stored `test-token` (the
/// default) signs in at launch; `token: null` starts at the sign-in screen. A chosen target `DU-A-bn` (the default)
/// opens Course home; `target: MemoryTargetStore()` starts at the target picker. [papers] replaces the course list;
/// [activity] what the student has done (default: what [database] holds); [database] the on-device database (default: a
/// fresh one in memory); [examClock] the exam timer's clocks, [examStore] its storage, [examTick] how often it ticks;
/// [uids] the saved Campus365 uid (default: none, so nothing is sent); [courseApi] course-service for the attempts
/// queue, [syncClock] its clock. [bank] the question bank (default: DU and RU in memory). [onboarded] false shows the introduction as on a fresh install (read from [database]).
Future<void> pumpApp(
  WidgetTester tester, {
  Locale? locale = const Locale('en'),
  double textScale = 1,
  String? token = 'test-token',
  FakeCampus365Api? api,
  MemoryTokenStore? tokens,
  MemoryTokenStore? uids,
  AppConfig config = testConfig,
  SpyPrivateData? privateData,
  MemoryTargetStore? target,
  PapersRepository? papers,
  CourseActivitySource? activity,
  DateTime Function()? clock,
  AppDatabase? database,
  ExamClock? examClock,
  ExamStore? examStore,
  Duration? examTick,
  CourseApi? courseApi,
  DateTime Function()? syncClock,
  FakeReminderScheduler? reminders,
  GuideRepository? guide,
  BankRepository? bank,
  List<Override> overrides = const [],
  bool settle = true,
  bool onboarded = true,
}) async {
  usePhone(tester);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        if (locale != null) appLocaleProvider.overrideWith(() => FixedLocale(locale)),
        campus365ApiProvider.overrideWithValue(api ?? FakeCampus365Api()),
        tokenStoreProvider.overrideWithValue(tokens ?? MemoryTokenStore(token)),
        uidStoreProvider.overrideWithValue(uids ?? MemoryTokenStore()),
        appConfigProvider.overrideWithValue(config),
        appDatabaseProvider.overrideWithValue(database ?? memoryDatabase()),
        if (privateData != null) privateDataProvider.overrideWithValue(privateData),
        targetStoreProvider.overrideWithValue(target ?? MemoryTargetStore('DU-A-bn')),
        papersRepositoryProvider.overrideWithValue(papers ?? FakePapersRepository()),
        if (activity != null) courseActivitySourceProvider.overrideWithValue(activity),
        if (clock != null) homeClockProvider.overrideWithValue(clock),
        if (examClock != null) examClockProvider.overrideWithValue(examClock),
        if (examStore != null) examStoreProvider.overrideWithValue(examStore),
        if (examTick != null) examTickProvider.overrideWithValue(examTick),
        if (courseApi != null) courseApiProvider.overrideWithValue(courseApi),
        if (syncClock != null) syncClockProvider.overrideWithValue(syncClock),
        reminderSchedulerProvider.overrideWithValue(reminders ?? FakeReminderScheduler()),
        guideRepositoryProvider.overrideWithValue(guide ?? FakeGuideRepository()),
        bankRepositoryProvider.overrideWithValue(bank ?? FakeBankRepository()),
        if (onboarded) onboardingProvider.overrideWith(SeenOnboarding.new),
        ...overrides,
      ],
      child: const App(),
    ),
  );
  if (settle) await tester.pumpAndSettle();
}

/// Like [pumpApp] but stops after the first frame, for screens shown while something is pending.
Future<void> pumpAppNoSettle(
  WidgetTester tester, {
  required FakeCampus365Api api,
  required MemoryTokenStore tokens,
  Locale locale = const Locale('en'),
  double textScale = 1,
}) async {
  usePhone(tester);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appLocaleProvider.overrideWith(() => FixedLocale(locale)),
        campus365ApiProvider.overrideWithValue(api),
        tokenStoreProvider.overrideWithValue(tokens),
        uidStoreProvider.overrideWithValue(MemoryTokenStore()),
        appConfigProvider.overrideWithValue(testConfig),
        appDatabaseProvider.overrideWithValue(memoryDatabase()),
        targetStoreProvider.overrideWithValue(MemoryTargetStore('DU-A-bn')),
        papersRepositoryProvider.overrideWithValue(FakePapersRepository()),
        reminderSchedulerProvider.overrideWithValue(FakeReminderScheduler()),
        guideRepositoryProvider.overrideWithValue(FakeGuideRepository()),
        onboardingProvider.overrideWith(SeenOnboarding.new),
      ],
      child: const App(),
    ),
  );
  await tester.pump();
}

/// A screen's title: in its app bar, or, where the screen puts it in its body (Course home, Settings), its heading.
/// It finds the title's words themselves, so `findsOneWidget` still catches two titles on screen.
Finder screenTitle(String title) => find.byElementPredicate((element) {
  final widget = element.widget;
  if (widget is! Text || widget.data != title) return false;
  var titled = false;
  element.visitAncestorElements((ancestor) {
    final w = ancestor.widget;
    titled = w is AppBar || (w is Semantics && (w.properties.header ?? false));
    return !titled;
  });
  return titled;
}, description: 'the screen title "$title"');

/// Every word on the brand gradient is white (a style read from outside the hero would keep the ink colour). Words
/// inside [whiteBoxes] (a white pill on the hero) sit on white instead, so they must not be white.
void expectWhiteOnHero(WidgetTester tester, {Finder? whiteBoxes}) {
  final words = tester.renderObjectList<RenderParagraph>(
    find.descendant(of: find.byType(SheetHero), matching: find.byType(RichText)),
  );
  final onWhite = whiteBoxes == null
      ? <RenderParagraph>{}
      : tester
            .renderObjectList<RenderParagraph>(find.descendant(of: whiteBoxes, matching: find.byType(RichText)))
            .toSet();
  expect(words, isNotEmpty);
  for (final word in words) {
    final color = word.text.style?.color;
    if (onWhite.contains(word)) {
      expect(color, isNot(Colors.white), reason: word.text.toPlainText());
    } else {
      expect(color, Colors.white, reason: word.text.toPlainText());
    }
  }
}

/// A phone's width, tall enough to show a whole page at once, unless the test has set its own size (the test default,
/// 800×600, hides what lies under the first screenful and is no phone).
void usePhone(WidgetTester tester, {double height = 1800}) {
  if (tester.view.physicalSize != const Size(2400, 1800)) return;
  tester.view.physicalSize = Size(400, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Course home → Profile (its avatar, F099). [bn]: the app is in Bangla.
Future<void> openProfile(WidgetTester tester, {bool bn = false}) async {
  await tester.tap(find.byTooltip(bn ? 'প্রোফাইল' : 'Profile'));
  await tester.pumpAndSettle();
}

/// Course home → Profile → "Sign out" (or "Leave the demo"), which asks first unless in the demo.
Future<void> tapSignOut(WidgetTester tester, {bool bn = false}) async {
  await openProfile(tester, bn: bn);
  final row = find.byKey(const Key('sign-out'));
  await tester.scrollUntilVisible(row, 200, scrollable: find.byType(Scrollable).last);
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pumpAndSettle();
}

/// Course home → Profile → Settings (Profile's gear, F099). [bn]: the app is in Bangla.
Future<void> openSettings(WidgetTester tester, {bool bn = false}) async {
  await openProfile(tester, bn: bn);
  await tester.tap(find.byTooltip(bn ? 'সেটিংস' : 'Settings'));
  await tester.pumpAndSettle();
}

/// Course home → Profile → Downloaded papers (F099). [bn]: the app is in Bangla.
Future<void> openDownloads(WidgetTester tester, {bool bn = false}) async {
  await openProfile(tester, bn: bn);
  final row = find.text(bn ? 'ডাউনলোড' : 'Downloads');
  await tester.scrollUntilVisible(row, 200, scrollable: find.byType(Scrollable).last);
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pumpAndSettle();
}
