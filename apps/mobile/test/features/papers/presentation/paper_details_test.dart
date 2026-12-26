// F093: a paper's details in the whole app (router, the real drill and exam controllers over an in-memory database,
// fake papers and activity): the facts from the bundle the exam will run, its subjects, the best and last mock, the
// bookmark, Start (the start sheet) and Practise (every scored question, untimed). EN and BN, light and dark, text
// scale 2.0 on a 360×690 phone, Reduce Motion.
import 'dart:async';
import 'dart:ui' show AccessibilityFeatures;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/router.dart';
import 'package:studyroom_course/app/routes.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/db/saved_papers_store.dart';
import 'package:studyroom_course/core/widgets/stat_tile.dart';
import 'package:studyroom_course/features/course_home/domain/home.dart';
import 'package:studyroom_course/features/exam/presentation/exam_screen.dart';
import 'package:studyroom_course/features/exam/presentation/start_sheet_screen.dart';
import 'package:studyroom_course/features/papers/presentation/paper_details_screen.dart';
import 'package:studyroom_course/features/practice/data/drill_controller.dart';
import 'package:studyroom_course/features/practice/presentation/drill_screen.dart';
import 'package:studyroom_course/features/result/presentation/result_screen.dart';

import '../../../helpers/activity_fakes.dart';
import '../../../helpers/app_harness.dart';
import '../../../helpers/exam_fakes.dart';
import '../../../helpers/papers_fakes.dart';

final now = DateTime.utc(2026, 12, 23, 10);

