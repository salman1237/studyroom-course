// F093: Past papers, Redesign 2.0: search, the decade and Bookmarks chips, the sort order, the In progress / Done
// badges, the year block, and a row opening the paper's details. EN and BN; text scale 2.0 on a 360×690 phone.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/db/saved_papers_store.dart';
import 'package:studyroom_course/core/widgets/app_card.dart';
import 'package:studyroom_course/features/course_home/domain/home.dart';
import 'package:studyroom_course/features/papers/presentation/paper_details_screen.dart';
import 'package:studyroom_course/features/papers/presentation/papers_screen.dart';

import '../../../helpers/activity_fakes.dart';
import '../../../helpers/app_harness.dart';
import '../../../helpers/exam_fakes.dart';
import '../../../helpers/papers_fakes.dart';

final now = DateTime.utc(2026, 12, 23, 10);

Finder card(String title) => find.ancestor(of: find.text(title), matching: find.byType(AppCard));

Finder inCard(String title, String text) => find.descendant(of: card(title), matching: find.text(text));

void main() {
  late FakePapersRepository papers;
  late FakeActivity activity;
  late MemorySavedPapersStore saved;

  setUp(() {
    papers = FakePapersRepository();
    papers.sets['DU-A-bn'] = [
      testSet('P26', '2025-26'),
      testSet('P24', '2023-24', setLabel: 'Set B'),
      testSet('P19', '2018-19'),
      testSet('P10', '2009-10'),
    ];
    for (final code in ['P26', 'P24', 'P19', 'P10']) {
      papers.bundles[code] = paperText(noteCode: code, language: 'bn');
    }
    activity = FakeActivity();
    saved = MemorySavedPapersStore();
  });

  ChoiceChip chip(WidgetTester tester, String key) =>
      tester.widget<ChoiceChip>(find.descendant(of: find.byKey(Key(key)), matching: find.byType(ChoiceChip)));

  Future<void> pumpPapers(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    double textScale = 1,
    Future<void> Function(AppDatabase db)? seed,
    bool tall = true,
  }) async {
    if (tall) {
      // Every card built at once, so [names] reads the whole list.
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }
    await tester.pumpWidget(const SizedBox());
    final db = memoryDatabase();
    await seed?.call(db);
    await pumpApp(
      tester,
      locale: locale,
      textScale: textScale,
      papers: papers,
      activity: activity,
      database: db,
      examClock: FakeExamClock(now),
      overrides: [savedPapersStoreProvider.overrideWithValue(saved)],
    );
    await tester.tap(find.text(locale.languageCode == 'bn' ? 'প্রশ্নপত্র' : 'Papers'));
    await tester.pumpAndSettle();
    expect(find.byType(PapersScreen), findsOneWidget);
  }

  /// The paper names on the Past papers list, top to bottom (not Course home's, in its tab behind).
  List<String> names(WidgetTester tester) => [
    for (final t in tester.widgetList<Text>(
      find.descendant(of: find.byType(PapersScreen), matching: find.textContaining('admission test')),
    ))
      if (t.data case final d? when !d.startsWith('Past')) d,
  ];

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> search(WidgetTester tester, String text) async {
    await tester.enterText(find.byKey(const Key('papers-search')), text);
    await tester.pumpAndSettle();
  }

  group('search', () {
    testWidgets('narrows the list as you type, says how many are shown; the clear button brings all back', (
      tester,
    ) async {
      await pumpPapers(tester);
      expect(find.text('Showing 4 of 4'), findsOneWidget);
      expect(find.text('Search papers'), findsOneWidget);
      await search(tester, '2023');
      expect(names(tester), ['2023–24 admission test (Set B)']);
      expect(find.text('Showing 1 of 4'), findsOneWidget);
      expect(find.text('4 past papers'), findsOneWidget, reason: 'the course still has four');
      await tap(tester, find.byTooltip('Clear search'));
      expect(names(tester), hasLength(4));
      expect(find.byTooltip('Clear search'), findsNothing);
    });

    testWidgets('finds a set label, a year with a hyphen, Bangla digits, any case', (tester) async {
      await pumpPapers(tester);
      await search(tester, 'set b');
      expect(names(tester), ['2023–24 admission test (Set B)']);
      await search(tester, '2018-19');
      expect(names(tester), ['2018–19 admission test']);
      await search(tester, '২০০৯');
      expect(names(tester), ['2009–10 admission test']);
      await search(tester, 'ADMISSION');
      expect(names(tester), hasLength(4));
    });

    testWidgets('finds the version by its name in either language, whichever language is shown', (tester) async {
      await pumpPapers(tester);
      await search(tester, 'bangla version');
      expect(names(tester), hasLength(4));
      await search(tester, 'বাংলা');
      expect(names(tester), hasLength(4));
      await search(tester, 'english');
      expect(names(tester), isEmpty, reason: 'a Bangla course');
    });

    testWidgets('the count is a live region, so TalkBack reads the new number', (tester) async {
      await pumpPapers(tester);
      final live = tester.widget<Semantics>(
        find.ancestor(of: find.text('Showing 4 of 4'), matching: find.byType(Semantics)).first,
      );
      expect(live.properties.liveRegion, isTrue);
    });

    testWidgets('nothing matches: says so; Show all papers clears the search and the filter', (tester) async {
      await pumpPapers(tester);
      await tap(tester, find.byKey(const Key('papers-filter-2010')));
      await search(tester, 'zzz');
      expect(names(tester), isEmpty);
      expect(find.text('No papers match. Try another search or filter.'), findsOneWidget);
      await tap(tester, find.byKey(const Key('papers-show-all')));
      expect(names(tester), hasLength(4));
      expect(chip(tester, 'papers-filter-all').selected, isTrue);
      expect(tester.widget<TextField>(find.byKey(const Key('papers-search'))).controller!.text, isEmpty);
    });
  });

  group('kept while the screen is open', () {
    testWidgets('search, chip and sort survive the list being read again (a paper downloaded, pull to refresh)', (
      tester,
    ) async {
      late AppDatabase database;
      await pumpPapers(tester, seed: (db) async => database = db);
      await tap(tester, find.byKey(const Key('papers-filter-2020')));
      await tap(tester, find.byKey(const Key('papers-sort')));
      await tap(tester, find.text('Oldest first').last);
      await search(tester, 'admission');
      expect(names(tester), ['2023–24 admission test (Set B)', '2025–26 admission test']);
      // A paper downloaded (as opening a paper for the first time does) reads the list again.
      papers.detailPending = Completer();
      await database.saveBundle(
        noteCode: 'P19',
        release: 'v2',
        etag: null,
        json: paperText(noteCode: 'P19'),
        at: now,
      );
      await tester.pump();
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsNothing, reason: 'the list stays meanwhile');
      papers.detailPending!.complete();
      await tester.pumpAndSettle();
      expect(names(tester), ['2023–24 admission test (Set B)', '2025–26 admission test']);
      expect(chip(tester, 'papers-filter-2020').selected, isTrue);
      expect(find.text('Oldest first'), findsOneWidget);
      expect(tester.widget<TextField>(find.byKey(const Key('papers-search'))).controller!.text, 'admission');
    });

    testWidgets('and survive opening a paper and coming back', (tester) async {
      await pumpPapers(tester);
      await search(tester, '2018');
      await tap(tester, find.text('2018–19 admission test'));
      expect(find.byType(PaperDetailsScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(names(tester), ['2018–19 admission test']);
      expect(tester.widget<TextField>(find.byKey(const Key('papers-search'))).controller!.text, '2018');
    });
  });

  group('chips', () {
    testWidgets('All, the decades that have papers (newest first), Bookmarks; All chosen at first', (tester) async {
      await pumpPapers(tester);
      final labels = [
        for (final chip in tester.widgetList<ChoiceChip>(find.byType(ChoiceChip))) (chip.label as Text).data,
      ];
      expect(labels, ['All', '2020s', '2010s', '2000s', 'Bookmarks']);
      expect(chip(tester, 'papers-filter-all').selected, isTrue);
    });

    testWidgets('only the decades the course has', (tester) async {
      papers.sets['DU-A-bn'] = [testSet('P26', '2025-26'), testSet('P25', '2024-25')];
      await pumpPapers(tester);
      expect(find.byKey(const Key('papers-filter-2020')), findsOneWidget);
      expect(find.byKey(const Key('papers-filter-2010')), findsNothing);
    });

    testWidgets('a decade keeps its papers; chosen, it is the selected chip', (tester) async {
      await pumpPapers(tester);
      await tap(tester, find.byKey(const Key('papers-filter-2020')));
      expect(names(tester), ['2025–26 admission test', '2023–24 admission test (Set B)']);
      expect(chip(tester, 'papers-filter-2020').selected, isTrue);
      expect(chip(tester, 'papers-filter-all').selected, isFalse);
      await tap(tester, find.byKey(const Key('papers-filter-2000')));
      expect(names(tester), ['2009–10 admission test']);
      await tap(tester, find.byKey(const Key('papers-filter-all')));
      expect(names(tester), hasLength(4));
    });

    testWidgets('Bookmarks: the bookmarked papers only; none yet says how to add one', (tester) async {
      await pumpPapers(tester);
      await tap(tester, find.byKey(const Key('papers-filter-bookmarks')));
      expect(names(tester), isEmpty);
      expect(find.text('No bookmarks yet. Open a paper and tap the bookmark to keep it here.'), findsOneWidget);

      saved.saved = {'P19', 'P10'};
      await pumpPapers(tester);
      await tap(tester, find.byKey(const Key('papers-filter-bookmarks')));
      expect(names(tester), ['2018–19 admission test', '2009–10 admission test']);
    });

    testWidgets('a paper bookmarked from its details is under Bookmarks when you come back', (tester) async {
      await pumpPapers(tester);
      await tap(tester, find.text('2018–19 admission test'));
      expect(find.byType(PaperDetailsScreen), findsOneWidget);
      await tap(tester, find.byKey(const Key('paper-bookmark')));
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(tester, find.byKey(const Key('papers-filter-bookmarks')));
      expect(names(tester), ['2018–19 admission test']);
    });
  });

  group('sort', () {
    testWidgets('newest first as listed; Oldest first reverses it, and the button says which', (tester) async {
      await pumpPapers(tester);
      expect(names(tester).first, '2025–26 admission test');
      expect(find.text('Newest first'), findsOneWidget);
      await tap(tester, find.byKey(const Key('papers-sort')));
      await tap(tester, find.text('Oldest first').last);
      expect(names(tester), [
        '2009–10 admission test',
        '2018–19 admission test',
        '2023–24 admission test (Set B)',
        '2025–26 admission test',
      ]);
      expect(find.text('Oldest first'), findsOneWidget);
      expect(find.byTooltip('Sort papers'), findsOneWidget);
    });

    testWidgets('with a filter too', (tester) async {
      await pumpPapers(tester);
      await tap(tester, find.byKey(const Key('papers-filter-2020')));
      await tap(tester, find.byKey(const Key('papers-sort')));
      await tap(tester, find.text('Oldest first').last);
      expect(names(tester), ['2023–24 admission test (Set B)', '2025–26 admission test']);
    });
  });

  group('each row', () {
    testWidgets('Done on a paper handed in, In progress on the one running, nothing on the rest', (tester) async {
      activity.value = CourseActivity(mocks: [testMock('P26', '62.5', 1)]);
      await pumpPapers(
        tester,
        seed: (db) => seedRunningExam(db, noteCode: 'P24', endAt: now.add(const Duration(minutes: 30))),
      );
      expect(inCard('2025–26 admission test', 'Done'), findsOneWidget);
      expect(inCard('2025–26 admission test', 'Best: 62.5%'), findsOneWidget);
      expect(inCard('2023–24 admission test (Set B)', 'In progress'), findsOneWidget);
      await tester.ensureVisible(find.text('2018–19 admission test'));
      await tester.pumpAndSettle();
      expect(find.descendant(of: card('2018–19 admission test'), matching: find.text('Done')), findsNothing);
      expect(find.descendant(of: card('2018–19 admission test'), matching: find.text('In progress')), findsNothing);
    });

    testWidgets('the year block: the start year over the end; left out at a large text size', (tester) async {
      await pumpPapers(tester);
      expect(inCard('2025–26 admission test', '2025'), findsOneWidget);
      expect(inCard('2025–26 admission test', '–26'), findsOneWidget);
      await pumpPapers(tester, textScale: 2);
      expect(find.text('–26'), findsNothing);
    });

    testWidgets('a row opens the paper details', (tester) async {
      await pumpPapers(tester);
      await tap(tester, find.text('2023–24 admission test (Set B)'));
      expect(find.byType(PaperDetailsScreen), findsOneWidget);
      expect(find.text('Paper details'), findsOneWidget);
    });
  });

  group('in Bangla', () {
    testWidgets('chips, search, sort, count and badges in Bangla, with Bangla digits', (tester) async {
      activity.value = CourseActivity(mocks: [testMock('P26', '62.5', 1)]);
      await pumpPapers(tester, locale: const Locale('bn'));
      final labels = [
        for (final chip in tester.widgetList<ChoiceChip>(find.byType(ChoiceChip))) (chip.label as Text).data,
      ];
      expect(labels, ['সব', '২০২০-এর দশক', '২০১০-এর দশক', '২০০০-এর দশক', 'বুকমার্ক']);
      expect(find.text('প্রশ্নপত্র খুঁজুন'), findsOneWidget);
      expect(find.text('নতুন আগে'), findsOneWidget);
      expect(find.text('৪টির মধ্যে ৪টি দেখানো হচ্ছে'), findsOneWidget);
      expect(inCard('২০২৫–২৬ ভর্তি পরীক্ষা', 'দেওয়া হয়েছে'), findsOneWidget);
      expect(inCard('২০২৫–২৬ ভর্তি পরীক্ষা', '২০২৫'), findsOneWidget);
      await search(tester, '২০১৮');
      expect(find.text('৪টির মধ্যে ১টি দেখানো হচ্ছে'), findsOneWidget);
      await search(tester, 'zzz');
      expect(find.text('কোনো প্রশ্নপত্র মেলেনি। অন্যভাবে খুঁজুন বা অন্য ফিল্টার বেছে নিন।'), findsOneWidget);
      expect(find.text('সব প্রশ্নপত্র দেখুন'), findsOneWidget);
    });
  });

  group('text scale 2.0 on a 360×690 phone', () {
    for (final locale in const [Locale('en'), Locale('bn')]) {
      for (final brightness in Brightness.values) {
        testWidgets('search, every chip, the sort menu and the empty states fit (${locale.languageCode}, '
            '${brightness.name})', (tester) async {
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
          tester.view.physicalSize = const Size(360, 690);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await pumpPapers(tester, locale: locale, textScale: 2, tall: false);
          expect(tester.takeException(), isNull);
          for (final key in ['papers-filter-all', 'papers-filter-2000', 'papers-filter-bookmarks', 'papers-sort']) {
            await tester.ensureVisible(find.byKey(Key(key)));
            await tester.pumpAndSettle();
            expect(find.byKey(Key(key)).hitTestable(), findsOneWidget, reason: key);
            expect(tester.getSize(find.byKey(Key(key))).height, greaterThanOrEqualTo(48), reason: '$key tap target');
          }
          await tap(tester, find.byKey(const Key('papers-sort')));
          expect(tester.takeException(), isNull);
          await tap(tester, find.text(locale.languageCode == 'bn' ? 'পুরোনো আগে' : 'Oldest first').last);
          // Back up to the chips (above the sort; the list builds only what is near the screen).
          await tester.dragUntilVisible(
            find.byKey(const Key('papers-filter-bookmarks')),
            find.byType(Scrollable).first,
            const Offset(0, 150),
          );
          await tap(tester, find.byKey(const Key('papers-filter-bookmarks')));
          expect(tester.takeException(), isNull);
          await tester.ensureVisible(find.byKey(const Key('papers-show-all')));
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('papers-show-all')).hitTestable(), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
