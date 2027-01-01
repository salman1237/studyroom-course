// F035: Course home in EN and BN with fake courses and activity (no real server): the target's name, the readiness
// ring ("—" before the first mock), Continue (running exam or next paper; the first step for a new student),
// shortcuts, offline, errors, a target no longer served, and text scale 2.0 on a 360×690 phone.
import 'dart:async';
import 'dart:ui' show AccessibilityFeatures;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/router.dart';
import 'package:studyroom_course/app/theme/icons.dart';
import 'package:studyroom_course/app/theme/sheet.dart';
import 'package:studyroom_course/app/theme/tokens.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/bubbles/bubble_field.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/widgets/demo_badge.dart';
import 'package:studyroom_course/core/widgets/sheet_hero.dart';
import 'package:studyroom_course/domain/exact.dart';
import 'package:studyroom_course/features/course_home/domain/home.dart';
import 'package:studyroom_course/features/course_home/presentation/course_home_screen.dart';
import 'package:studyroom_course/features/exam/data/exam_controller.dart'
    show HandIn, HandInReason, handInNoticeProvider;
import 'package:studyroom_course/features/onboarding/presentation/target_screen.dart';
import 'package:studyroom_course/features/profile/presentation/profile_screen.dart';
import 'package:studyroom_course/features/result/presentation/result_screen.dart';

import '../../helpers/activity_fakes.dart';
import '../../helpers/app_harness.dart';
import '../../helpers/auth_fakes.dart';
import '../../helpers/exam_fakes.dart';
import '../../helpers/papers_fakes.dart';

final now = DateTime.utc(2026, 12, 23, 10);

MockRecord mock(String noteCode, String percent, int day) => testMock(noteCode, percent, day);

/// 2 mocks (60, 70 → A 65), coverage 40, 150 minutes (S 50): 0.6·65 + 0.3·40 + 0.1·50 = 56.
CourseActivity twoMocks() => CourseActivity(
  mocks: [mock('DU_A_2025-26', '60', 1), mock('DU_A_2025-26', '70', 2)],
  coveragePercent: Exact.integer(40),
  minutesLast7Days: 150,
);

/// What the number on the sheet says (TalkBack reads it; its bubbles are drawn).
Finder figure(String label) => find.bySemanticsLabel(label);

/// The one thing to do next, on the sheet.
final nextButton = find.byKey(const Key('home-next'));