void main() {
  late FakePapersRepository papers;
  late FakeActivity activity;
  late MemorySavedPapersStore saved;
  late AppDatabase db;

  setUp(() {
    papers = FakePapersRepository()
      ..bundles['DU_A_2025-26'] = paperText(noteCode: 'DU_A_2025-26', language: 'bn')
      ..bundles['DU_A_2024-25'] = paperText(noteCode: 'DU_A_2024-25', language: 'bn', durationMin: 90);
    activity = FakeActivity();
    saved = MemorySavedPapersStore();
  });

  ProviderContainer container(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));

  GoRouter router(WidgetTester tester) => container(tester).read(routerProvider);

  Future<void> reveal(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
  }

  /// Opens [noteCode]'s details from its Past papers row (or by its route with [byRoute]).
  Future<void> open(
    WidgetTester tester, {
    String noteCode = 'DU_A_2025-26',
    Locale locale = const Locale('en'),
    double textScale = 1,
    bool byRoute = false,
    Future<void> Function(AppDatabase db)? seed,
  }) async {
    await tester.pumpWidget(const SizedBox());
    db = memoryDatabase();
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
    if (byRoute) {
      router(tester).push(Routes.paper(noteCode));
    } else {
      await tester.tap(find.text(locale.languageCode == 'bn' ? 'প্রশ্নপত্র' : 'Papers'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.text(locale.languageCode == 'bn' ? '২০২৫–২৬ ভর্তি পরীক্ষা' : '2025–26 admission test').first,
      );
    }
    await tester.pumpAndSettle();
    expect(find.byType(PaperDetailsScreen), findsOneWidget);
  }

  StatTile tile(WidgetTester tester, String key) => tester.widget<StatTile>(find.byKey(Key(key)));

  group('what it shows', () {
    testWidgets('a Past papers row opens it: the hero, and the facts from the bundle the exam will run', (
      tester,
    ) async {
      await open(tester);
      expect(find.widgetWithText(AppBar, 'Paper details'), findsOneWidget);
      expect(find.text('DU Unit-A (Science), Bangla version'), findsOneWidget);
      expect(find.text('2025–26 admission test'), findsOneWidget);
      expect(find.text('Bangla version'), findsOneWidget);
      expect(find.text('Test University admission test DU_A_2025-26'), findsOneWidget); // Rule A4: the source line
      // From the bundle (5 questions, q4 held), not from the listing (60, 2 held), as the start sheet shows them.
      expect(
        (tile(tester, 'paper-fact-questions').value, tile(tester, 'paper-fact-questions').label),
        ('5', 'Questions'),
      );
      expect(tile(tester, 'paper-fact-minutes').value, '45');
      expect((tile(tester, 'paper-fact-scored').value, tile(tester, 'paper-fact-scored').label), ('4', 'Scored'));
      expect(
        (tile(tester, 'paper-fact-negative').value, tile(tester, 'paper-fact-negative').label),
        ('−0.25', 'Per wrong'),
      );
      expect(find.bySemanticsLabel('5, Questions'), findsOneWidget);
      expect(find.textContaining('fficial'), findsNothing); // Rule A4
    });

    testWidgets('no negative marking: 0; another duration', (tester) async {
      papers.bundles['DU_A_2025-26'] = paperText(noteCode: 'DU_A_2025-26', negativeMarking: 0, durationMin: 90);
      await open(tester);
      expect(tile(tester, 'paper-fact-negative').value, '0');
      expect(tile(tester, 'paper-fact-minutes').value, '90');
    });

    testWidgets('subjects with how many questions each, in the order they first appear', (tester) async {
      await open(tester);
      await reveal(tester, find.byKey(const Key('paper-subjects')));
      expect(find.text('Subjects in this paper'), findsOneWidget);
      expect(find.bySemanticsLabel('Physics, 2 questions'), findsOneWidget);
      expect(find.bySemanticsLabel('Chemistry, 2 questions'), findsOneWidget, reason: 'the held one is in the paper');
      expect(find.bySemanticsLabel('Mathematics, 1 question'), findsOneWidget);
      final order = [
        for (final name in ['Physics', 'Chemistry', 'Mathematics']) tester.getTopLeft(find.text(name)).dy,
      ];
      expect(order, orderedEquals([...order]..sort()));
    });

    testWidgets('not taken yet: says so, no number invented', (tester) async {
      await open(tester);
      await reveal(tester, find.byKey(const Key('paper-not-taken')));
      expect(find.text('Not taken yet. Your best and last marks show here after your first mock.'), findsOneWidget);
      expect(find.byKey(const Key('paper-best')), findsNothing);
      expect(find.byKey(const Key('paper-see-result')), findsNothing);
    });

    testWidgets('best and last mock of this paper, how many; See result opens the last one', (tester) async {
      activity.value = CourseActivity(
        mocks: [
          testMock('DU_A_2025-26', '40.5', 1),
          testMock('DU_A_2025-26', '62.54', 2), // the best, in the middle
          testMock('DU_A_2025-26', '50', 3), // the last
          testMock('DU_A_2024-25', '90', 4), // another paper
        ],
      );
      await open(tester);
      await reveal(tester, find.byKey(const Key('paper-see-result')));
      expect((tile(tester, 'paper-best').value, tile(tester, 'paper-best').label), ('62.5%', 'Your best'));
      expect((tile(tester, 'paper-last').value, tile(tester, 'paper-last').label), ('50.0%', 'Last attempt'));
      expect(find.text('3 mocks handed in'), findsOneWidget);
      await tester.tap(find.byKey(const Key('paper-see-result')));
      await tester.pumpAndSettle();
      expect(find.byType(ResultScreen), findsOneWidget);
      expect(router(tester).state.pathParameters['attemptId'], 'attempt-DU_A_2025-26-3');
    });

    testWidgets('the last tile tells a screen reader it opens the result', (tester) async {
      activity.value = CourseActivity(mocks: [testMock('DU_A_2025-26', '75', 1)]);
      await open(tester);
      await reveal(tester, find.byKey(const Key('paper-last')));
      final semantics = tester.getSemantics(find.byKey(const Key('paper-last')));
      expect((semantics.label, semantics.hint), ('75.0%, Last attempt', 'Opens its result'));
      expect(
        tester.getSemantics(find.byKey(const Key('paper-best'))).hint,
        isEmpty,
        reason: 'it does not open anything',
      );
    });

    testWidgets('one mock: "1 mock handed in", and the last tile opens it too', (tester) async {
      activity.value = CourseActivity(mocks: [testMock('DU_A_2025-26', '75', 1)]);
      await open(tester);
      await reveal(tester, find.byKey(const Key('paper-last')));
      expect(find.text('1 mock handed in'), findsOneWidget);
      await tester.tap(find.byKey(const Key('paper-last')));
      await tester.pumpAndSettle();
      expect(router(tester).state.pathParameters['attemptId'], 'attempt-DU_A_2025-26-1');
    });
  });

  group('bookmark', () {
    testWidgets('tap bookmarks it (stored, said, filled), tap again removes it', (tester) async {
      await open(tester);
      final button = find.byKey(const Key('paper-bookmark'));
      expect(find.byTooltip('Bookmark this paper'), findsOneWidget);
      expect(tester.widget<IconButton>(button).isSelected, isFalse);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(saved.saved, {'DU_A_2025-26'});
      expect(find.text('Bookmarked. Find it under Bookmarks in Past papers.'), findsOneWidget);
      expect(tester.widget<IconButton>(button).isSelected, isTrue);
      expect(find.byTooltip('Remove bookmark'), findsOneWidget);
      expect(find.byIcon(Icons.bookmark_rounded), findsOneWidget);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(saved.saved, isEmpty);
      expect(find.text('Bookmark removed.'), findsOneWidget);
      expect(tester.widget<IconButton>(button).isSelected, isFalse);
    });

    testWidgets('already bookmarked: shown as such when it opens', (tester) async {
      saved.saved = {'DU_A_2025-26'};
      await open(tester);
      expect(tester.widget<IconButton>(find.byKey(const Key('paper-bookmark'))).isSelected, isTrue);
    });

    testWidgets('a bookmark the phone can not store: says so, nothing changes', (tester) async {
      await open(tester);
      saved.failWrite = true;
      await tester.tap(find.byKey(const Key('paper-bookmark')));
      await tester.pumpAndSettle();
      expect(find.text("Couldn't save the bookmark on this phone. Try again."), findsOneWidget);
      expect(saved.saved, isEmpty);
      expect(tester.widget<IconButton>(find.byKey(const Key('paper-bookmark'))).isSelected, isFalse);
    });

    testWidgets('the bookmark grows a little with the spring; under Reduce Motion it is at once its end size', (
      tester,
    ) async {
      final bookmark = find.ancestor(of: find.byKey(const Key('paper-bookmark')), matching: find.byType(AnimatedScale));
      double scale() => tester.widget<AnimatedScale>(bookmark).scale;
      Duration duration() => tester.widget<AnimatedScale>(bookmark).duration;
      await open(tester);
      expect(scale(), 1);
      await tester.tap(find.byKey(const Key('paper-bookmark')));
      await tester.pumpAndSettle();
      expect(scale(), 1.08);
      expect(duration(), const Duration(milliseconds: 360));

      tester.platformDispatcher.accessibilityFeaturesTestValue = const _ReduceMotion();
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await open(tester);
      expect(duration(), Duration.zero);
    });
  });

  group('actions', () {
    testWidgets('Start timed exam opens the start sheet (its rules, then the timer); nothing starts before', (
      tester,
    ) async {
      await open(tester);
      await reveal(tester, find.byKey(const Key('paper-start')));
      expect(find.text('Start timed exam'), findsOneWidget);
      await tester.tap(find.byKey(const Key('paper-start')));
      await tester.pumpAndSettle();
      expect(find.byType(StartSheetScreen), findsOneWidget);
      expect(find.textContaining('The timer starts when you tap Start'), findsOneWidget);
    });

    testWidgets('this paper running on the phone: Open the exam instead of Start', (tester) async {
      await open(
        tester,
        seed: (db) => seedRunningExam(db, noteCode: 'DU_A_2025-26', endAt: now.add(const Duration(minutes: 30))),
      );
      await reveal(tester, find.byKey(const Key('paper-open-exam')));
      expect(find.byKey(const Key('paper-start')), findsNothing);
      expect(find.byKey(const Key('paper-practise')), findsNothing, reason: 'no answers to look up mid-exam');
      expect(find.text('Open the exam'), findsOneWidget);
      await tester.tap(find.byKey(const Key('paper-open-exam')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(ExamScreen), findsOneWidget);
    });

    testWidgets('another paper running: Start still opens the start sheet, which offers the running one', (
      tester,
    ) async {
      await open(
        tester,
        seed: (db) => seedRunningExam(db, noteCode: 'DU_A_2024-25', endAt: now.add(const Duration(minutes: 30))),
      );
      await reveal(tester, find.byKey(const Key('paper-start')));
      await tester.tap(find.byKey(const Key('paper-start')));
      await tester.pumpAndSettle();
      expect(find.byType(StartSheetScreen), findsOneWidget);
      expect(find.text('Open the exam'), findsOneWidget);
    });

    testWidgets('Practise: every scored question of this paper, in order, untimed, as drill answers', (tester) async {
      await open(tester);
      await reveal(tester, find.byKey(const Key('paper-practise')));
      await tester.tap(find.byKey(const Key('paper-practise')));
      await tester.pumpAndSettle();
      expect(find.byType(DrillScreen), findsOneWidget);
      final drill = container(tester).read(drillControllerProvider)!;
      // q4 is held and q5 a bonus without a key: never asked (as in a subject drill).
      expect(drill.questions.map((q) => q.question.id), ['q1', 'q2', 'q3']);
      expect((drill.subject, drill.paper?.noteCode, drill.count), (null, 'DU_A_2025-26', 3));
      final stored = await db.select(db.examSessions).get();
      expect(stored.map((s) => (s.noteCode, s.mode, s.status)), [('DU_A_2025-26', 'drill', 'drilling')]);
      expect(stored.single.endAt, stored.single.startedAt, reason: 'untimed');
    });

    testWidgets('the practice summary names the paper', (tester) async {
      await open(tester);
      await reveal(tester, find.byKey(const Key('paper-practise')));
      await tester.tap(find.byKey(const Key('paper-practise')));
      await tester.pumpAndSettle();
      await container(tester).read(drillControllerProvider.notifier).end();
      await tester.pumpAndSettle();
      expect(find.text('2025–26 admission test'), findsOneWidget);
      // Back to the paper's details, where it was opened (not to Practice).
      await reveal(tester, find.text('Back to the paper'));
      await tester.tap(find.text('Back to the paper'));
      await tester.pumpAndSettle();
      expect(find.byType(DrillScreen), findsNothing);
      expect(find.byType(PaperDetailsScreen), findsOneWidget);
    });

    testWidgets('practice that can not open: says so, and the button works again', (tester) async {
      papers.bundles['DU_A_2025-26'] = paperText(
        noteCode: 'DU_A_2025-26',
        questions: [('q1', 'physics', 'A', true, false)], // only a held question: nothing to practise
      );
      await open(tester);
      await reveal(tester, find.byKey(const Key('paper-practise')));
      await tester.tap(find.byKey(const Key('paper-practise')));
      await tester.pumpAndSettle();
      expect(find.byType(DrillScreen), findsNothing);
      expect(find.text("Couldn't open practice for this paper. Try again."), findsOneWidget);
      final practise = find.descendant(
        of: find.byKey(const Key('paper-practise')),
        matching: find.byType(OutlinedButton),
      );
      expect(tester.widget<OutlinedButton>(practise).onPressed, isNotNull, reason: 'not left loading');
      await reveal(tester, find.byKey(const Key('paper-practise'))); // the notice above moved it down
      await tester.tap(find.byKey(const Key('paper-practise')));
      await tester.pumpAndSettle();
      expect(find.byType(DrillScreen), findsNothing);
      expect(
        find.text("Couldn't open practice for this paper. Try again."),
        findsOneWidget,
        reason: 'the second try fails the same way (in one frame, so the notice never visibly clears)',
      );
      expect(tester.widget<OutlinedButton>(practise).onPressed, isNotNull);
    });

    testWidgets('a ranked paper: the ranked Start, no Practise (its answers stay on course-service)', (tester) async {
      papers.sets['DU-A-bn'] = [testSet('DU_A_2025-26', '2025-26', ranked: true)];
      await open(tester);
      await reveal(tester, find.byKey(const Key('paper-start')));
      expect(find.text('Start ranked mock'), findsOneWidget);
      expect(find.byKey(const Key('paper-practise')), findsNothing);
    });
  });

  group('states', () {
    testWidgets('read again (the list below reloads, a paper downloaded): the details stay, no spinner', (
      tester,
    ) async {
      await open(tester);
      papers.detailPending = Completer();
      await db.saveBundle(
        noteCode: 'DU_A_2024-25',
        release: 'v2',
        etag: null,
        json: paperText(noteCode: 'DU_A_2024-25'),
        at: now,
      );
      await tester.pump();
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byKey(const Key('paper-bookmark')), findsOneWidget);
      papers.detailPending!.complete();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('paper-bookmark')), findsOneWidget);
    });

    testWidgets('loading: a labelled spinner', (tester) async {
      await tester.pumpWidget(const SizedBox());
      await pumpApp(tester, papers: papers, activity: activity, settle: false);
      await tester.pumpAndSettle();
      papers.detailPending = Completer();
      router(tester).push(Routes.paper('DU_A_2025-26'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1)); // the page's slide in done; still loading
      expect(find.bySemanticsLabel('Loading the paper'), findsOneWidget);
      papers.detailPending!.complete();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('paper-start')), findsOneWidget);
    });

    testWidgets('a paper the course does not list: not found, no Try again', (tester) async {
      await open(tester, noteCode: 'NOPE', byRoute: true);
      expect(find.text('This paper is no longer in your course.'), findsOneWidget);
      expect(find.text('Try again'), findsNothing);
    });

    testWidgets('the bundle can not be loaded: an error and Try again, which loads it', (tester) async {
      papers.bundleFailWith = const CourseApiUnavailable('bundle');
      await open(tester, byRoute: true);
      expect(find.text('Try again'), findsOneWidget);
      papers.bundleFailWith = null;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('paper-start')), findsOneWidget);
    });
  });

  group('in Bangla', () {
    testWidgets('every word and number in Bangla', (tester) async {
      activity.value = CourseActivity(mocks: [testMock('DU_A_2025-26', '62.5', 1), testMock('DU_A_2025-26', '50', 2)]);
      await open(tester, locale: const Locale('bn'));
      expect(find.widgetWithText(AppBar, 'প্রশ্নপত্রের বিবরণ'), findsOneWidget);
      expect(find.text('২০২৫–২৬ ভর্তি পরীক্ষা'), findsOneWidget);
      expect(find.text('পরীক্ষা বিশ্ববিদ্যালয় DU_A_2025-26'), findsOneWidget);
      expect((tile(tester, 'paper-fact-questions').value, tile(tester, 'paper-fact-questions').label), ('৫', 'প্রশ্ন'));
      expect(tile(tester, 'paper-fact-minutes').value, '৪৫');
      expect(tile(tester, 'paper-fact-scored').value, '৪');
      expect(tile(tester, 'paper-fact-negative').value, '−০.২৫');
      await reveal(tester, find.byKey(const Key('paper-subjects')));
      expect(find.bySemanticsLabel('পদার্থবিজ্ঞান, ২টি প্রশ্ন'), findsOneWidget);
      await reveal(tester, find.byKey(const Key('paper-see-result')));
      expect(tile(tester, 'paper-best').value, '৬২.৫%');
      expect(tile(tester, 'paper-last').value, '৫০.০%');
      expect(find.text('২টি মক জমা'), findsOneWidget);
      expect(find.text('ফল দেখুন'), findsOneWidget);
      await reveal(tester, find.byKey(const Key('paper-practise')));
      expect(find.text('সময় ধরে পরীক্ষা শুরু করুন'), findsOneWidget);
      expect(find.text('সময় ছাড়া অনুশীলন করুন'), findsOneWidget);
      expect(find.byTooltip('প্রশ্নপত্রটি বুকমার্ক করুন'), findsOneWidget);
    });
  });

  group('text scale 2.0 on a 360×690 phone', () {
    for (final locale in const [Locale('en'), Locale('bn')]) {
      for (final brightness in Brightness.values) {
        testWidgets('nothing overflows or shrinks, and every action can be reached (${locale.languageCode}, '
            '${brightness.name})', (tester) async {
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
          tester.view.physicalSize = const Size(360, 690);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          activity.value = CourseActivity(mocks: [testMock('DU_A_2025-26', '62.5', 1)]);
          await open(tester, locale: locale, textScale: 2, byRoute: true);
          expect(tester.takeException(), isNull);
          for (final key in ['paper-fact-questions', 'paper-fact-negative', 'paper-subjects', 'paper-best']) {
            await reveal(tester, find.byKey(Key(key)));
            expect(tester.takeException(), isNull, reason: key);
          }
          // No tile word drawn smaller than its paragraph: the tiles stack rather than shrink.
          for (final element
              in find.descendant(of: find.byType(StatTile), matching: find.byType(FittedBox)).evaluate()) {
            final box = element.renderObject! as RenderBox;
            final paragraph = tester.renderObject<RenderBox>(
              find.descendant(of: find.byWidget(element.widget), matching: find.byType(RichText)),
            );
            expect(box.size.width, greaterThanOrEqualTo(paragraph.size.width - 0.5));
          }
          for (final key in ['paper-start', 'paper-practise', 'paper-see-result']) {
            await reveal(tester, find.byKey(Key(key)));
            expect(find.byKey(Key(key)).hitTestable(), findsOneWidget, reason: key);
          }
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}

class _ReduceMotion implements AccessibilityFeatures {
  const _ReduceMotion();

  @override
  bool get disableAnimations => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => false;
}
