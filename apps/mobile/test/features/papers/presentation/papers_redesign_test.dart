// F093: Past papers, Redesign 2.0: search, the decade and Bookmarks chips, the sort order, the In progress / Done
// badges, the year block, and a row opening the paper's details. EN and BN; text scale 2.0 on a 360×690 phone.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/theme/sheet.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/db/saved_papers_store.dart';
import 'package:studyroom_course/core/widgets/sheet_hero.dart';
import 'package:studyroom_course/features/course_home/domain/home.dart';
import 'package:studyroom_course/features/papers/presentation/paper_cover.dart';
import 'package:studyroom_course/features/papers/presentation/paper_details_screen.dart';
import 'package:studyroom_course/features/papers/presentation/papers_screen.dart';

import '../../../helpers/activity_fakes.dart';
import '../../../helpers/app_harness.dart';
import '../../../helpers/exam_fakes.dart';
import '../../../helpers/papers_fakes.dart';

final now = DateTime.utc(2026, 12, 23, 10);

/// A paper's cover.
Finder cover(String noteCode) => find.byKey(ValueKey(noteCode));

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

  /// The papers shown, in reading order.
  List<String> codes(WidgetTester tester) {
    final shown = [
      for (final code in ['P26', 'P24', 'P19', 'P10'])
        if (cover(code).evaluate().isNotEmpty) (code, tester.getTopLeft(cover(code))),
    ]..sort((a, b) => a.$2.dy == b.$2.dy ? a.$2.dx.compareTo(b.$2.dx) : a.$2.dy.compareTo(b.$2.dy));
    return [for (final (code, _) in shown) code];
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// Types [text] in the search, which opens from its button.
  Future<void> search(WidgetTester tester, String text) async {
    if (find.byKey(const Key('papers-search')).evaluate().isEmpty) {
      await tap(tester, find.byKey(const Key('papers-search-open')));
    }
    await tester.enterText(find.byKey(const Key('papers-search')), text);
    await tester.pumpAndSettle();
  }

  group('search', () {
    testWidgets('narrows the list as you type, says how many are shown; the clear button brings all back', (
      tester,
    ) async {
      await pumpPapers(tester);
      expect(find.textContaining('4 papers'), findsOneWidget);
      expect(find.byTooltip('Search papers'), findsOneWidget);
      await search(tester, '2023');
      expect(codes(tester), ['P24']);
      expect(find.textContaining('1 paper'), findsOneWidget);
      await tap(tester, find.byTooltip('Clear search'));
      expect(codes(tester), hasLength(4));
      expect(find.byTooltip('Clear search'), findsNothing);
      expect(find.byKey(const Key('papers-search')), findsNothing);
    });

    testWidgets('finds a set label, a year with a hyphen, Bangla digits, any case', (tester) async {
      await pumpPapers(tester);
      await search(tester, 'set b');
      expect(codes(tester), ['P24']);
      await search(tester, '2018-19');
      expect(codes(tester), ['P19']);
      await search(tester, '২০০৯');
      expect(codes(tester), ['P10']);
      await search(tester, 'ADMISSION');
      expect(codes(tester), hasLength(4));
    });

    testWidgets('finds the version by its name in either language, whichever language is shown', (tester) async {
      await pumpPapers(tester);
      await search(tester, 'bangla version');
      expect(codes(tester), hasLength(4));
      await search(tester, 'বাংলা');
      expect(codes(tester), hasLength(4));
      await search(tester, 'english');
      expect(codes(tester), isEmpty, reason: 'a Bangla course');
    });

    testWidgets('the count is a live region, so TalkBack reads the new number', (tester) async {
      await pumpPapers(tester);
      final live = tester.widget<Semantics>(
        find.ancestor(of: find.textContaining('4 papers'), matching: find.byType(Semantics)).first,
      );
      expect(live.properties.liveRegion, isTrue);
    });

    testWidgets('nothing matches: says so; Show all papers clears the search and the filter', (tester) async {
      await pumpPapers(tester);
      await tap(tester, find.byKey(const Key('papers-filter-2010')));
      await search(tester, 'zzz');
      expect(codes(tester), isEmpty);
      expect(find.text('No papers match. Try another search or filter.'), findsOneWidget);
      await tap(tester, find.byKey(const Key('papers-show-all')));
      expect(codes(tester), hasLength(4));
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
      expect(codes(tester), ['P24', 'P26']);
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
      expect(codes(tester), ['P24', 'P26']);
      expect(chip(tester, 'papers-filter-2020').selected, isTrue);
      expect(find.byTooltip('Sort papers: Oldest first'), findsOneWidget);
      expect(tester.widget<TextField>(find.byKey(const Key('papers-search'))).controller!.text, 'admission');
    });

    testWidgets('and survive opening a paper and coming back', (tester) async {
      await pumpPapers(tester);
      await search(tester, '2018');
      await tap(tester, cover('P19'));
      expect(find.byType(PaperDetailsScreen), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(codes(tester), ['P19']);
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
      expect(codes(tester), ['P26', 'P24']);
      expect(chip(tester, 'papers-filter-2020').selected, isTrue);
      expect(chip(tester, 'papers-filter-all').selected, isFalse);
      await tap(tester, find.byKey(const Key('papers-filter-2000')));
      expect(codes(tester), ['P10']);
      await tap(tester, find.byKey(const Key('papers-filter-all')));
      expect(codes(tester), hasLength(4));
    });

    testWidgets('Bookmarks: the bookmarked papers only; none yet says how to add one', (tester) async {
      await pumpPapers(tester);
      await tap(tester, find.byKey(const Key('papers-filter-bookmarks')));
      expect(codes(tester), isEmpty);
      expect(find.text('No bookmarks yet. Open a paper and tap the bookmark to keep it here.'), findsOneWidget);

      saved.saved = {'P19', 'P10'};
      await pumpPapers(tester);
      await tap(tester, find.byKey(const Key('papers-filter-bookmarks')));
      expect(codes(tester), ['P19', 'P10']);
    });

    testWidgets('a paper bookmarked from its details is under Bookmarks when you come back', (tester) async {
      await pumpPapers(tester);
      await tap(tester, cover('P19'));
      expect(find.byType(PaperDetailsScreen), findsOneWidget);
      await tap(tester, find.byKey(const Key('paper-bookmark')));
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await tap(tester, find.byKey(const Key('papers-filter-bookmarks')));
      expect(codes(tester), ['P19']);
    });
  });

  group('sort', () {
    testWidgets('newest first as listed; Oldest first reverses it, and the button says which', (tester) async {
      await pumpPapers(tester);
      expect(codes(tester).first, 'P26');
      expect(find.byTooltip('Sort papers: Newest first'), findsOneWidget);
      await tap(tester, find.byKey(const Key('papers-sort')));
      await tap(tester, find.text('Oldest first').last);
      expect(codes(tester), ['P10', 'P19', 'P24', 'P26']);
      expect(find.byTooltip('Sort papers: Oldest first'), findsOneWidget);
    });

    testWidgets('with a filter too', (tester) async {
      await pumpPapers(tester);
      await tap(tester, find.byKey(const Key('papers-filter-2020')));
      await tap(tester, find.byKey(const Key('papers-sort')));
      await tap(tester, find.text('Oldest first').last);
      expect(codes(tester), ['P24', 'P26']);
    });
  });

  group('each row', () {
    testWidgets('the best score on a paper handed in, In progress on the one running, nothing on the rest', (
      tester,
    ) async {
      activity.value = CourseActivity(mocks: [testMock('P26', '62.5', 1)]);
      await pumpPapers(
        tester,
        seed: (db) => seedRunningExam(db, noteCode: 'P24', endAt: now.add(const Duration(minutes: 30))),
      );
      expect(find.descendant(of: cover('P26'), matching: find.text('62.5%')), findsOneWidget);
      expect(find.descendant(of: cover('P24'), matching: find.text('In progress')), findsOneWidget);
      expect(find.text('In progress'), findsOneWidget);
      expect(find.descendant(of: cover('P19'), matching: find.textContaining('%')), findsNothing);
    });

    testWidgets('the cover: its year in bubbles on its own colour, the same wherever the list puts it', (tester) async {
      await pumpPapers(tester);
      CoverYear year(String code) =>
          tester.widget<CoverYear>(find.descendant(of: cover(code), matching: find.byType(CoverYear)));
      Color? colour(String code) =>
          tester.widget<SheetHero>(find.descendant(of: cover(code), matching: find.byType(SheetHero))).color;
      expect(year('P26').academicYear, '2025-26');
      expect(colour('P26'), SheetPalette.cover(0));
      expect(colour('P10'), SheetPalette.cover(3));
      await tap(tester, find.byKey(const Key('papers-filter-2000')));
      expect(colour('P10'), SheetPalette.cover(3), reason: 'alone in the list, still its own colour');
    });

    testWidgets("a cover opens the paper's page", (tester) async {
      await pumpPapers(tester);
      await tap(tester, cover('P24'));
      expect(find.byType(PaperDetailsScreen), findsOneWidget);
      expect(find.text('2023–24 admission test (Set B)'), findsOneWidget);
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
      expect(find.byTooltip('প্রশ্নপত্র খোঁজো'), findsOneWidget);
      expect(find.byTooltip('প্রশ্নপত্র সাজাও: নতুন আগে'), findsOneWidget);
      expect(find.textContaining('৪টা'), findsOneWidget);
      expect(find.descendant(of: cover('P26'), matching: find.text('৬২.৫%')), findsOneWidget);
      await search(tester, '২০১৮');
      expect(find.textContaining('১টা'), findsOneWidget);
      await search(tester, 'zzz');
      expect(find.text('কোনো প্রশ্নপত্র মেলেনি। অন্যভাবে খোঁজো বা অন্য বাছাই করো।'), findsOneWidget);
      expect(find.text('সব প্রশ্নপত্র দেখো'), findsOneWidget);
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
          for (final key in ['papers-sort', 'papers-filter-all', 'papers-filter-2000', 'papers-filter-bookmarks']) {
            await tester.ensureVisible(find.byKey(Key(key)));
            await tester.pumpAndSettle();
            expect(find.byKey(Key(key)).hitTestable(), findsOneWidget, reason: key);
            expect(tester.getSize(find.byKey(Key(key))).height, greaterThanOrEqualTo(48), reason: '$key tap target');
          }
          await tester.drag(find.byType(Scrollable).first, const Offset(0, 2000)); // back to the top
          await tester.pumpAndSettle();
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