Future<void> scrollTo(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.dragUntilVisible(finder, find.byType(Scrollable).first, const Offset(0, -100));
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

void main() {
  late FakePapersRepository papers;
  late FakeActivity activity;
  late DateTime clockNow;

  setUp(() {
    papers = FakePapersRepository();
    activity = FakeActivity();
    clockNow = now;
  });

  /// [running]: an exam left running on the phone, for this paper, with this much time left at [now].
  Future<void> pumpHome(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    String target = 'DU-A-bn',
    double textScale = 1,
    String? token = 'test-token',
    (String, Duration)? running,
    List<(String, String, String)> corrected = const [],
  }) async {
    await tester.pumpWidget(const SizedBox()); // a fresh app (and provider state) when a test pumps it again
    final db = memoryDatabase();
    if (running case (final noteCode, final left)) {
      await tester.runAsync(() => seedRunningExam(db, noteCode: noteCode, endAt: now.add(left)));
    }
    // [corrected]: (note code, old mark, new mark) of synced mocks re-graded after a corrected answer key (F052).
    for (final (i, (noteCode, oldMark, newMark)) in corrected.indexed) {
      await tester.runAsync(() async {
        final id = '00000000-0000-4000-8000-00000000000$i';
        await seedSubmittedExam(
          db,
          attemptId: id,
          startedAt: now.subtract(Duration(days: i + 1)),
          noteCode: noteCode,
          result: resultText(mark: oldMark),
          source: 'server',
          ownerUid: testUid,
        );
        await db
            .into(db.correctionNotices)
            .insert(
              CorrectionNoticesCompanion.insert(
                attemptId: id,
                courseId: target,
                noteCode: noteCode,
                oldMark: oldMark,
                newMark: newMark,
                createdAt: now.subtract(Duration(days: i)),
              ),
            );
      });
    }
    await pumpApp(
      tester,
      locale: locale,
      textScale: textScale,
      token: token,
      target: MemoryTargetStore(target),
      papers: papers,
      activity: activity,
      clock: () => clockNow,
      database: db,
      examClock: FakeExamClock(now),
    );
  }

  group('a new student', () {
    testWidgets('sees the target, that readiness is not known yet (never 0) and the first step', (tester) async {
      await pumpHome(tester);
      expect(find.byType(CourseHomeScreen), findsOneWidget);
      expect(find.text('DU Unit A'), findsOneWidget);
      expect(find.bySemanticsLabel('DU Unit-A (Science), Bangla version. Change your target'), findsOneWidget);
      expect(find.text('0'), findsNothing);
      expect(figure('Readiness estimate: not yet. It appears after your first mock.'), findsOneWidget);
      expect(find.text('Fill your first bubble'), findsOneWidget);
      expect(
        find.text('A real past paper, timed like the exam. Your readiness estimate starts from it.'),
        findsOneWidget,
      );
      expect(find.descendant(of: nextButton, matching: find.text('Take your first mock')), findsOneWidget);
      expect(find.text('2025–26 admission test · 60 questions · 45 min'), findsOneWidget); // the newest paper
      expect(activity.reads, ['DU-A-bn']);
    });

    testWidgets('in Bangla, with Bangla digits', (tester) async {
      await pumpHome(tester, locale: const Locale('bn'));
      expect(find.text('DU A ইউনিট'), findsOneWidget);
      expect(find.bySemanticsLabel('ঢাবি ক ইউনিট (বিজ্ঞান), বাংলা ভার্সন। লক্ষ্য বদলাও'), findsOneWidget);
      expect(find.text('প্রথম বৃত্তটা ভরাট করো'), findsOneWidget);
      expect(find.descendant(of: nextButton, matching: find.text('প্রথম মক দাও')), findsOneWidget);
      expect(find.text('২০২৫–২৬ ভর্তি পরীক্ষা · ৬০টি প্রশ্ন · ৪৫ মিনিট'), findsOneWidget);
    });
  });

  group('after mocks', () {
    testWidgets('the sheet shows the estimate out of 100, and the next paper not taken yet', (tester) async {
      activity.value = twoMocks();
      await pumpHome(tester);
      expect(figure('Readiness estimate: 56 out of 100'), findsOneWidget);
      expect(find.text('ready, out of 100'), findsOneWidget);
      expect(find.text('An estimate from your mocks and practice.'), findsOneWidget);
      expect(find.text('Take your first mock'), findsNothing);
      expect(find.descendant(of: nextButton, matching: find.text("Today's paper, 2024–25")), findsOneWidget);
    });

    testWidgets('in Bangla the estimate has Bangla digits', (tester) async {
      activity.value = twoMocks();
      await pumpHome(tester, locale: const Locale('bn'));
      expect(figure('প্রস্তুতির অনুমান: ১০০-এর মধ্যে ৫৬'), findsOneWidget);
      expect(find.text('প্রস্তুতি, ১০০-তে'), findsOneWidget);
      expect(find.descendant(of: nextButton, matching: find.text('আজকের প্রশ্নপত্র ২০২৪–২৫')), findsOneWidget);
    });

    testWidgets('a paper with a set label is named with it', (tester) async {
      papers.sets['DU-A-bn'] = [testSet('DU_A_2025-26_X', '2025-26', setLabel: 'Set X', questions: 80)];
      await pumpHome(tester);
      expect(find.text('2025–26 admission test (Set X) · 80 questions · 45 min'), findsOneWidget);
    });
  });

  group('a running exam', () {
    testWidgets('comes first: the minutes left, the paper and the way back', (tester) async {
      await pumpHome(tester, running: ('DU_A_2024-25', const Duration(minutes: 12, seconds: 30)));
      expect(figure('13 minutes left'), findsOneWidget);
      expect(find.text('minutes left'), findsOneWidget);
      expect(find.text("2024–25 admission test is running. The clock hasn't stopped."), findsOneWidget);
      expect(find.text('Back to the exam'), findsOneWidget);
      expect(find.text('Take your first mock'), findsNothing);
    });

    testWidgets('the minutes left count down on a Home left open, then say time is up', (tester) async {
      await pumpHome(tester, running: ('DU_A_2024-25', const Duration(minutes: 2)));
      expect(figure('2 minutes left'), findsOneWidget);
      clockNow = now.add(const Duration(minutes: 1, seconds: 30));
      await tester.pump(const Duration(seconds: 5));
      expect(figure('1 minute left'), findsOneWidget);
      clockNow = now.add(const Duration(minutes: 2));
      await tester.pump(const Duration(seconds: 5));
      expect(find.text('Time is up. Your saved answers will be handed in.'), findsOneWidget);
    });

    testWidgets('Open the exam goes to that exam', (tester) async {
      await pumpHome(tester, running: ('DU_A_2024-25', const Duration(minutes: 30)));
      final button = find.widgetWithText(FilledButton, 'Back to the exam');
      await scrollTo(tester, button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      final router = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).read(routerProvider);
      expect(router.state.uri.path, '/exam/attempt-1');
      expect(find.bySemanticsLabel(RegExp('Question 1 of 5')), findsOneWidget);
    });

    testWidgets('in Bangla', (tester) async {
      await pumpHome(tester, locale: const Locale('bn'), running: ('DU_A_2024-25', const Duration(minutes: 1)));
      expect(figure('১ মিনিট বাকি'), findsOneWidget);
      expect(find.text('পরীক্ষায় ফিরে যাও'), findsOneWidget);
    });

    testWidgets('one minute left is singular; one past its end time was handed in when the app opened', (tester) async {
      await pumpHome(tester, running: ('DU_A_2024-25', const Duration(seconds: 20)));
      expect(figure('1 minute left'), findsOneWidget);
      await pumpHome(tester, running: ('DU_A_2024-25', const Duration(minutes: -3)));
      expect(find.text('Back to the exam'), findsNothing);
      expect(find.text('Take your first mock'), findsOneWidget);
      expect(find.text("Time is up. Your answers were handed in."), findsOneWidget); // told once, with its result
      expect(find.text('See your result'), findsOneWidget);
    });

    testWidgets("an exam whose paper couldn't be read again: its own words (EN, BN); forgotten at sign-out", (
      tester,
    ) async {
      for (final (locale, words) in const [
        (Locale('en'), "Your exam was handed in: its paper couldn't be opened again on this phone."),
        (Locale('bn'), 'তোমার পরীক্ষা জমা হয়ে গেছে: এর প্রশ্নপত্র এই ফোনে আর খোলা যায়নি।'),
      ]) {
        await pumpHome(tester, locale: locale);
        ProviderScope.containerOf(tester.element(find.byType(CourseHomeScreen)))
            .read(handInNoticeProvider.notifier)
            .set(const HandIn('a1', HandInReason.unreadable));
        await tester.pumpAndSettle();
        expect(find.text(words), findsOneWidget, reason: locale.languageCode);
        expect(find.text("Time is up. Your answers were handed in."), findsNothing);
      }
      // Whoever comes next doesn't see it: sign out, then the demo.
      await pumpHome(tester);
      final c = ProviderScope.containerOf(tester.element(find.byType(CourseHomeScreen)));
      c.read(handInNoticeProvider.notifier).set(const HandIn('a1', HandInReason.timeUp));
      await tester.pumpAndSettle();
      expect(find.text('See your result'), findsOneWidget);
      await tapSignOut(tester);
      await tester.tap(find.byKey(const ValueKey('ask-yes')));
      await tester.pumpAndSettle();
      expect(c.read(handInNoticeProvider), isNull);
      await tester.tap(find.text('Look around first'));
      await tester.pumpAndSettle();
      expect(find.text('See your result'), findsNothing);
    });

    testWidgets('from another course (target changed mid-exam): still offered, without a paper name', (tester) async {
      await pumpHome(tester, running: ('DU_B_2025-26', const Duration(minutes: 30)));
      expect(find.text('Back to the exam'), findsOneWidget);
      expect(find.text("Your exam is running. The clock hasn't stopped."), findsOneWidget);
      expect(figure('30 minutes left'), findsOneWidget);
      expect(find.textContaining('admission test'), findsNothing);
    });
  });

  group('the new look', () {
    testWidgets('the number fills in once, on the sheet; under Reduce Motion it is there on its first frame', (
      tester,
    ) async {
      activity.value = twoMocks();
      CustomPainter painter() => tester
          .widget<CustomPaint>(
            find.descendant(
              of: find.byWidgetPredicate((w) => w is BubbleField && w.semanticLabel != null),
              matching: find.byType(CustomPaint),
            ),
          )
          .painter!;
      double progress() => (painter() as BubblePainter).progress;
      Future<void> first({required bool reduced}) async {
        await tester.pumpWidget(const SizedBox());
        if (reduced) tester.platformDispatcher.accessibilityFeaturesTestValue = _ReducedMotion();
        addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
        await pumpApp(
          tester,
          target: MemoryTargetStore('DU-A-bn'),
          papers: papers,
          activity: activity,
          clock: () => clockNow,
          settle: false,
        );
        for (var i = 0; i < 40 && figure('Readiness estimate: 56 out of 100').evaluate().isEmpty; i++) {
          await tester.pump(const Duration(milliseconds: 10));
        }
      }

      await first(reduced: false);
      expect(progress(), lessThan(1));
      await tester.pumpAndSettle();
      expect(progress(), 1);
      expect(tester.hasRunningAnimations, isFalse);
      await first(reduced: true);
      await tester.pump();
      expect(progress(), 1);
    });

    testWidgets("the avatar shows the student's first letter and opens Profile", (tester) async {
      await pumpHome(tester);
      final avatar = find.byTooltip('Profile');
      expect(avatar, findsOneWidget);
      expect(find.descendant(of: avatar, matching: find.text('T')), findsOneWidget); // test-student
      final semantics = tester.ensureSemantics();
      expect(tester.getSemantics(avatar).label, isNot(contains('T')), reason: 'TalkBack says Profile, not the letter');
      expect(tester.getSemantics(avatar).tooltip, 'Profile');
      semantics.dispose();
      await tester.tap(avatar);
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsOneWidget);
    });

    testWidgets('demo mode: the avatar shows a person, no letter', (tester) async {
      await pumpHome(tester, token: null);
      await tester.ensureVisible(find.text('Look around first'));
      await tester.pump();
      await tester.tap(find.text('Look around first'));
      await tester.pumpAndSettle();
      expect(find.descendant(of: find.byTooltip('Profile'), matching: find.byIcon(AppIcons.person)), findsOneWidget);
    });

    for (final brightness in Brightness.values) {
      testWidgets("${brightness.name}: the sheet has the student's colour, the page the paper's", (tester) async {
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        await pumpHome(tester);
        final sheet = SheetColors.of(brightness, SheetColor.pencil);
        final hero = tester.widget<Material>(
          find.descendant(of: find.byType(SheetHero), matching: find.byType(Material)).first,
        );
        expect(hero.color, sheet.hero);
        expect(
          Theme.of(tester.element(find.byType(CourseHomeScreen))).scaffoldBackgroundColor,
          brightness == Brightness.dark ? AppPalette.groundDark : AppPalette.groundLight,
        );
      });
    }
  });

  group('going places', () {
    testWidgets('the target opens the picker', (tester) async {
      await pumpHome(tester);
      await tester.tap(find.byKey(const Key('home-target')));
      await tester.pumpAndSettle();
      expect(find.byType(TargetScreen), findsOneWidget);
    });

    testWidgets("the first step opens the suggested paper's start sheet", (tester) async {
      papers.bundles['DU_A_2025-26'] = paperText(noteCode: 'DU_A_2025-26', language: 'bn');
      await pumpHome(tester);
      await scrollTo(tester, nextButton);
      await tester.tap(nextButton);
      await tester.pumpAndSettle();
      expect(find.text('Start a mock'), findsOneWidget);
      expect(find.textContaining('2025–26 admission test'), findsOneWidget);
    });
  });

  group('states', () {
    testWidgets('loading: a labelled spinner', (tester) async {
      papers.detailPending = Completer<void>();
      await pumpApp(
        tester,
        target: MemoryTargetStore('DU-A-bn'),
        papers: papers,
        activity: activity,
        clock: () => now,
        settle: false,
      );
      for (var i = 0; i < 20 && find.byType(CourseHomeScreen).evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pump();
      expect(find.bySemanticsLabel('Loading your course'), findsOneWidget);
      papers.detailPending!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Take your first mock'), findsOneWidget);
    });

    testWidgets('offline with a stored copy: a banner, and the course as stored', (tester) async {
      papers.offline = true;
      await pumpHome(tester);
      expect(find.text("You're offline. This is the course saved on this phone."), findsOneWidget);
      expect(find.text('Take your first mock'), findsOneWidget);
    });

    testWidgets('offline with nothing stored: says so; Try again loads it once back online', (tester) async {
      papers.courseFailWith = const CourseApiUnavailable('course');
      await pumpHome(tester);
      expect(find.text("Your course needs internet the first time. Connect and try again."), findsOneWidget);
      papers.courseFailWith = null;
      await tester.tap(find.widgetWithText(FilledButton, 'Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Take your first mock'), findsOneWidget);
    });

    testWidgets('any other failure: a general error with Try again, in Bangla too', (tester) async {
      papers.courseFailWith = StateError('boom');
      await pumpHome(tester);
      expect(find.text("Your course couldn't be loaded. Try again."), findsOneWidget);
      await pumpHome(tester, locale: const Locale('bn'));
      expect(find.text('তোমার কোর্স আনা যায়নি। আবার চেষ্টা করো।'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'আবার চেষ্টা করো'), findsOneWidget);
    });

    testWidgets('a target no longer offered: choose another, which opens the picker', (tester) async {
      papers.sets.remove('DU-A-bn'); // still listed, but its course is not served
      await pumpHome(tester);
      expect(find.text('Your target is no longer offered. Choose another one.'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Choose a target'));
      await tester.pumpAndSettle();
      expect(find.byType(TargetScreen), findsOneWidget);
    });

    testWidgets('a course with no papers says so, with no Continue button', (tester) async {
      papers.sets['DU-A-bn'] = [];
      await pumpHome(tester);
      expect(find.text('This course has no past papers yet.'), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
      expect(figure('Readiness estimate: not yet. It appears after your first mock.'), findsOneWidget);
    });

    testWidgets('demo mode: the Demo badge, and the same home', (tester) async {
      await pumpApp(
        tester,
        token: null,
        target: MemoryTargetStore('DU-A-bn'),
        papers: papers,
        activity: activity,
        clock: () => now,
      );
      await tester.ensureVisible(find.text('Look around first')); // below the brand header on a short screen
      await tester.pump();
      await tester.tap(find.text('Look around first'));
      await tester.pumpAndSettle();
      expect(find.byType(DemoBadge), findsOneWidget);
      expect(find.text('Take your first mock'), findsOneWidget);
    });
  });

  group('a corrected answer key (F052)', () {
    testWidgets('a re-graded mock: the paper, the old and new mark, in EN and BN; its result opens', (tester) async {
      await pumpHome(tester, corrected: [('DU_A_2025-26', '40.00', '41.25')]);
      expect(
        find.text('2025–26 admission test: the answer key was corrected. Your mark changed from 40.00 to 41.25.'),
        findsOneWidget,
      );
      await pumpHome(tester, locale: const Locale('bn'), corrected: [('DU_A_2025-26', '40.00', '-1.25')]);
      expect(
        find.text('২০২৫–২৬ ভর্তি পরীক্ষা: একটা উত্তর ঠিক করা হয়েছে। তোমার নম্বর ৪০.০০ থেকে −১.২৫ হয়েছে।'),
        findsOneWidget,
      );
      expect(find.text('ফলাফল দেখো'), findsOneWidget);
      expect(find.text('সরাও'), findsOneWidget);
      await pumpHome(tester, corrected: [('DU_A_2025-26', '40.00', '41.25')]);
      await tester.tap(find.text('See your result'));
      await tester.pumpAndSettle();
      expect(find.byType(ResultScreen), findsOneWidget);
    });

    testWidgets('Dismiss removes it for good; a paper no longer listed is named generally', (tester) async {
      await pumpHome(tester, corrected: [('DU_A_2025-26', '40.00', '41.25'), ('DU_A_2019-20', '30.00', '29.50')]);
      expect(
        find.text('The answer key of a mock you took was corrected. Your mark changed from 30.00 to 29.50.'),
        findsOneWidget,
      );
      expect(find.text('Dismiss'), findsNWidgets(2));
      await tester.tap(find.text('Dismiss').first); // the newest
      await tester.pumpAndSettle();
      expect(find.textContaining('41.25'), findsNothing);
      expect(find.textContaining('29.50'), findsOneWidget);
      final db = ProviderScope.containerOf(tester.element(find.byType(CourseHomeScreen))).read(appDatabaseProvider);
      final left = await tester.runAsync(() => db.select(db.correctionNotices).get());
      expect(left!.single.noteCode, 'DU_A_2019-20');
    });

    testWidgets('none in the demo, and none from another course', (tester) async {
      await pumpHome(tester, target: 'DU-B-bn', corrected: [('DU_B_2025-26', '40.00', '41.25')]);
      expect(find.textContaining('was corrected'), findsOneWidget);
      await pumpHome(tester, token: null, corrected: [('DU_A_2025-26', '40.00', '41.25')]);
      await tester.ensureVisible(find.text('Look around first'));
      await tester.pump();
      await tester.tap(find.text('Look around first'));
      await tester.pumpAndSettle();
      expect(find.byType(CourseHomeScreen), findsOneWidget);
      expect(find.textContaining('was corrected'), findsNothing);
    });
  });

  group('text scale 2.0 on a 360×690 phone', () {
    for (final locale in const [Locale('en'), Locale('bn')]) {
      for (final brightness in Brightness.values) {
        testWidgets('nothing overflows and everything can be reached (${locale.languageCode}, ${brightness.name})', (
          tester,
        ) async {
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
          tester.view.physicalSize = const Size(360, 690);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          for (final (value, running) in [
            (CourseActivity.none, null),
            (twoMocks(), null),
            (CourseActivity.none, ('DU_A_2024-25', const Duration(minutes: 9))),
          ]) {
            activity.value = value;
            await pumpHome(tester, locale: locale, textScale: 2, running: running);
            expect(tester.takeException(), isNull);
            final last = find.byKey(const Key('home-all-dates'));
            await scrollTo(tester, last);
            expect(tester.takeException(), isNull);
            expect(last.hitTestable(), findsOneWidget);
          }
          await pumpHome(tester, locale: locale, textScale: 2, corrected: [('DU_A_2025-26', '-12.25', '100.00')]);
          expect(tester.takeException(), isNull);
          final dismiss = find.text(locale.languageCode == 'bn' ? 'সরাও' : 'Dismiss');
          await scrollTo(tester, dismiss);
          expect(dismiss.hitTestable(), findsOneWidget);
          activity.value = CourseActivity.none;
          papers.sets['DU-A-bn'] = [];
          await pumpHome(tester, locale: locale, textScale: 2); // the no-papers card
          expect(tester.takeException(), isNull);
          papers.courseFailWith = const CourseApiUnavailable('course');
          await pumpHome(tester, locale: locale, textScale: 2); // the longest error notice
          expect(tester.takeException(), isNull);
          final title = locale.languageCode == 'bn' ? 'কোর্স হোম' : 'Course home';
          expect(screenTitle(title), findsOneWidget, reason: 'named when failed too');
          await scrollTo(tester, find.byType(FilledButton));
          expect(find.byType(FilledButton).hitTestable(), findsOneWidget);
        });
      }
    }
  });
}

class _ReducedMotion implements AccessibilityFeatures {
  @override
  bool get disableAnimations => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => false;
}
