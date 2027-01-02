// F099 Profile (Redesign 2.0): opened from Course home's avatar. The username and target on the brand card; the mocks
// taken, the weekly Study Room rank and the day streak, each only when the phone has it (none made up); whether every
// mock reached the account; Downloads, Change target, About and Settings; sign out / leave the demo. EN and BN, light
// and dark, text scale 2.0 on a 360×690 phone, Reduce Motion, TalkBack.

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/theme/icons.dart';
import 'package:studyroom_course/core/api/campus365_api.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/db/exam_store.dart';
import 'package:studyroom_course/core/widgets/sheet_hero.dart';
import 'package:studyroom_course/features/auth/presentation/sign_in_screen.dart';
import 'package:studyroom_course/features/course_home/domain/home.dart';
import 'package:studyroom_course/features/downloads/presentation/downloads_screen.dart';
import 'package:studyroom_course/features/leaderboard/domain/xp_board.dart';
import 'package:studyroom_course/features/leaderboard/presentation/leaderboard_screen.dart';
import 'package:studyroom_course/features/onboarding/presentation/target_screen.dart';
import 'package:studyroom_course/features/profile/data/profile_data.dart';
import 'package:studyroom_course/features/profile/presentation/profile_screen.dart';
import 'package:studyroom_course/features/reminders/data/streak_data.dart';
import 'package:studyroom_course/features/reminders/domain/streak.dart';
import 'package:studyroom_course/features/settings/presentation/about_screen.dart';
import 'package:studyroom_course/features/universities/data/guide_repository.dart';
import 'package:studyroom_course/features/universities/presentation/guide_text.dart';
import 'package:studyroom_course/app/theme/sheet.dart';
import 'package:flutter/rendering.dart';
import 'package:studyroom_course/features/settings/presentation/settings_screen.dart';

import '../../helpers/activity_fakes.dart';
import '../../helpers/app_harness.dart';
import '../../helpers/auth_fakes.dart';
import '../../helpers/exam_fakes.dart';
import '../../helpers/guide_fakes.dart';
import '../../helpers/sync_fakes.dart';

/// A store whose queue can't be read (a damaged database).
class _UnreadableStore extends ExamStore {
  _UnreadableStore(super.db);

  @override
  Future<int> queuedCount({List<String> modes = scoredModes}) async => throw StateError('disk');
}

