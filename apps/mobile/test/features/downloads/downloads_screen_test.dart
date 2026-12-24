// F063: Downloads (FR-3.5): every paper stored on this phone with its storage, delete one. From Settings → Storage.
// EN and BN; empty, error, a damaged copy; text scale 2.0 on a 360×690 phone. No network.
import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/features/downloads/data/downloads_data.dart';
import 'package:studyroom_course/features/downloads/presentation/downloads_screen.dart';
import 'package:studyroom_course/features/review/presentation/review_screen.dart';
import 'package:studyroom_course/app/router.dart';
import 'package:studyroom_course/core/db/bundle_revision.dart';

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

  /// Settings → Storage → Downloads.
  Future<void> open(WidgetTester tester, {Locale locale = const Locale('en'), double textScale = 1}) async {
    await pumpApp(tester, locale: locale, textScale: textScale, database: db);
    final bnUi = locale.languageCode == 'bn';
    await tester.tap(find.byTooltip(bnUi ? 'সেটিংস' : 'Settings'));
    await tester.pumpAndSettle();
    final row = find.text(bnUi ? 'ডাউনলোড করা প্রশ্নপত্র' : 'Downloaded papers');
    await tester.scrollUntilVisible(row, 200, scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.byType(DownloadsScreen), findsOneWidget);
  }

  Future<int> stored() async => (await db.downloads()).length;

  testWidgets('Settings shows the total; the screen lists each paper, newest first, with what it is and its size', (
    tester,
  ) async {
    await seed(tester);
    await pumpApp(tester, database: db);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    final summary = find.text('2 papers · 226 KB on this phone'); // 98 524 + 126 977 bytes, rounded up
    await tester.scrollUntilVisible(summary, 200, scrollable: find.byType(Scrollable).last);
    expect(summary, findsOneWidget);
    await tester.tap(find.text('Downloaded papers'));
    await tester.pumpAndSettle();
    expect(find.text('Downloads'), findsOneWidget);
    expect(find.text('2 papers · 226 KB on this phone'), findsOneWidget);
    expect(find.textContaining('downloads again when you open it online'), findsOneWidget);
    final first = tester.getTopLeft(find.text('2025–26 admission test'));
    final second = tester.getTopLeft(find.text('2024–25 admission test'));
    expect(first.dy, lessThan(second.dy), reason: 'newest download first');
    expect(find.text('DU · Science Unit (Unit A / Ka) · English version'), findsOneWidget);
    expect(find.textContaining('· Bangla version'), findsOneWidget);
    expect(find.text('99 KB'), findsOneWidget);
    expect(find.text('127 KB'), findsOneWidget);
    expect(find.byTooltip('Delete 2025–26 admission test'), findsOneWidget);
  });

  testWidgets('Delete asks first; Cancel keeps it', (tester) async {
    await seed(tester);
    await open(tester);
    await tester.tap(find.byTooltip('Delete 2025–26 admission test'));
    await tester.pumpAndSettle();
    expect(find.text('Delete this download?'), findsOneWidget);
    expect(find.textContaining('Fix my mistakes use only downloaded papers'), findsOneWidget);
    expect(find.textContaining('Your results and reviews stay'), findsWidgets);
    await tester.tap(find.text('Cancel'));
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
      expect(find.text('2025–26 admission test was deleted from this phone.'), findsOneWidget);
      expect(await tester.runAsync(() async => (await db.storedReleases()).keys.toList()), ['DU_A_2024-25']);
      expect(find.text('2025–26 admission test'), findsNothing);
      expect(find.text('1 paper · 127 KB on this phone'), findsOneWidget);
      expect(container.read(bundleRevisionProvider), greaterThan(revision), reason: 'practice reads its papers again');
      final exams = await tester.runAsync(() => db.select(db.examSessions).get());
      expect(exams!.single.attemptId, 'a1', reason: 'an exam keeps its own copy of the paper it ran (D-030)');
    },
  );

  testWidgets('Past papers stops saying "Saved on this phone" for a deleted paper (FR-3.2)', (tester) async {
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
    const saved = 'Saved on this phone, works offline';
    await tester.tap(find.text('Papers'));
    await tester.pumpAndSettle();
    expect(find.text(saved), findsOneWidget);
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    final row = find.text('Downloaded papers');
    await tester.scrollUntilVisible(row, 200, scrollable: find.byType(Scrollable).last);
    await tester.tap(row);
    await tester.pumpAndSettle();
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
      overrides: [deleteDownloadProvider.overrideWithValue((_) => Future.error(StateError('storage')))],
    );
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    final row = find.text('Downloaded papers');
    await tester.scrollUntilVisible(row, 200, scrollable: find.byType(Scrollable).last);
    await tester.tap(row);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete 2025–26 admission test'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(find.text("Couldn't delete the download. Try again."), findsOneWidget);
    expect(find.text('2025–26 admission test'), findsOneWidget);
  });

  testWidgets('while a delete runs its button is off, so a second tap deletes nothing twice', (tester) async {
    await seed(tester);
    final gate = Completer<void>();
    var calls = 0;
    await pumpApp(
      tester,
      database: db,
      overrides: [
        deleteDownloadProvider.overrideWithValue((_) {
          calls++;
          return gate.future;
        }),
      ],
    );
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    final row = find.text('Downloaded papers');
    await tester.scrollUntilVisible(row, 200, scrollable: find.byType(Scrollable).last);
    await tester.tap(row);
    await tester.pumpAndSettle();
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
    expect(find.text('0 papers · 0 KB on this phone'), findsOneWidget);
    expect(find.textContaining('No papers are downloaded on this phone yet'), findsOneWidget);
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
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    final row = find.text('Downloaded papers');
    await tester.scrollUntilVisible(row, 200, scrollable: find.byType(Scrollable).last);
    await tester.tap(row);
    await tester.pumpAndSettle();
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
    expect(find.text('২টি প্রশ্নপত্র · এই ফোনে ২২৬ কেবি'), findsOneWidget);
    expect(find.text('২০২৫–২৬ ভর্তি পরীক্ষা'), findsOneWidget);
    expect(find.textContaining('ইংরেজি ভার্সন'), findsOneWidget);
    expect(find.text('৯৯ কেবি'), findsOneWidget);
    await tester.tap(find.byTooltip('২০২৫–২৬ ভর্তি পরীক্ষা মুছুন'));
    await tester.pumpAndSettle();
    expect(find.text('এই ডাউনলোড মুছবেন?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'মুছুন'));
    await tester.pumpAndSettle();
    expect(find.text('২০২৫–২৬ ভর্তি পরীক্ষা এই ফোন থেকে মুছে ফেলা হয়েছে।'), findsOneWidget);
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
        final delete = find.byTooltip(bnUi ? '২০২৫–২৬ ভর্তি পরীক্ষা মুছুন' : 'Delete 2025–26 admission test');
        // below the summary at this size: the list scrolls
        await tester.scrollUntilVisible(delete, 200, scrollable: find.byType(Scrollable).last);
        await tester.pumpAndSettle();
        expect(delete.hitTestable(), findsOneWidget);
        expect(tester.getSize(delete).height, greaterThanOrEqualTo(48));
        await tester.tap(delete);
        await tester.pumpAndSettle();
        final confirm = find.widgetWithText(FilledButton, bnUi ? 'মুছুন' : 'Delete');
        await tester.ensureVisible(confirm);
        await tester.pumpAndSettle();
        expect(confirm.hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });
}

/// Past papers' "downloaded" state read from the real database, as the remote repository does.
class _StoredPapers extends FakePapersRepository {
  _StoredPapers(this.db);

  final AppDatabase db;

  @override
  Future<Map<String, String>> downloaded() => db.storedReleases();
}
