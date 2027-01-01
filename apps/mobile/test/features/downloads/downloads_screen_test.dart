// F063: Downloads (FR-3.5): every paper stored on this phone with its storage, delete one. From Profile (F099).
// EN and BN; empty, error, a damaged copy; text scale 2.0 on a 360×690 phone. No network.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/router.dart';
import 'package:studyroom_course/app/theme/icons.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/db/bundle_revision.dart';
import 'package:studyroom_course/core/subjects/subject_look.dart';
import 'package:studyroom_course/features/downloads/data/downloads_data.dart';
import 'package:studyroom_course/features/downloads/presentation/downloads_screen.dart';
import 'package:studyroom_course/features/papers/data/catalog.dart';
import 'package:studyroom_course/features/review/presentation/review_screen.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/exam_fakes.dart';
import '../../helpers/papers_fakes.dart';

void main() {
  late AppDatabase db;
  final en = File('assets/demo/DU_A_2025-26_EN@v2-2026-12-13.json').readAsStringSync(); // 98 524 bytes
  final bn = File('assets/demo/DU_A_2024-25@v2-2026-12-13.json').readAsStringSync(); // 126 977 bytes

  setUp(() => db = memoryDatabase());

  Future<void> seed(WidgetTester tester, {bool broken = false}) => tester.runAsync(() async {
    await db.saveBundle(
      noteCode: 'DU_A_2025-26_EN',
      release: 'v2-2026-12-13',
      etag: null,
      json: en,
      at: DateTime.utc(2026, 12, 22),
    );
    await db.saveBundle(
      noteCode: 'DU_A_2024-25',
      release: 'v2-2026-12-13',
      etag: null,
      json: bn,
      at: DateTime.utc(2026, 12, 20),
    );
    if (broken) {
      await db.saveBundle(noteCode: 'BROKEN', release: 'v1', etag: null, json: '{', at: DateTime.utc(2026, 12, 1));
    }
  });

  /// Profile → Downloads. The target's papers are all stored too unless [papers] says otherwise, so the stored list
  /// is the only one with these names.
  Future<void> open(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    double textScale = 1,
    FakePapersRepository? papers,
  }) async {
    await pumpApp(tester, locale: locale, textScale: textScale, database: db, papers: papers ?? _allStored());
    await openDownloads(tester, bn: locale.languageCode == 'bn');
    expect(find.byType(DownloadsScreen), findsOneWidget);
  }

  Future<int> stored() async => (await db.downloads()).length;
  Future<List<StoredDownload>> stored0() => db.downloads();

  testWidgets('Profile shows the total; the screen lists each paper, newest first, with what it is and its size', (
    tester,
  ) async {
    await seed(tester);
    await pumpApp(tester, database: db, papers: _allStored());
    await openProfile(tester);
    final summary = find.text('2 papers · 226 KB'); // 98 524 + 126 977 bytes, rounded up
    await tester.scrollUntilVisible(summary, 200, scrollable: find.byType(Scrollable).last);
    expect(summary, findsOneWidget);
    await tester.tap(find.text('Downloads'));
    await tester.pumpAndSettle();
    expect(find.text('Downloads'), findsOneWidget);
    expect(find.text('2 papers · 226 KB'), findsOneWidget);
    expect(find.textContaining('downloads again when you open it online'), findsOneWidget);
    final first = tester.getTopLeft(find.text('2025–26 admission test'));
    final second = tester.getTopLeft(find.text('2024–25 admission test'));
    expect(first.dy, lessThan(second.dy), reason: 'newest download first');
    expect(find.text('DU · Science Unit (Unit A / Ka) · English version'), findsOneWidget);
    expect(find.textContaining('· Bangla version'), findsOneWidget);
    expect(find.text('99 KB'), findsOneWidget);
    expect(find.text('127 KB'), findsOneWidget);
    expect(find.text('Works offline'), findsNWidgets(2));
    expect(find.byTooltip('Delete 2025–26 admission test'), findsOneWidget);
  });

  testWidgets('Delete asks first; Keep it keeps it', (tester) async {
    await seed(tester);
    await open(tester);
    await tester.tap(find.byTooltip('Delete 2025–26 admission test'));
    await tester.pumpAndSettle();
    expect(find.text('Delete this download?'), findsOneWidget);
    expect(find.textContaining('2025–26 admission test only leaves this phone. Your results stay'), findsOneWidget);
    expect(find.textContaining('Practice and Fix mistakes use only the papers on this phone'), findsOneWidget);
    await tester.tap(find.text('Keep it'));
    await tester.pumpAndSettle();
    expect(await tester.runAsync(stored), 2);
  });

  testWidgets(
    'Delete removes it from the phone and the list; the total, practice and stored exams follow; others stay',
    (tester) async {
      await seed(tester);
      await tester.runAsync(
        () => seedSubmittedExam(db, attemptId: 'a1', startedAt: DateTime.utc(2026, 12, 21), result: resultText()),
      );
      await open(tester);
      final container = ProviderScope.containerOf(tester.element(find.byType(DownloadsScreen)));
      final revision = container.read(bundleRevisionProvider);
      await tester.tap(find.byTooltip('Delete 2025–26 admission test'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(find.text('2025–26 admission test is deleted from this phone.'), findsOneWidget);
      expect(await tester.runAsync(() async => (await db.storedReleases()).keys.toList()), ['DU_A_2024-25']);
      expect(find.text('2025–26 admission test'), findsNothing);
      expect(find.text('1 paper · 127 KB'), findsOneWidget);
      expect(container.read(bundleRevisionProvider), greaterThan(revision), reason: 'practice reads its papers again');
      final exams = await tester.runAsync(() => db.select(db.examSessions).get());
      expect(exams!.single.attemptId, 'a1', reason: 'an exam keeps its own copy of the paper it ran (D-030)');
    },
  );

  testWidgets('Past papers stops saying "On this phone" for a deleted paper (FR-3.2)', (tester) async {
    await tester.runAsync(
      () => db.saveBundle(
        noteCode: 'DU_A_2025-26',
        release: 'v1-2026-12-14',
        etag: null,
        json: bn,
        at: DateTime.utc(2026, 12, 22),
      ),
    );
    await pumpApp(tester, database: db, papers: _StoredPapers(db));
    const saved = 'On this phone';
    await tester.tap(find.text('Papers'));
    await tester.pumpAndSettle();
    expect(find.text(saved), findsOneWidget);
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    await openDownloads(tester);
    await tester.tap(find.byTooltip('Delete 2024–25 admission test'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Papers'));
    await tester.pumpAndSettle();
    expect(find.text(saved), findsNothing, reason: 'the Papers tab stayed alive under Settings: it must read again');
  });

  testWidgets("a stored attempt's review still opens after its paper's download is deleted (D-030)", (tester) async {
    await tester.runAsync(() async {
      await seedSubmittedExam(
        db,
        attemptId: 'a1',
        startedAt: DateTime.utc(2026, 12, 21),
        answers: const {'q1': 'A'},
        result: resultText(),
      );
      await db.saveBundle(
        noteCode: 'DU_A_2025-26',
        release: 'v1-test',
        etag: null,
        json: paperText(),
        at: DateTime.utc(2026, 12, 22),
      );
      await db.deleteBundle('DU_A_2025-26');
      expect(await db.bundle('DU_A_2025-26'), isNull);
    });
    await pumpApp(tester, database: db);
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).read(routerProvider).go('/review/a1');
    await tester.pumpAndSettle();
    expect(find.byType(ReviewScreen), findsOneWidget);
    expect(find.text("This paper can't be shown on this phone."), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a delete that fails says so and keeps the paper listed', (tester) async {
    await seed(tester);
    await pumpApp(
      tester,
      database: db,
      papers: _allStored(),
      overrides: [deleteDownloadProvider.overrideWithValue((_) => Future.error(StateError('storage')))],
    );
    await openDownloads(tester);
    await tester.tap(find.byTooltip('Delete 2025–26 admission test'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(find.text("The download couldn't be deleted. Try again."), findsOneWidget);
    expect(find.text('2025–26 admission test'), findsOneWidget);
  });

  testWidgets('while a delete runs its button is off, so a second tap deletes nothing twice', (tester) async {
    await seed(tester);
    final gate = Completer<void>();
    var calls = 0;
    await pumpApp(
      tester,
      database: db,
      papers: _allStored(),
      overrides: [
        deleteDownloadProvider.overrideWithValue((_) {
          calls++;
          return gate.future;
        }),
      ],
    );
    await openDownloads(tester);
    final delete = find.byTooltip('Delete 2025–26 admission test');
    await tester.tap(delete);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    final button = tester.widget<IconButton>(find.ancestor(of: delete, matching: find.byType(IconButton)));
    expect(button.onPressed, isNull);
    await tester.tap(delete, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('Delete this download?'), findsNothing);
    gate.complete();
    await tester.pumpAndSettle();
    expect(calls, 1);
  });

  testWidgets('nothing downloaded: says how a paper gets here', (tester) async {
    await open(tester);
    expect(find.text('0 papers · 0 KB'), findsOneWidget);
    expect(find.textContaining('No papers on this phone yet'), findsOneWidget);
  });

  testWidgets("a damaged copy is listed by its code and can be deleted", (tester) async {
    await seed(tester, broken: true);
    await open(tester);
    final broken = find.text('Paper BROKEN');
    await tester.scrollUntilVisible(broken, 200, scrollable: find.byType(Scrollable).last);
    expect(find.text('1 KB'), findsOneWidget);
    await tester.tap(find.byTooltip('Delete Paper BROKEN'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(await tester.runAsync(stored), 2);
  });

  testWidgets('the list can\'t be read: says so, and Try again reads it again', (tester) async {
    var reads = 0;
    await pumpApp(
      tester,
      database: db,
      overrides: [
        downloadsProvider.overrideWith((ref) {
          reads++;
          return Stream.error(StateError('storage'));
        }),
      ],
    );
    await openDownloads(tester);
    expect(find.text("Couldn't read the downloads on this phone."), findsOneWidget);
    final before = reads;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(reads, greaterThan(before));
  });

  testWidgets('Bangla: names, version, digits and units', (tester) async {
    await seed(tester);
    await open(tester, locale: const Locale('bn'));
    expect(find.text('ডাউনলোড'), findsOneWidget);
    expect(find.text('২টা প্রশ্নপত্র · ২২৬ কেবি'), findsOneWidget);
    expect(find.text('২০২৫–২৬ ভর্তি পরীক্ষা'), findsOneWidget);
    expect(find.textContaining('ইংরেজি ভার্সন'), findsOneWidget);
    expect(find.text('৯৯ কেবি'), findsOneWidget);
    await tester.tap(find.byTooltip('২০২৫–২৬ ভর্তি পরীক্ষা মোছো'));
    await tester.pumpAndSettle();
    expect(find.text('এই ডাউনলোড মুছে ফেলবে?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'মুছে ফেলো'));
    await tester.pumpAndSettle();
    expect(find.text('২০২৫–২৬ ভর্তি পরীক্ষা এই ফোন থেকে মুছে গেছে।'), findsOneWidget);
  });

  group('the new look (F099)', () {
    /// The storage bar: [target] bubbles of the target's papers, then [other] of other courses', and no more.
    void expectBar(WidgetTester tester, {required int target, required int other}) {
      final context = tester.element(find.byType(DownloadsScreen));
      final bar = find.descendant(of: find.byKey(const Key('downloads-bar')), matching: find.byType(CustomPaint));
      final bubbles = paints;
      for (var i = 0; i < target; i++) {
        bubbles.circle(color: Theme.of(context).colorScheme.primary);
      }
      for (var i = 0; i < other; i++) {
        bubbles.circle(color: SubjectLook.chemistry.colors(context).fill);
      }
      expect(bar, bubbles);
      expect(bar, paintsExactlyCountTimes(#drawCircle, target + other));
    }

    testWidgets('the storage card splits the papers between the target and other courses, in words too', (
      tester,
    ) async {
      await seed(tester); // the target's (DU-A-bn) 2024–25 paper, 127 KB; DU-A-en's 2025–26, 99 KB
      await open(tester);
      expect(find.text('2 papers · 226 KB'), findsOneWidget);
      expect(find.byKey(const Key('downloads-bar')), findsOneWidget);
      expect(find.text('Your target 127 KB'), findsOneWidget);
      expect(find.text('Other courses 99 KB'), findsOneWidget);
      // the bar is drawn only: its words say the same
      expect(
        find.ancestor(of: find.byKey(const Key('downloads-bar')), matching: find.byType(ExcludeSemantics)),
        findsWidgets,
      );
      expectBar(tester, target: 8, other: 6); // 126 977 and 98 524 of 225 501 bytes, in 14 bubbles
    });

    testWidgets('everything stored is the target\'s: one part, no "other courses"', (tester) async {
      await tester.runAsync(
        () => db.saveBundle(
          noteCode: 'DU_A_2024-25',
          release: 'v1',
          etag: null,
          json: bn,
          at: DateTime.utc(2026, 12, 20),
        ),
      );
      await open(tester);
      expect(find.text('Your target 127 KB'), findsOneWidget);
      expect(find.textContaining('Other courses'), findsNothing);
    });

    testWidgets('nothing stored: no bar (no made-up split)', (tester) async {
      await open(tester);
      expect(find.byKey(const Key('downloads-bar')), findsNothing);
    });

    testWidgets('each stored paper says Ready offline, with an icon, beside its size', (tester) async {
      await seed(tester);
      await open(tester);
      final row = find.byKey(const ValueKey(('download', 'DU_A_2024-25')));
      expect(find.descendant(of: row, matching: find.text('2024–25 admission test')), findsOneWidget);
      expect(find.descendant(of: row, matching: find.text('Works offline')), findsOneWidget);
      expect(find.descendant(of: row, matching: find.byIcon(AppIcons.downloaded)), findsWidgets);
      expect(find.descendant(of: row, matching: find.text('127 KB')), findsOneWidget);
    });

    testWidgets('the target\'s papers not on this phone: Download stores it, and it moves up to the stored list', (
      tester,
    ) async {
      final papers = _Downloading(db, ranked: true);
      await open(tester, papers: papers);
      expect(find.text('Not downloaded yet'), findsOneWidget);
      expect(find.text('Not on this phone'), findsNWidgets(2));
      expect(find.byTooltip('Download 2024–25 admission test'), findsOneWidget);
      // a ranked-only paper is started on course-service, never from a stored copy (F050): not offered
      expect(find.byTooltip('Download 2023–24 admission test'), findsNothing);
      final get = find.byTooltip('Download 2025–26 admission test');
      await tester.scrollUntilVisible(get, 150, scrollable: find.byType(Scrollable).last);
      await tester.tap(get);
      await tester.pumpAndSettle();
      expect(papers.bundleCalls, 1);
      expect(find.text('2025–26 admission test is on this phone now.'), findsOneWidget);
      expect(await tester.runAsync(() async => (await db.storedReleases()).keys.toList()), ['DU_A_2025-26']);
      expect(find.byTooltip('Download 2025–26 admission test'), findsNothing);
      // in the stored list now (the test bundle carries no year, so it is listed by its code)
      expect(find.byKey(const ValueKey(('download', 'DU_A_2025-26'))), findsOneWidget);
      expect(find.byKey(const ValueKey(('missing', 'DU_A_2025-26'))), findsNothing);
      expect(find.textContaining('1 paper · '), findsOneWidget);
    });

    testWidgets('while a download runs it says so and can\'t be tapped again; one that fails says so and stays', (
      tester,
    ) async {
      final papers = _Downloading(db)..gate = Completer<void>();
      await open(tester, papers: papers);
      final get = find.byTooltip('Download 2025–26 admission test');
      await tester.tap(get);
      await tester.pump();
      expect(find.text('Downloading'), findsOneWidget);
      expect(find.bySemanticsLabel('Downloading'), findsWidgets);
      expect(get, findsNothing, reason: 'the button gives way to the spinner');
      papers.downloadFails = StateError('offline');
      papers.gate!.complete();
      await tester.pumpAndSettle();
      expect(papers.bundleCalls, 1);
      expect(find.text("It couldn't be downloaded. Check your internet and try again."), findsOneWidget);
      expect(get, findsOneWidget);
      expect(await tester.runAsync(stored0), isEmpty);
    });

    testWidgets('demo: every paper is in the app, so none is offered for download', (tester) async {
      // nothing marked stored: only the demo itself keeps the download list away (it downloads nothing)
      await pumpApp(tester, token: null, database: db, papers: FakePapersRepository());
      await tester.ensureVisible(find.text('Look around first'));
      await tester.tap(find.text('Look around first'));
      await tester.pumpAndSettle();
      await openDownloads(tester);
      expect(find.text('Not downloaded yet'), findsNothing);
      expect(find.byIcon(AppIcons.download), findsNothing);
    });

    testWidgets('a ranked-only paper\'s copy never says Ready offline: it starts online', (tester) async {
      await tester.runAsync(() async {
        // a copy served without its answers (F050), of a paper the target doesn't list
        final withheld = (jsonDecode(paperText(noteCode: 'DU_X_RANKED')) as Map<String, Object?>)
          ..['answers_withheld'] = true;
        await db.saveBundle(
          noteCode: 'DU_X_RANKED',
          release: 'v1',
          etag: null,
          json: jsonEncode(withheld),
          at: DateTime.utc(2026, 12, 23),
        );
        // and the target's own ranked-only paper, whose copy (answers since handed in) has no flag
        await db.saveBundle(
          noteCode: 'DU_A_2023-24',
          release: 'v1',
          etag: null,
          json: paperText(noteCode: 'DU_A_2023-24'),
          at: DateTime.utc(2026, 12, 22),
        );
      });
      await open(tester, papers: _Downloading(db, ranked: true));
      for (final code in ['DU_X_RANKED', 'DU_A_2023-24']) {
        final row = find.byKey(ValueKey(('download', code)));
        expect(
          find.descendant(of: row, matching: find.text('Ranked mock: starts online')),
          findsOneWidget,
          reason: code,
        );
        expect(
          find.descendant(of: row, matching: find.text('Works offline')),
          findsNothing,
          reason: code,
        );
      }
    });

    testWidgets('a damaged copy says it can\'t be read, not Ready offline', (tester) async {
      await seed(tester, broken: true);
      await open(tester);
      final row = find.byKey(const ValueKey(('download', 'BROKEN')));
      await tester.scrollUntilVisible(row, 200, scrollable: find.byType(Scrollable).last);
      expect(find.descendant(of: row, matching: find.text("Can't be read: delete it")), findsOneWidget);
      expect(find.descendant(of: row, matching: find.text('Works offline')), findsNothing);
      expect(find.text('Works offline'), findsNWidgets(2), reason: 'the two readable copies still do');
    });

    testWidgets('a copy that is JSON but has no questions can\'t be read either', (tester) async {
      await tester.runAsync(
        () => db.saveBundle(
          noteCode: 'NOQ',
          release: 'v1',
          etag: null,
          json: '{"note_code":"NOQ"}',
          at: DateTime.utc(2026, 12, 2),
        ),
      );
      await open(tester);
      final row = find.byKey(const ValueKey(('download', 'NOQ')));
      expect(find.descendant(of: row, matching: find.text("Can't be read: delete it")), findsOneWidget);
      expect(find.descendant(of: row, matching: find.text('Works offline')), findsNothing);
    });

    for (final (error, words) in [
      (const CourseApiUnauthorized('bundle'), 'Sign in again to download papers.'),
      (const CourseApiNotFound('bundle'), 'This paper is no longer in your course.'),
    ]) {
      testWidgets('a download refused (${error.runtimeType}) says why', (tester) async {
        final papers = _Downloading(db)..downloadFails = error;
        await open(tester, papers: papers);
        await tester.tap(find.byTooltip('Download 2025–26 admission test'));
        await tester.pumpAndSettle();
        expect(find.text(words), findsOneWidget);
        expect(await tester.runAsync(stored0), isEmpty);
      });
    }

    testWidgets('dark: the card, the legend and the rows draw without overflow at text scale 2.0', (tester) async {
      tester.view.physicalSize = const Size(360, 690);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await seed(tester);
      await open(tester, textScale: 2, papers: _Downloading(db));
      expect(Theme.of(tester.element(find.byType(DownloadsScreen))).brightness, Brightness.dark);
      final width = tester.getSize(find.byKey(const Key('downloads-bar'))).width;
      final bubbles = (width / 22).floor();
      final mine = (bubbles * 126977 / 225501).round();
      expectBar(tester, target: mine, other: bubbles - mine); // the dark theme's own steps
      await tester.scrollUntilVisible(
        find.byTooltip('Download 2025–26 admission test'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('Bangla: the card, the legend, the headings and the Download label', (tester) async {
      await seed(tester);
      await open(tester, locale: const Locale('bn'), papers: _Downloading(db));
      expect(find.text('২টা প্রশ্নপত্র · ২২৬ কেবি'), findsOneWidget);
      expect(find.text('তোমার লক্ষ্য ১২৭ কেবি'), findsOneWidget);
      expect(find.text('অন্য কোর্স ৯৯ কেবি'), findsOneWidget);
      expect(find.text('ফোনে আছে'), findsOneWidget);
      expect(find.text('ইন্টারনেট ছাড়াও চলবে'), findsNWidgets(2));
      await tester.scrollUntilVisible(find.text('এখনো নামানো হয়নি'), 150, scrollable: find.byType(Scrollable).last);
      expect(find.byTooltip('২০২৫–২৬ ভর্তি পরীক্ষা নামাও'), findsOneWidget);
    });

    for (final locale in const [Locale('en'), Locale('bn')]) {
      testWidgets('text scale 2.0 on 360×690 (${locale.languageCode}): the legend and a Download button fit', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(360, 690);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await seed(tester);
        await open(tester, locale: locale, textScale: 2, papers: _Downloading(db));
        expect(tester.takeException(), isNull);
        final bnUi = locale.languageCode == 'bn';
        final get = find.byTooltip(bnUi ? '২০২৫–২৬ ভর্তি পরীক্ষা নামাও' : 'Download 2025–26 admission test');
        await tester.scrollUntilVisible(get, 200, scrollable: find.byType(Scrollable).last);
        await tester.pumpAndSettle();
        expect(get.hitTestable(), findsOneWidget);
        expect(tester.getSize(get).height, greaterThanOrEqualTo(48));
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('text scale 2.0 on a 360×690 phone', () {
    for (final locale in const [Locale('en'), Locale('bn')]) {
      testWidgets('rows, the delete button and the dialog fit (${locale.languageCode})', (tester) async {
        tester.view.physicalSize = const Size(360, 690);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await seed(tester);
        await open(tester, locale: locale, textScale: 2);
        expect(tester.takeException(), isNull);
        final bnUi = locale.languageCode == 'bn';
        final delete = find.byTooltip(bnUi ? '২০২৫–২৬ ভর্তি পরীক্ষা মোছো' : 'Delete 2025–26 admission test');
        // below the summary at this size: the list scrolls
        await tester.scrollUntilVisible(delete, 200, scrollable: find.byType(Scrollable).last);
        await tester.pumpAndSettle();
        expect(delete.hitTestable(), findsOneWidget);
        expect(tester.getSize(delete).height, greaterThanOrEqualTo(48));
        await tester.tap(delete);
        await tester.pumpAndSettle();
        final confirm = find.widgetWithText(FilledButton, bnUi ? 'মুছে ফেলো' : 'Delete');
        await tester.ensureVisible(confirm);
        await tester.pumpAndSettle();
        expect(confirm.hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });
}

/// The target's (DU-A-bn) papers, both marked stored: Downloads offers none of them for download.
FakePapersRepository _allStored() =>
    FakePapersRepository()..stored = {'DU_A_2025-26': 'v1-2026-12-14', 'DU_A_2024-25': 'v1-2026-12-14'};

/// The target (DU-A-bn) with a ranked-only paper when [ranked]; "downloaded" from the real database, and a bundle
/// fetched is stored there, as the remote repository does. [gate] holds a fetch; [downloadFails] makes it fail.
class _Downloading extends FakePapersRepository {
  _Downloading(this.db, {bool ranked = false})
    : super(
        sets: {
          ...testSets(),
          'DU-A-bn': [
            testSet('DU_A_2025-26', '2025-26'),
            testSet('DU_A_2024-25', '2024-25'),
            if (ranked) testSet('DU_A_2023-24', '2023-24', ranked: true),
          ],
        },
      );

  final AppDatabase db;
  Completer<void>? gate;
  Object? downloadFails;

  @override
  Future<Map<String, String>> downloaded() => db.storedReleases();

  @override
  Future<Bundle> bundle(String noteCode) async {
    bundleCalls++;
    await gate?.future;
    if (downloadFails case final error?) throw error;
    final text = paperText(noteCode: noteCode, release: 'v1-2026-12-14');
    await db.saveBundle(
      noteCode: noteCode,
      release: 'v1-2026-12-14',
      etag: null,
      json: text,
      at: DateTime.utc(2026, 12, 26),
    );
    return Bundle.parse(noteCode, text);
  }
}

/// Past papers' "downloaded" state read from the real database, as the remote repository does.
class _StoredPapers extends FakePapersRepository {
  _StoredPapers(this.db);

  final AppDatabase db;

  @override
  Future<Map<String, String>> downloaded() => db.storedReleases();
}
