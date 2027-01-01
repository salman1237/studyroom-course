// F036: the Past papers list in EN and BN with fake courses, saved bundles and mocks (no real server): year, set
// label, language, counts, duration, negative marking, best score, downloaded state, the Updated badge and the source
// line; offline, errors, empty, a target no longer served; text scale 2.0 on a 360×690 phone.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/nav_bar.dart';
import 'package:studyroom_course/app/theme/icons.dart';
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

/// A paper's cover.
Finder cover(String noteCode) => find.byKey(ValueKey(noteCode));

/// What TalkBack hears on a cover: everything it shows, in one button.
String spoken(WidgetTester tester, String noteCode) => tester
    .widget<Semantics>(find.descendant(of: cover(noteCode), matching: find.byType(Semantics)).first)
    .properties
    .label!;

const du26 = 'DU_A_2025-26';
const du25 = 'DU_A_2024-25';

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
    testWidgets('year, version, size, not taken, not on the phone; the course and how many papers', (tester) async {
      await pumpPapers(tester);
      expect(find.text('Past papers'), findsOneWidget);
      expect(find.text('DU Unit-A (Science), Bangla version · 2 papers'), findsOneWidget);
      expect(find.descendant(of: cover(du26), matching: find.text('2025–26')), findsOneWidget);
      expect(find.descendant(of: cover(du26), matching: find.text('60 questions · 45 min')), findsOneWidget);
      expect(find.descendant(of: cover(du26), matching: find.text('Downloads when opened')), findsOneWidget);
      expect(
        spoken(tester, du26),
        '2025–26 admission test, Bangla version, 60 questions · 45 min, Not taken yet, Downloads when you open it',
      );
      expect(find.textContaining('fficial'), findsNothing); // Rule A4
      expect(find.text('Updated'), findsNothing);
    });

    testWidgets('newest first, as course-service lists them', (tester) async {
      await pumpPapers(tester);
      final covers = [
        for (final code in [du26, du25]) tester.getTopLeft(cover(code)),
      ];
      expect(covers[0].dy, covers[1].dy, reason: 'side by side');
      expect(covers[0].dx, lessThan(covers[1].dx));
    });

    testWidgets('best score from the mocks of that paper; saved on this phone', (tester) async {
      activity.value = CourseActivity(
        // The best in the middle: neither the first nor the last mock is the best.
        mocks: [testMock(du26, '40.5', 1), testMock(du26, '62.5', 2), testMock(du26, '50', 3)],
      );
      papers.stored = {du26: 'v1-2026-12-14'};
      await pumpPapers(tester);
      expect(find.descendant(of: cover(du26), matching: find.text('62.5%')), findsOneWidget);
      expect(find.descendant(of: cover(du26), matching: find.text('On this phone')), findsOneWidget);
      expect(spoken(tester, du26), contains('Best: 62.5%, Saved on this phone, works offline'));
      expect(spoken(tester, du25), contains('Not taken yet, Downloads when you open it'));
    });

    testWidgets('Updated: the saved copy is an older release than the listed one', (tester) async {
      papers.stored = {du26: 'v0-2026-12-01', du25: 'v1-2026-12-14'};
      await pumpPapers(tester);
      expect(find.text('Updated'), findsOneWidget);
      expect(find.descendant(of: cover(du26), matching: find.text('Updated')), findsOneWidget);
      expect(
        spoken(tester, du26),
        contains('A newer version of this paper is available. It downloads when you open it.'),
      );
    });

    testWidgets('no Updated on a stored list offline: it may be older than the saved paper', (tester) async {
      papers.offline = true;
      papers.stored = {du26: 'v2-2026-12-20'}; // downloaded after the stored list was fetched
      await pumpPapers(tester);
      expect(find.text('Updated'), findsNothing);
      expect(spoken(tester, du26), contains('Saved on this phone, works offline'));
    });

    testWidgets('a set label; an English course', (tester) async {
      papers.sets['DU-A-bn'] = [testSet('JU_A_1', '2023-24', setLabel: 'Set B')];
      await pumpPapers(tester);
      expect(find.descendant(of: cover('JU_A_1'), matching: find.text('2023–24 (Set B)')), findsOneWidget);
      papers.sets['DU-A-en'] = [testSet('DU_A_2025-26_EN', '2025-26', language: 'en')];
      await pumpPapers(tester, target: 'DU-A-en');
      expect(spoken(tester, 'DU_A_2025-26_EN'), startsWith('2025–26 admission test, English version'));
    });
  });

  group('in Bangla', () {
    testWidgets('every fact in Bangla, with Bangla digits', (tester) async {
      activity.value = CourseActivity(mocks: [testMock(du26, '62.5', 2)]);
      papers.stored = {du26: 'v0-2026-12-01'};
      await pumpPapers(tester, locale: const Locale('bn'));
      expect(find.text('প্রশ্নপত্র'), findsWidgets);
      expect(find.text('ঢাবি ক ইউনিট (বিজ্ঞান), বাংলা ভার্সন · ২টা'), findsOneWidget);
      expect(find.descendant(of: cover(du26), matching: find.text('২০২৫–২৬')), findsOneWidget);
      expect(find.descendant(of: cover(du26), matching: find.text('৬২.৫%')), findsOneWidget);
      expect(find.descendant(of: cover(du26), matching: find.text('হালনাগাদ')), findsOneWidget);
      expect(
        spoken(tester, du26),
        '২০২৫–২৬ ভর্তি পরীক্ষা, বাংলা ভার্সন, ৬০টি প্রশ্ন · ৪৫ মিনিট, সেরা: ৬২.৫%, '
        'এই প্রশ্নপত্রের নতুন সংস্করণ আছে। খুললে ডাউনলোড হবে।',
      );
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
      expect(cover(du26), findsOneWidget);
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
      expect(cover(du26), findsOneWidget);
    });

    testWidgets('offline, a paper not on the phone says it needs internet (opening it would fail)', (tester) async {
      papers.offline = true;
      papers.stored = {'DU_A_2025-26': 'v1-2026-12-14'};
      await pumpPapers(tester);
      expect(spoken(tester, du26), contains('Saved on this phone, works offline'));
      expect(spoken(tester, du25), contains('Not on this phone yet. Connect once and it downloads.'));
      expect(find.text('Downloads when you open it'), findsNothing);
    });

    testWidgets('offline with nothing stored, then Try again once back', (tester) async {
      papers.courseFailWith = const CourseApiUnavailable('course');
      await pumpPapers(tester);
      expect(find.text("The papers need internet the first time. Connect and try again."), findsOneWidget);
      papers.courseFailWith = null;
      await tester.tap(find.widgetWithText(FilledButton, 'Try again'));
      await tester.pumpAndSettle();
      expect(cover(du26), findsOneWidget);
    });

    testWidgets('any other failure: a general error, in Bangla too', (tester) async {
      papers.courseFailWith = StateError('boom');
      await pumpPapers(tester);
      expect(find.text("The papers couldn't be loaded. Try again."), findsOneWidget);
      await pumpPapers(tester, locale: const Locale('bn'));
      expect(find.text('প্রশ্নপত্র আনা যায়নি। আবার চেষ্টা করো।'), findsOneWidget);
    });

    testWidgets('a target no longer offered: choose another, which opens the picker', (tester) async {
      papers.sets.remove('DU-A-bn');
      await pumpPapers(tester);
      expect(find.text('Your target is no longer offered. Choose another one.'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Choose a target'));
      await tester.pumpAndSettle();
      expect(find.byType(TargetScreen), findsOneWidget);
    });

    testWidgets('no papers: says so', (tester) async {
      papers.sets['DU-A-bn'] = [];
      await pumpPapers(tester);
      expect(find.text('This course has no past papers yet.'), findsOneWidget);
      expect(find.textContaining('0 papers'), findsOneWidget);
    });
  });

  testWidgets("the line's icon grows with the text", (tester) async {
    double iconSize() => tester.widget<Icon>(find.byIcon(AppIcons.download).first).size!;
    await pumpPapers(tester);
    expect(iconSize(), 15);
    await pumpPapers(tester, textScale: 2);
    expect(iconSize(), 30);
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
            final last = cover(du25);
            await scrollTo(tester, last);
            expect(tester.takeException(), isNull);
            papers.courseFailWith = const CourseApiUnavailable('course');
            await pumpPapers(tester, locale: locale, textScale: 2);
            expect(tester.takeException(), isNull);
            await scrollTo(tester, find.byType(FilledButton));
            expect(find.byType(FilledButton).hitTestable(), findsOneWidget);
          },
        );
      }
    }
  });
}