void main() {
  late AppDatabase db;
  late FakeCampus365Api api;
  late FakeCourseApi course;

  setUp(() {
    db = memoryDatabase();
    api = FakeCampus365Api();
    course = FakeCourseApi();
  });

  final threeMocks = FakeActivity(
    CourseActivity(
      mocks: [
        testMock('DU_A_2025-26', '60', 20),
        testMock('DU_A_2025-26', '70', 21),
        testMock('DU_A_2024-25', '55', 22),
      ],
    ),
  );

  Future<void> open(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    double textScale = 1,
    bool demo = false,
    List<Override> overrides = const [],
    ExamStore? examStore,
    GuideRepository? guide,
  }) async {
    await pumpApp(
      tester,
      locale: locale,
      textScale: textScale,
      token: demo ? null : 'test-token',
      api: api,
      courseApi: course,
      database: db,
      activity: threeMocks,
      examStore: examStore,
      guide: guide,
      overrides: [
        streakProvider.overrideWith((ref) => Stream.value(const Streak(days: 6, studiedToday: true))),
        ...overrides,
      ],
    );
    final bn = locale.languageCode == 'bn';
    if (demo) {
      final tryDemo = find.text(bn ? 'আগে একটু ঘুরে দেখি' : 'Look around first');
      await tester.ensureVisible(tryDemo);
      await tester.tap(tryDemo);
      await tester.pumpAndSettle();
    }
    await openProfile(tester, bn: bn);
    expect(find.byType(ProfileScreen), findsOneWidget);
  }

  Finder down() => find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last;

  Future<void> show(WidgetTester tester, Finder target) async {
    await tester.scrollUntilVisible(target, 150, scrollable: down());
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await show(tester, target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'signed in: an admit card with the username, the target and its exam date, the first letter as the photo',
    (tester) async {
      await open(
        tester,
        guide: FakeGuideRepository.of(duGuide),
        overrides: [guideClockProvider.overrideWithValue(() => DateTime(2026, 12, 12))],
      );
      final card = find.byKey(const Key('profile-card'));
      Finder on(String words) => find.descendant(of: card, matching: find.text(words));
      expect(on('Admit card'), findsOneWidget);
      expect(on('test-student'), findsOneWidget);
      expect(on('DU Unit-A (Science), Bangla version'), findsOneWidget);
      expect(on('Exam 26 December 2026'), findsOneWidget);
      expect(on('T'), findsOneWidget);
      expect(screenTitle('Profile'), findsOneWidget);
    },
  );

  testWidgets('no exam date in the guide: none on the card (nothing made up)', (tester) async {
    await open(tester);
    expect(find.textContaining('Exam '), findsNothing);
  });

  testWidgets('opened offline at launch (Campus365 gave no name): "Campus365 account" and a person, no letter', (
    tester,
  ) async {
    api.meByToken = {'test-token': () => Future.error(const Campus365Unavailable('me'))};
    await open(tester);
    final card = find.byKey(const Key('profile-card'));
    expect(find.descendant(of: card, matching: find.text('Campus365 account')), findsOneWidget);
    expect(find.descendant(of: card, matching: find.byIcon(AppIcons.person)), findsOneWidget);
  });

  testWidgets('the numbers: mocks taken in this course, answers and the day streak; the weekly place on its row', (
    tester,
  ) async {
    course.boards['weekly'] = () async => const XpBoard(
      places: [],
      total: 212,
      me: XpPlace(rank: 212, name: 'Test Student', points: 40, mine: true),
    );
    await open(tester);
    expect(tester.getSemantics(find.byKey(const Key('profile-stat-mocks'))).label, '3, mocks');
    final answered = threeMocks.value.answered;
    expect(tester.getSemantics(find.byKey(const Key('profile-stat-answers'))).label, '$answered, answers');
    expect(tester.getSemantics(find.byKey(const Key('profile-stat-streak'))).label, '6, days in a row');
    final leaderboard = find.byKey(const Key('profile-leaderboard'));
    expect(find.descendant(of: leaderboard, matching: find.text('No. 212 this week')), findsOneWidget);
    expect(course.boardCalls, contains('weekly test-token'));
    await tap(tester, leaderboard);
    expect(find.byType(LeaderboardScreen), findsOneWidget);
  });

  testWidgets('not ranked this week, or the leaderboard unreachable: no place on its row (no made-up number)', (
    tester,
  ) async {
    course.boards['weekly'] = () async => const XpBoard(places: [], total: 0);
    await open(tester);
    expect(find.byKey(const Key('profile-leaderboard')), findsOneWidget);
    expect(find.textContaining('this week'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    api = FakeCampus365Api();
    course.boards['weekly'] = () => Future.error(const CourseApiUnavailable('leaderboard'));
    await open(tester);
    expect(find.byKey(const Key('profile-leaderboard')), findsOneWidget);
    expect(find.textContaining('this week'), findsNothing);
  });

  testWidgets('sync: every mock saved, then one waiting (with practice answers), read from the phone\'s queue', (
    tester,
  ) async {
    await open(tester);
    final sync = find.byKey(const Key('profile-sync'));
    expect(find.descendant(of: sync, matching: find.text('Your account')), findsOneWidget);
    expect(find.descendant(of: sync, matching: find.text('Every mock is saved in your account')), findsOneWidget);
    await tester.runAsync(() => seedSubmittedExam(db, attemptId: 'a1', startedAt: DateTime.utc(2026, 12, 21)));
    await tester.pageBack();
    await tester.pumpAndSettle();
    await openProfile(tester);
    expect(
      find.descendant(of: sync, matching: find.text("1 mock hasn't been sent to your account yet.")),
      findsOneWidget,
    );
  });

  testWidgets('sync: two mocks and practice answers waiting; the queue unreadable says so', (tester) async {
    await open(tester, overrides: [unsentProvider.overrideWith((ref) async => (mocks: 2, practice: true))]);
    expect(
      find.text("2 mocks haven't been sent to your account yet. Practice answers haven't been sent yet either."),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    await open(tester, examStore: _UnreadableStore(db));
    expect(find.text("Couldn't check what waits to be sent."), findsOneWidget);
  });

  testWidgets('the queue is read from the store: queued mocks, and handed-in drills but not an open one', (
    tester,
  ) async {
    await tester.runAsync(() => seedSubmittedExam(db, attemptId: 'a1', startedAt: DateTime.utc(2026, 12, 21)));
    final container = ProviderContainer(overrides: [examStoreProvider.overrideWithValue(ExamStore(db))]);
    addTearDown(container.dispose);
    expect(await tester.runAsync(() => container.read(unsentProvider.future)), (mocks: 1, practice: false));
    // a drill still open is not waiting to be sent
    await tester.runAsync(() => _drill(db, 'd-open', submit: false));
    container.invalidate(unsentProvider);
    expect(await tester.runAsync(() => container.read(unsentProvider.future)), (mocks: 1, practice: false));
    // a handed-in one is (on another phone's database: only one exam is open at a time)
    final other = memoryDatabase();
    addTearDown(other.close);
    await tester.runAsync(() => _drill(other, 'd-sent', submit: true));
    final second = ProviderContainer(overrides: [examStoreProvider.overrideWithValue(ExamStore(other))]);
    addTearDown(second.dispose);
    expect(await tester.runAsync(() => second.read(unsentProvider.future)), (mocks: 0, practice: true));
  });

  testWidgets('the rows open Downloads (with its total), Change target, About and, from the gear, Settings', (
    tester,
  ) async {
    await tester.runAsync(
      () => db.saveBundle(noteCode: 'X', release: 'v1', etag: null, json: '{}', at: DateTime.utc(2026, 12, 22)),
    );
    await open(tester);
    expect(find.text('1 paper · 1 KB'), findsOneWidget);
    await tap(tester, find.text('Downloads'));
    expect(find.byType(DownloadsScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tester, find.text('Change target'));
    expect(find.byType(TargetScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tester, find.text('About the app'));
    expect(find.byType(AboutScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
  });

  testWidgets('Sign out asks first, then the sign-in screen', (tester) async {
    await open(tester);
    await tap(tester, find.text('Sign out'));
    expect(find.text('Sign out?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
    await tester.pumpAndSettle();
    expect(find.byType(SignInScreen), findsOneWidget);
  });

  testWidgets('demo: "Demo", not signed in; no rank asked for; answers stay on the phone; Leave the demo', (
    tester,
  ) async {
    await open(tester, demo: true);
    final card = find.byKey(const Key('profile-card'));
    expect(find.descendant(of: card, matching: find.text('Demo')), findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('Trying the demo, not signed in')), findsOneWidget);
    expect(find.descendant(of: card, matching: find.byIcon(AppIcons.person)), findsOneWidget);
    expect(find.byKey(const Key('profile-leaderboard')), findsNothing);
    expect(course.boardCalls, isEmpty);
    expect(find.textContaining('In the demo your answers stay on this phone'), findsOneWidget);
    await tap(tester, find.text('Leave the demo'));
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(find.text('Sign out?'), findsNothing);
  });

  testWidgets('Bangla: the words, the target and the numbers in Bangla digits', (tester) async {
    course.boards['weekly'] = () async => const XpBoard(
      places: [],
      total: 212,
      me: XpPlace(rank: 212, name: 'Test Student', points: 40, mine: true),
    );
    await open(tester, locale: const Locale('bn'));
    expect(find.text('প্রোফাইল'), findsOneWidget);
    expect(find.text('প্রবেশপত্র'), findsOneWidget);
    expect(find.text('ঢাবি ক ইউনিট (বিজ্ঞান), বাংলা ভার্সন'), findsOneWidget);
    expect(find.text('এই সপ্তাহে ২১২ নম্বরে'), findsOneWidget);
    expect(find.text('৩'), findsOneWidget);
    expect(find.text('৬'), findsOneWidget);
    expect(find.text('প্রতিটা মক তোমার অ্যাকাউন্টে জমা আছে'), findsOneWidget);
    await show(tester, find.text('অ্যাপ সম্পর্কে'));
    await show(tester, find.text('সাইন আউট'));
  });

  for (final (language, demo) in [('en', false), ('bn', false), ('en', true), ('bn', true)]) {
    testWidgets('text scale 2.0 on 360×690 ($language${demo ? ', demo' : ''}): nothing overflows, rows reachable', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 690);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await open(tester, locale: Locale(language), textScale: 2, demo: demo);
      expect(tester.takeException(), isNull);
      // at this size the words take the card's whole width; the letter only repeated the name
      expect(find.descendant(of: find.byKey(const Key('profile-card')), matching: find.text('T')), findsNothing);
      final bn = language == 'bn';
      final leave = find.text(switch ((bn, demo)) {
        (false, false) => 'Sign out',
        (false, true) => 'Leave the demo',
        (true, false) => 'সাইন আউট',
        (true, true) => 'ডেমো থেকে বের হও',
      });
      await show(tester, leave);
      expect(tester.takeException(), isNull);
      expect(leave.hitTestable(), findsOneWidget);
    });
  }

  for (final brightness in Brightness.values) {
    testWidgets('${brightness.name}: the card on the sheet, its words in the sheet\'s ink, the letter on the pen', (
      tester,
    ) async {
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await open(tester);
      final sheet = SheetColors.of(brightness, SheetColor.pencil);
      final letter = find.text('T');
      expect(tester.widget<Text>(letter).style?.color, sheet.onPen);
      final words = find.descendant(of: find.byType(SheetHero), matching: find.byType(RichText));
      for (final word in tester.renderObjectList<RenderParagraph>(words)) {
        final color = word.text.style?.color;
        expect(color, word.text.toPlainText() == 'T' ? sheet.onPen : sheet.onHero, reason: word.text.toPlainText());
      }
    });
  }

  testWidgets('Change target: the picker, and back to Profile with the new target on the card', (tester) async {
    await open(tester);
    await tap(tester, find.text('Change target'));
    await tap(tester, find.byKey(const ValueKey('target-DU')));
    await tap(tester, find.byKey(const ValueKey('target-unit-A')));
    await tap(tester, find.text('English version'));
    expect(find.byType(ProfileScreen), findsOneWidget);
    expect(find.text('DU Unit-A (Science), English version'), findsOneWidget);
  });

  testWidgets('signing out keeps the language and light chosen on this phone; the target goes (D-031)', (tester) async {
    await db.setPreference(Preference.theme, 'dark');
    await db.setPreference(Preference.language, 'en');
    final target = MemoryTargetStore('DU-A-bn');
    await pumpApp(tester, api: api, database: db, target: target, activity: threeMocks);
    await tapSignOut(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
    await tester.pumpAndSettle();
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(await db.preference(Preference.language), 'en');
    expect(await db.preference(Preference.theme), 'dark');
    expect(target.courseId, isNull);
  });

  testWidgets('TalkBack: the name a heading, the sync line words (not a button), each row one button', (tester) async {
    final handle = tester.ensureSemantics();
    await open(tester);
    final name = tester.getSemantics(find.text('test-student'));
    expect(name.label, 'test-student');
    expect(name.flagsCollection.isHeader, isTrue);
    final sync = tester.getSemantics(find.text('Your account'));
    expect(sync.label, 'Your account\nEvery mock is saved in your account');
    expect(sync.getSemanticsData().hasAction(SemanticsAction.tap), isFalse);
    await show(tester, find.text('Downloads'));
    final downloads = tester.getSemantics(find.text('Downloads'));
    expect(downloads.label, 'Downloads\n0 papers · 0 KB');
    expect(downloads.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    expect(downloads.flagsCollection.isButton, isTrue);
    for (final row in ['Change target', 'About the app']) {
      await show(tester, find.text(row));
      final node = tester.getSemantics(find.text(row));
      expect(node.label, row);
      expect(node.flagsCollection.isButton, isTrue, reason: row);
      expect(
        tester.getSize(find.ancestor(of: find.text(row), matching: find.byType(InkWell)).first).height,
        greaterThanOrEqualTo(48),
      );
    }
    handle.dispose();
  });
}

/// DU's Unit A with an exam on 26 December 2026.
final duGuide = guideJson([
  university(
    'DU',
    extra: {
      'sources': [source('s1'), source('circ')],
      'units': [unit('A', exam: '2026-12-26')],
    },
  ),
]);

/// A drill on this phone: still open, or handed in (and so queued to be sent).
Future<void> _drill(AppDatabase db, String attemptId, {required bool submit}) async {
  final store = ExamStore(db);
  final start = DateTime.utc(2026, 12, 21);
  await store.create(
    ExamSessionsCompanion.insert(
      attemptId: attemptId,
      courseId: 'DU-A-bn',
      noteCode: 'DU_A_2025-26',
      release: 'v1-test',
      mode: 'drill',
      demo: false,
      startedAt: start,
      endAt: start.add(const Duration(minutes: 45)),
      seenMs: 0,
      // an open drill is `drilling`; a hand-in is written from `running` (as the store's submit expects)
      status: (submit ? ExamStatus.running : ExamStatus.drilling).name,
      bundle: paperText(noteCode: 'DU_A_2025-26'),
    ),
  );
  if (submit) {
    await store.submit(
      attemptId: attemptId,
      submittedAt: start.add(const Duration(minutes: 5)),
      seen: const Duration(minutes: 5),
      resultJson: null,
      payload: '{"attempt_id":"$attemptId"}',
    );
  }
}
