// F036: the Past papers list in EN and BN with fake courses, saved bundles and mocks (no real server): year, set
// label, language, counts, duration, negative marking, best score, downloaded state, the Updated badge and the source
// line; offline, errors, empty, a target no longer served; text scale 2.0 on a 360×690 phone.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/core/widgets/app_card.dart';
import 'package:studyroom_course/app/nav_bar.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/features/course_home/domain/home.dart';
import 'package:studyroom_course/features/onboarding/presentation/target_screen.dart';
import 'package:studyroom_course/features/papers/presentation/papers_screen.dart';

import '../../../helpers/activity_fakes.dart';
import '../../../helpers/app_harness.dart';
import '../../../helpers/auth_fakes.dart';
import '../../../helpers/papers_fakes.dart';

Future<void> scrollTo(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.dragUntilVisible(finder, find.byType(Scrollable).first, const Offset(0, -100));
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

Finder card(String title) => find.ancestor(of: find.text(title), matching: find.byType(AppCard));

Finder inCard(String title, String text) => find.descendant(of: card(title), matching: find.text(text));

void main() {
  late FakePapersRepository papers;
  late FakeActivity activity;

  setUp(() {
    papers = FakePapersRepository();
    activity = FakeActivity();
  });

  Future<void> pumpPapers(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    double textScale = 1,
    String target = 'DU-A-bn',
  }) async {
    await tester.pumpWidget(const SizedBox()); // a fresh app (and provider state) when a test pumps it again
    await pumpApp(
      tester,
      locale: locale,
      textScale: textScale,
      target: MemoryTargetStore(target),
      papers: papers,
      activity: activity,
    );
    await tester.tap(find.text(locale.languageCode == 'bn' ? 'প্রশ্নপত্র' : 'Papers')); // the bottom bar
    await tester.pumpAndSettle();
    expect(find.byType(PapersScreen), findsOneWidget);
  }

  group('each paper', () {
    testWidgets('year, language, counts, duration, negative marking, not taken, not saved, source line', (
      tester,
    ) async {
      await pumpPapers(tester);
      expect(find.widgetWithText(AppBar, 'Past papers'), findsOneWidget);
      expect(find.text('DU Unit-A (Science), Bangla version'), findsOneWidget);
      expect(find.text('2 past papers'), findsOneWidget);
      const title = '2025–26 admission test';
      expect(inCard(title, 'Bangla version'), findsOneWidget);
      expect(inCard(title, '60 questions · 45 min'), findsOneWidget);
      expect(inCard(title, '2 questions under review, not scored'), findsOneWidget);
      expect(inCard(title, '−0.25 for each wrong answer'), findsOneWidget);
      expect(inCard(title, 'Not taken yet'), findsOneWidget);
      expect(inCard(title, 'Downloads when you open it'), findsOneWidget);
      expect(inCard(title, 'Past admission test, DU Unit-A (Science), Bangla version, 2025–26'), findsOneWidget);
      expect(find.textContaining('fficial'), findsNothing); // Rule A4
      expect(find.text('Updated'), findsNothing);
    });

    testWidgets('newest first, as course-service lists them', (tester) async {
      await pumpPapers(tester);
      await scrollTo(tester, find.text('2024–25 admission test'));
      final order = tester
          .widgetList<Text>(find.textContaining('admission test'))
          .map((t) => t.data)
          .where((d) => d != null && !d.startsWith('Past'))
          .toList();
      expect(order, ['2025–26 admission test', '2024–25 admission test']);
    });

    testWidgets('best score from the mocks of that paper; saved on this phone', (tester) async {
      activity.value = CourseActivity(
        // The best in the middle: neither the first nor the last mock is the best.
        mocks: [
          testMock('DU_A_2025-26', '40.5', 1),
          testMock('DU_A_2025-26', '62.5', 2),
          testMock('DU_A_2025-26', '50', 3),
        ],
      );
      papers.stored = {'DU_A_2025-26': 'v1-2026-12-14'};
      await pumpPapers(tester);
      const title = '2025–26 admission test';
      expect(inCard(title, 'Best: 62.5%'), findsOneWidget);
      expect(inCard(title, 'Saved on this phone, works offline'), findsOneWidget);
      await scrollTo(tester, find.text('2024–25 admission test'));
      expect(inCard('2024–25 admission test', 'Not taken yet'), findsOneWidget);
      expect(inCard('2024–25 admission test', 'Downloads when you open it'), findsOneWidget);
    });

    testWidgets('Updated: the saved copy is an older release than the listed one', (tester) async {
      papers.stored = {'DU_A_2025-26': 'v0-2026-12-01', 'DU_A_2024-25': 'v1-2026-12-14'};
      await pumpPapers(tester);
      expect(find.text('Updated'), findsOneWidget);
      expect(inCard('2025–26 admission test', 'Updated'), findsOneWidget);
      expect(
        inCard('2025–26 admission test', 'A newer version of this paper is available. It downloads when you open it.'),
        findsOneWidget,
      );
      expect(inCard('2025–26 admission test', 'Saved on this phone, works offline'), findsOneWidget);
    });

    testWidgets('no Updated badge on a stored list offline: it may be older than the saved paper', (tester) async {
      papers.offline = true;
      papers.stored = {'DU_A_2025-26': 'v2-2026-12-20'}; // downloaded after the stored list was fetched
      await pumpPapers(tester);
      expect(find.text('Updated'), findsNothing);
      expect(inCard('2025–26 admission test', 'Saved on this phone, works offline'), findsOneWidget);
    });

    testWidgets('set label, bonus questions, no negative marking, another release, English twin', (tester) async {
      papers.sets['DU-A-bn'] = [
        testSet('JU_A_1', '2023-24', setLabel: 'Set B', held: 0, bonus: 1, negative: '0.00', twin: 'JU_A_1_EN'),
        testSet('JU_A_2', '2022-23', negative: '0.20'),
      ];
      await pumpPapers(tester);
      const title = '2023–24 admission test (Set B)';
      expect(find.text(title), findsOneWidget);
      expect(inCard(title, '1 bonus question'), findsOneWidget);
      expect(inCard(title, 'No negative marking'), findsOneWidget);
      expect(inCard(title, 'Also available in English'), findsOneWidget);
      expect(find.descendant(of: card(title), matching: find.textContaining('under review')), findsNothing);
      await scrollTo(tester, find.text('2022–23 admission test'));
      expect(inCard('2022–23 admission test', '−0.2 for each wrong answer'), findsOneWidget);
    });

    testWidgets('an English course: English version, Bangla twin', (tester) async {
      papers.sets['DU-A-en'] = [testSet('DU_A_2025-26_EN', '2025-26', language: 'en', twin: 'DU_A_2025-26')];
      await pumpPapers(tester, target: 'DU-A-en');
      expect(inCard('2025–26 admission test', 'English version'), findsOneWidget);
      expect(inCard('2025–26 admission test', 'Also available in Bangla'), findsOneWidget);
    });
  });

  group('in Bangla', () {
    testWidgets('every fact in Bangla, with Bangla digits', (tester) async {
      activity.value = CourseActivity(mocks: [testMock('DU_A_2025-26', '62.5', 2)]);
      papers.stored = {'DU_A_2025-26': 'v0-2026-12-01'};
      await pumpPapers(tester, locale: const Locale('bn'));
      expect(find.widgetWithText(AppBar, 'বিগত প্রশ্নপত্র'), findsOneWidget);
      expect(find.text('২টি বিগত প্রশ্নপত্র'), findsOneWidget);
      const title = '২০২৫–২৬ ভর্তি পরীক্ষা';
      expect(inCard(title, 'বাংলা ভার্সন'), findsOneWidget);
      expect(inCard(title, '৬০টি প্রশ্ন · ৪৫ মিনিট'), findsOneWidget);
      expect(inCard(title, '২টি প্রশ্ন পর্যালোচনাধীন, নম্বর গণনা হবে না'), findsOneWidget);
      expect(inCard(title, 'প্রতিটি ভুল উত্তরে −০.২৫'), findsOneWidget);
      expect(inCard(title, 'সেরা: ৬২.৫%'), findsOneWidget);
      expect(inCard(title, 'হালনাগাদ'), findsOneWidget);
      expect(inCard(title, 'এই ফোনে সংরক্ষিত, অফলাইনেও চলবে'), findsOneWidget);
      expect(inCard(title, 'বিগত ভর্তি পরীক্ষা, ঢাবি ক ইউনিট (বিজ্ঞান), বাংলা ভার্সন, ২০২৫–২৬'), findsOneWidget);
    });
  });

  group('states', () {
    testWidgets('loading: a labelled spinner, then the list', (tester) async {
      papers.detailPending = Completer<void>();
      await tester.pumpWidget(const SizedBox());
      await pumpApp(tester, target: MemoryTargetStore('DU-A-bn'), papers: papers, activity: activity, settle: false);
      for (var i = 0; i < 20 && find.byType(AppNavBar).evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.tap(find.text('Papers'));
      await tester.pump();
      await tester.pump();
      expect(find.byType(PapersScreen), findsOneWidget);
      expect(find.bySemanticsLabel('Loading past papers'), findsOneWidget);
      papers.detailPending!.complete();
      await tester.pumpAndSettle();
      expect(find.text('2025–26 admission test'), findsOneWidget);
    });

    testWidgets('pull to refresh fetches the list again', (tester) async {
      await pumpPapers(tester);
      papers.detailPending = Completer<void>();
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 300)); // pull to refresh
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      papers.detailPending!.complete();
      await tester.pumpAndSettle();
      expect(papers.detailCalls, greaterThanOrEqualTo(2)); // fetched again
    });

    testWidgets('offline with a stored copy: a banner, and the stored list', (tester) async {
      papers.offline = true;
      await pumpPapers(tester);
      expect(find.text("You're offline. This is the list saved on this phone."), findsOneWidget);
      expect(find.text('2025–26 admission test'), findsOneWidget);
    });

    testWidgets('offline, a paper not on the phone says it needs internet (opening it would fail)', (tester) async {
      papers.offline = true;
      papers.stored = {'DU_A_2025-26': 'v1-2026-12-14'};
      await pumpPapers(tester);
      expect(inCard('2025–26 admission test', 'Saved on this phone, works offline'), findsOneWidget);
      await scrollTo(tester, find.text('2024–25 admission test'));
      expect(
        inCard('2024–25 admission test', 'Not on this phone yet. Connect to the internet to download it.'),
        findsOneWidget,
      );
      expect(find.text('Downloads when you open it'), findsNothing);
    });

    testWidgets('offline with nothing stored, then Try again once back', (tester) async {
      papers.courseFailWith = const CourseApiUnavailable('course');
      await pumpPapers(tester);
      expect(find.text("Can't load the past papers without internet. Connect and try again."), findsOneWidget);
      papers.courseFailWith = null;
      await tester.tap(find.widgetWithText(FilledButton, 'Try again'));
      await tester.pumpAndSettle();
      expect(find.text('2025–26 admission test'), findsOneWidget);
    });

    testWidgets('any other failure: a general error, in Bangla too', (tester) async {
      papers.courseFailWith = StateError('boom');
      await pumpPapers(tester);
      expect(find.text("The past papers couldn't be loaded. Please try again."), findsOneWidget);
      await pumpPapers(tester, locale: const Locale('bn'));
      expect(find.text('বিগত প্রশ্নপত্র আনা যায়নি। আবার চেষ্টা করুন।'), findsOneWidget);
    });

    testWidgets('a target no longer offered: choose another, which opens the picker', (tester) async {
      papers.sets.remove('DU-A-bn');
      await pumpPapers(tester);
      expect(find.text('Your target is no longer offered. Please choose another.'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Choose a target'));
      await tester.pumpAndSettle();
      expect(find.byType(TargetScreen), findsOneWidget);
    });

    testWidgets('no papers: says so', (tester) async {
      papers.sets['DU-A-bn'] = [];
      await pumpPapers(tester);
      expect(find.text('This course has no past papers yet.'), findsOneWidget);
      expect(find.text('0 past papers'), findsOneWidget);
    });
  });

  testWidgets('the fact icons grow with the text', (tester) async {
    double iconSize(IconData icon) => tester.widget<Icon>(find.byIcon(icon).first).size!;
    await pumpPapers(tester);
    expect(iconSize(Icons.remove), 16);
    await pumpPapers(tester, textScale: 2);
    await scrollTo(tester, find.byIcon(Icons.remove)); // under the search and filters at this text size
    expect(iconSize(Icons.remove), 32);
    expect(iconSize(Icons.cloud_download_outlined), 32);
  });

  group('text scale 2.0 on a 360×690 phone', () {
    for (final locale in const [Locale('en'), Locale('bn')]) {
      for (final brightness in Brightness.values) {
        testWidgets(
          'nothing overflows and the last paper can be reached (${locale.languageCode}, ${brightness.name})',
          (tester) async {
            tester.platformDispatcher.platformBrightnessTestValue = brightness;
            addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
            tester.view.physicalSize = const Size(360, 690);
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.reset);
            papers.stored = {'DU_A_2025-26': 'v0-2026-12-01'};
            activity.value = CourseActivity(mocks: [testMock('DU_A_2025-26', '62.5', 2)]);
            await pumpPapers(tester, locale: locale, textScale: 2);
            expect(tester.takeException(), isNull);
            final last = find.text(locale.languageCode == 'bn' ? '২০২৪–২৫ ভর্তি পরীক্ষা' : '2024–25 admission test');
            await scrollTo(tester, last);
            expect(tester.takeException(), isNull);
            papers.courseFailWith = const CourseApiUnavailable('course');
            await pumpPapers(tester, locale: locale, textScale: 2);
            expect(tester.takeException(), isNull);
            expect(find.byType(FilledButton).hitTestable(), findsOneWidget);
          },
        );
      }
    }
  });
}
