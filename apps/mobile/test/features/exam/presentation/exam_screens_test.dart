// F038: the start sheet, the exam screen and the answer sheet, in the whole app (router, real exam controller over an
// in-memory database, a fake clock). EN and BN; text scale 2.0 on a 360×690 phone.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show AccessibilityFeatures;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/router.dart';
import 'package:studyroom_course/app/routes.dart';
import 'package:studyroom_course/app/theme/icons.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/bubbles/bubble_field.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/db/exam_store.dart';
import 'package:studyroom_course/core/l10n/digits.dart';
import 'package:studyroom_course/core/widgets/option_bubble.dart';
import 'package:studyroom_course/core/widgets/rich_question.dart';
import 'package:studyroom_course/features/course_home/data/course_home_data.dart';
import 'package:studyroom_course/features/course_home/presentation/course_home_screen.dart';
import 'package:studyroom_course/features/exam/presentation/answer_sheet_screen.dart';
import 'package:studyroom_course/features/exam/presentation/exam_screen.dart';
import 'package:studyroom_course/features/exam/presentation/start_sheet_screen.dart';
import 'package:studyroom_course/features/result/presentation/result_screen.dart';

import '../../../helpers/app_harness.dart';
import '../../../helpers/exam_fakes.dart';
import '../../../helpers/papers_fakes.dart';

final now = DateTime.utc(2026, 12, 23, 10);

/// The 5-question test paper: q1, q2 physics; q3 chemistry (and q4, held, which the student can't tell); q5 math.
String bnPaper() => paperText(noteCode: 'DU_A_2025-26', language: 'bn');
String enPaper() => paperText(noteCode: 'DU_A_2024-25', language: 'en', durationMin: 90);

void main() {
  late FakePapersRepository papers;
  late AppDatabase db;
  late FakeExamClock clock;

  setUp(() {
    papers = FakePapersRepository()
      ..bundles['DU_A_2025-26'] = bnPaper()
      ..bundles['DU_A_2024-25'] = enPaper();
    clock = FakeExamClock(now);
  });

  GoRouter router(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).read(routerProvider);

  Future<void> pump(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    double textScale = 1,
    ExamStore Function(AppDatabase db)? store,
    Duration? tick,
    bool settle = true,
  }) async {
    await tester.pumpWidget(const SizedBox());
    db = memoryDatabase();
    await pumpApp(
      tester,
      locale: locale,
      textScale: textScale,
      papers: papers,
      database: db,
      examClock: clock,
      examStore: store?.call(db),
      examTick: tick,
      settle: settle,
    );
  }

  Future<void> openStart(WidgetTester tester, String noteCode) async {
    router(tester).push(Routes.startPaper(noteCode));
    await tester.pumpAndSettle();
  }

  /// Starts [noteCode] from its start sheet; ends on question 1.
  Future<void> start(WidgetTester tester, [String noteCode = 'DU_A_2025-26']) async {
    await openStart(tester, noteCode);
    await tester.ensureVisible(find.byType(FilledButton));
    await tester.pump();
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
  }

  Future<StoredExam?> running(WidgetTester tester) => tester.runAsync<StoredExam?>(() => ExamStore(db).running());

  Future<Map<String, (String?, bool)>> saved(WidgetTester tester, String attemptId) async {
    final rows = await tester.runAsync(() => ExamStore(db).answers(attemptId));
    return {for (final a in rows!) a.questionId: (a.choice, a.flagged)};
  }

  // An option reads its letter, "chosen" when chosen, then its text.
  Finder option(String letter) => find.bySemanticsLabel(RegExp('^Option $letter(, chosen)?\n'));
  Finder chosen(String letter) => find.bySemanticsLabel(RegExp('^Option $letter, chosen\n'));
  Finder submitButton() => find.byKey(const ValueKey('exam-submit'));
  Finder dialogSubmit() => find.byKey(const Key('exam-submit-confirm'));

  /// The line over the question, as TalkBack reads it: its subject, its number, the paper's last number.
  Finder at(int number, int last, {bool bn = false}) => find.bySemanticsLabel(
    RegExp(
      bn ? ', প্রশ্ন ${localDigits('$number', 'bn')}/${localDigits('$last', 'bn')}\$' : ', Question $number of $last\$',
    ),
  );

  /// How many of the numbers over the question are filled.
  int filledNumbers(WidgetTester tester) => tester
      .widgetList<OptionBubble>(
        find.descendant(of: find.byKey(const Key('exam-numbers')), matching: find.byType(OptionBubble)),
      )
      .where((b) => b.filled)
      .length;
  Finder unchosen(String letter) => find.bySemanticsLabel(RegExp('^Option $letter\n'));

  /// Scrolls the screen's vertical list until [finder] is built and on screen (lists build lazily).
  /// Scrolls the question back to its top, where the header and the answered count are (they scroll with it).
  Future<void> toTop(WidgetTester tester) async {
    tester
        .state<ScrollableState>(
          find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first,
        )
        .position
        .jumpTo(0);
    await tester.pumpAndSettle();
  }

  /// Start sits under the paper's facts: scrolled to first on a short test screen.
  Future<void> tapStart(WidgetTester tester) async {
    final start = find.widgetWithText(FilledButton, 'Start');
    await tester.ensureVisible(start);
    await tester.pump();
    await tester.tap(start);
  }

  Future<void> reveal(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      100,
      scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first,
    );
    await tester.pumpAndSettle();
  }

  /// The flag button sits beside the subject, above the question (under the options at large text): back to the
  /// top, then into view.
  Future<void> tapFlag(WidgetTester tester) async {
    await toTop(tester);
    await reveal(tester, find.text('Flag'));
    await tester.tap(find.text('Flag'));
  }

  Future<void> tapOption(WidgetTester tester, String letter) async {
    await reveal(tester, option(letter));
    await tester.tap(option(letter));
    await tester.pumpAndSettle();
  }

  group('start sheet', () {
    testWidgets('a Past papers row opens it (through the paper\'s details): duration, negative marking, count, held, '
        'the rules and Start', (tester) async {
      await pump(tester);
      await tester.tap(find.text('Papers'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel(RegExp('2025–26 admission test')).first);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Start mock')); // F093: the row opens the details first
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start mock'));
      await tester.pumpAndSettle();
      expect(find.byType(StartSheetScreen), findsOneWidget);
      expect(find.text('Start a mock'), findsOneWidget);
      // From the bundle the exam will run (45 minutes, 5 questions, q4 held), not from the listing (60, 2 held).
      expect(find.text('45 minutes, 5 questions'), findsOneWidget);
      expect(find.text('2025–26 admission test · Bangla version'), findsOneWidget);
      expect(find.text('−0.25 for each wrong answer'), findsOneWidget);
      expect(find.text('1 question not scored'), findsOneWidget);
      expect(find.text(practiceNoteEn), findsOneWidget); // the one note, not the paper's own source line (D-095)
      expect(find.textContaining('Test University admission test'), findsNothing);
      expect(find.text('The clock never stops'), findsOneWidget);
      expect(find.text('Tap again to empty the bubble.'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Start'), findsOneWidget);
      expect(await running(tester), isNull, reason: 'nothing starts before Start');
    });

    testWidgets('no negative marking says so', (tester) async {
      papers.bundles['DU_A_2025-26'] = paperText(
        noteCode: 'DU_A_2025-26',
        negativeMarking: 0,
        questions: [('q1', 'physics', 'A', false, false)],
      );
      await pump(tester);
      await openStart(tester, 'DU_A_2025-26');
      expect(find.text('No negative marking'), findsOneWidget);
      expect(find.textContaining('under review'), findsNothing);
    });

    testWidgets('in Bangla, with Bangla digits', (tester) async {
      await pump(tester, locale: const Locale('bn'));
      await openStart(tester, 'DU_A_2025-26');
      expect(find.text('৪৫ মিনিট, ৫ প্রশ্ন'), findsOneWidget);
      expect(find.text('২০২৫–২৬ ভর্তি পরীক্ষা · বাংলা ভার্সন'), findsOneWidget);
      expect(find.text(practiceNoteBn), findsOneWidget);
      expect(find.text('প্রতিটি ভুল উত্তরে −০.২৫'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'শুরু করো'), findsOneWidget);
    });

    testWidgets('Start saves the exam, then shows question 1 with the full time', (tester) async {
      await pump(tester);
      await start(tester);
      expect(find.byType(ExamScreen), findsOneWidget);
      final stored = await running(tester);
      expect(stored, isNotNull);
      expect(stored!.noteCode, 'DU_A_2025-26');
      expect(stored.courseId, 'DU-A-bn');
      expect(stored.demo, isFalse);
      expect(router(tester).state.uri.path, '/exam/${stored.attemptId}');
      expect(at(1, 5), findsOneWidget);
      expect(find.text('45:00'), findsOneWidget);
      expect(find.bySemanticsLabel('Time left: 45:00'), findsOneWidget);
      await toTop(tester);
      expect(filledNumbers(tester), 0);
      expect(find.textContaining('Physics'), findsOneWidget); // the subject chip, by name
      expect(find.text('Question q1'), findsOneWidget);
      final note = find.text(practiceNoteEn);
      await reveal(tester, note); // under every question (FR-3.4)
      expect(note, findsOneWidget);
      expect(find.textContaining('Test University admission test'), findsNothing);
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      await reveal(tester, note);
      expect(note, findsOneWidget);
    });

    for (final scale in [1.0, 2.0]) {
      testWidgets('a five-option question shows option E (ঙ on a Bangla paper) and saves E; a four-option one has no E '
          '(F105, scale $scale)', (tester) async {
        final paper = jsonDecode(bnPaper()) as Map<String, Object?>;
        final q1 = (paper['questions']! as List).first as Map<String, Object?>;
        final options = q1['options']! as Map<String, Object?>;
        options['E'] = options['A'];
        q1['answer'] = 'E';
        papers.bundles['DU_A_2025-26'] = jsonEncode(paper);
        await pump(tester, textScale: scale);
        await start(tester);
        await reveal(tester, option('ঙ'));
        await tester.tap(option('ঙ'));
        await tester.pumpAndSettle();
        expect(chosen('ঙ'), findsOneWidget);
        final stored = await running(tester);
        expect((await saved(tester, stored!.attemptId))['q1']?.$1, 'E');
        await tester.tap(find.text('Next'));
        await tester.pumpAndSettle();
        await reveal(tester, option('ঘ'));
        expect(option('ঘ'), findsOneWidget);
        await tester.drag(
          find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first,
          const Offset(0, -3000),
        );
        await tester.pumpAndSettle();
        expect(option('ঙ'), findsNothing); // the bottom of question 2: no fifth option
        await tester.tap(find.byTooltip('Answer sheet'));
        await tester.pumpAndSettle();
        expect(find.byType(AnswerSheetScreen), findsOneWidget);
        final rows = tester.widget<ListView>(find.byKey(const Key('omr-list')));
        expect(rows, isNotNull);
        // q1 has a fifth bubble, filled (so its letter is under the ink); the others have four.
        expect(find.bySemanticsLabel('Question 1, answered'), findsOneWidget);
        expect(find.text('ঙ'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }

    for (final (locale, scale, note) in [
      (const Locale('en'), 1.0, 'This question may not display correctly, so it is not scored.'),
      (const Locale('bn'), 2.0, 'এই প্রশ্নটি ঠিকভাবে না-ও দেখাতে পারে, তাই এর নম্বর গোনা হয় না।'),
    ]) {
      testWidgets('a question not scored says so during the exam (F106, ${locale.languageCode}, scale $scale)', (
        tester,
      ) async {
        final paper = jsonDecode(bnPaper()) as Map<String, Object?>;
        ((paper['questions']! as List).first as Map<String, Object?>)['not_scored'] = 'display_broken';
        papers.bundles['DU_A_2025-26'] = jsonEncode(paper);
        await pump(tester, locale: locale, textScale: scale);
        await start(tester);
        await reveal(tester, find.text(note));
        expect(tester.takeException(), isNull);
        await tester.tap(find.text(locale.languageCode == 'bn' ? 'পরেরটা' : 'Next'));
        await tester.pumpAndSettle();
        expect(find.text(note), findsNothing); // only question 1 is not scored
      });
    }

    testWidgets('the exam screen in Bangla: the note in Bangla, the header in Bangla digits', (tester) async {
      await pump(tester, locale: const Locale('bn'));
      await start(tester);
      expect(find.bySemanticsLabel('পদার্থবিজ্ঞান, প্রশ্ন ১/৫'), findsOneWidget);
      final note = find.text(practiceNoteBn);
      await reveal(tester, note);
      expect(note, findsOneWidget);
    });

    testWidgets('while another exam runs it offers that exam, not Start', (tester) async {
      await pump(tester);
      await start(tester);
      final first = (await running(tester))!.attemptId;
      router(tester).go(Routes.home);
      await tester.pumpAndSettle();
      await openStart(tester, 'DU_A_2024-25');
      expect(find.text('You already have an exam running. Finish it before you start another.'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Start'), findsNothing);
      await tester.ensureVisible(find.widgetWithText(FilledButton, 'Back to the exam'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Back to the exam'));
      await tester.pumpAndSettle();
      expect(router(tester).state.uri.path, '/exam/$first');
      expect(find.text('Question q1'), findsOneWidget);
    });

    testWidgets("a paper that can't be loaded: an error, no Start, and Try again loads it", (tester) async {
      papers.bundleFailWith = const CourseApiUnavailable('bundle');
      await pump(tester);
      await openStart(tester, 'DU_A_2025-26');
      expect(find.text("This paper couldn't be opened. Try again."), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Start'), findsNothing);
      papers.bundleFailWith = null;
      await tester.tap(find.widgetWithText(FilledButton, 'Try again'));
      await tester.pumpAndSettle();
      await tapStart(tester);
      await tester.pumpAndSettle();
      expect(find.byType(ExamScreen), findsOneWidget);
    });

    testWidgets("a paper the exam can't run (a blank option) is refused before the timer starts", (tester) async {
      final paper = jsonDecode(bnPaper()) as Map<String, Object?>;
      (((paper['questions'] as List).first as Map)['options'] as Map)['C'] = {'html': 7};
      papers.bundles['DU_A_2025-26'] = jsonEncode(paper);
      await pump(tester);
      await openStart(tester, 'DU_A_2025-26');
      expect(find.text("This paper has a problem and can't be started. Choose another paper."), findsOneWidget);
      expect(find.text('Try again'), findsNothing); // retrying can't change the paper
      expect(find.widgetWithText(FilledButton, 'Start'), findsNothing);
      expect(await running(tester), isNull);
    });

    testWidgets("a paper the marking can't run (negative marking 0.125) is refused, not drawn", (tester) async {
      final paper = jsonDecode(bnPaper()) as Map<String, Object?>;
      paper['negative_marking'] = 0.125;
      papers.bundles['DU_A_2025-26'] = jsonEncode(paper);
      await pump(tester);
      await openStart(tester, 'DU_A_2025-26');
      expect(tester.takeException(), isNull);
      expect(find.text("This paper has a problem and can't be started. Choose another paper."), findsOneWidget);
      expect(find.text('Try again'), findsNothing); // retrying can't change the paper
      expect(find.widgetWithText(FilledButton, 'Start'), findsNothing);
      expect(await running(tester), isNull);
    });

    testWidgets('Start while a saved exam is still being reopened: one notice, and no second exam', (tester) async {
      final gate = Completer<void>();
      await pump(tester, store: (db) => GatedExamStore(db, gate.future), settle: false);
      await tester.runAsync(
        () => seedRunningExam(db, noteCode: 'DU_A_2024-25', endAt: now.add(const Duration(hours: 1))),
      );
      // The controller is still reading the store (Course home shows its spinner): no pumpAndSettle until the gate.
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      router(tester).push(Routes.startPaper('DU_A_2025-26'));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.widgetWithText(FilledButton, 'Start'), findsOneWidget);
      await tapStart(tester);
      await tester.pump();
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.byType(StartSheetScreen), findsOneWidget);
      expect(find.text('You already have an exam running. Finish it before you start another.'), findsOneWidget);
      final sessions = await tester.runAsync(() => db.select(db.examSessions).get());
      expect(sessions, hasLength(1));
      expect(sessions!.single.noteCode, 'DU_A_2024-25');
    });

    testWidgets('Start while the app is still checking for a saved exam (none): the new exam runs, never lost', (
      tester,
    ) async {
      final gate = Completer<void>();
      await pump(tester, store: (db) => GatedExamStore(db, gate.future), settle: false);
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      router(tester).push(Routes.startPaper('DU_A_2025-26'));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tapStart(tester);
      await tester.pump();
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.byType(ExamScreen), findsOneWidget);
      expect(at(1, 5), findsOneWidget);
      expect(await running(tester), isNotNull);
      await tapOption(tester, 'ক');
      expect(chosen('ক'), findsOneWidget);
    });

    testWidgets("an exam store that can't be opened: Start says so, and a later tap tries it again", (tester) async {
      late FlakyOpenExamStore store;
      await pump(tester, store: (db) => store = FlakyOpenExamStore(db));
      await openStart(tester, 'DU_A_2025-26');
      await tapStart(tester);
      await tester.pumpAndSettle();
      expect(find.text("This paper couldn't be opened. Try again."), findsOneWidget);
      store.broken = false;
      await tapStart(tester);
      await tester.pumpAndSettle();
      expect(find.byType(ExamScreen), findsOneWidget);
    });

    testWidgets('a real demo paper: DU_A_2025-26 as the student will take it', (tester) async {
      final text = File('assets/demo/DU_A_2025-26@v2-2026-12-13.json').readAsStringSync();
      papers.bundles['DU_A_2025-26'] = text;
      final real = jsonDecode(text) as Map<String, Object?>;
      final questions = (real['questions'] as List).cast<Map<String, Object?>>();
      await pump(tester);
      await openStart(tester, 'DU_A_2025-26');
      expect(find.text('45 minutes, ${questions.length} questions'), findsOneWidget);
      expect(find.text('−0.25 for each wrong answer'), findsOneWidget);
      final held = questions.where((q) => q['held'] == true).length;
      expect(find.text('$held questions not scored'), findsOneWidget);
      expect(find.text(practiceNoteEn), findsOneWidget);
      await tapStart(tester);
      await tester.pumpAndSettle();
      expect(at(questions.first['num']! as int, questions.last['num']! as int), findsOneWidget);
      final id = (await running(tester))!.attemptId;
      await tapOption(tester, 'ঘ');
      expect((await saved(tester, id))[questions.first['id']], ('D', false)); // ঘ is stored as D
    });

    testWidgets("a paper the course doesn't list says so, with no Try again", (tester) async {
      await pump(tester);
      await openStart(tester, 'NOT_IN_COURSE');
      expect(find.text('This paper is no longer in your course.'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Try again'), findsNothing);
    });

    testWidgets('demo mode: the exam is saved as a demo exam', (tester) async {
      await pump(tester); // the harness signs in with a token: not demo
      await tester.pumpWidget(const SizedBox());
      db = memoryDatabase();
      await pumpApp(tester, token: null, papers: papers, database: db, examClock: clock);
      await tester.ensureVisible(find.text('Look around first')); // below the brand header on a short screen
      await tester.pump();
      await tester.tap(find.text('Look around first'));
      await tester.pumpAndSettle();
      await start(tester);
      expect((await running(tester))!.demo, isTrue);
    });
  });

  group('exam screen', () {
    testWidgets('options carry the paper\'s letters: ক-ঘ on a Bangla paper, A-D on an English one', (tester) async {
      await pump(tester);
      await start(tester);
      for (final letter in ['ক', 'খ', 'গ', 'ঘ']) {
        await reveal(tester, option(letter)); // the list builds lazily under the question
        expect(option(letter), findsOneWidget);
      }
      expect(option('A'), findsNothing);
      await tester.tap(find.byIcon(AppIcons.close));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Leave'));
      await tester.pumpAndSettle();
      final first = (await running(tester))!.attemptId;
      await tester.runAsync(
        () => ExamStore(db).submit(attemptId: first, submittedAt: now, seen: Duration.zero, resultJson: null),
      );
      await pump(tester, locale: const Locale('bn')); // the app in Bangla, the paper in English
      await start(tester, 'DU_A_2024-25');
      expect(find.text('১:৩০:০০'), findsOneWidget); // 90 minutes, in Bangla digits
      for (final letter in ['A', 'B', 'C', 'D']) {
        await reveal(tester, find.bySemanticsLabel(RegExp('^অপশন $letter')));
        expect(find.bySemanticsLabel(RegExp('^অপশন $letter')), findsOneWidget);
      }
    });

    testWidgets('a tap chooses and saves; the same tap again clears; another option replaces it', (tester) async {
      await pump(tester);
      await start(tester);
      final id = (await running(tester))!.attemptId;
      await tapOption(tester, 'খ');
      expect(option('খ'), findsOneWidget);
      expect(chosen('খ'), findsOneWidget);
      await toTop(tester);
      expect(filledNumbers(tester), 1);
      expect((await saved(tester, id))['q1'], ('B', false));
      await tapOption(tester, 'খ');
      expect(unchosen('খ'), findsOneWidget);
      await toTop(tester);
      expect(filledNumbers(tester), 0);
      expect((await saved(tester, id))['q1'], (null, false));
      await tapOption(tester, 'ক');
      await tapOption(tester, 'ঘ');
      expect(chosen('ঘ'), findsOneWidget);
      expect(unchosen('ক'), findsOneWidget);
      expect((await saved(tester, id))['q1'], ('D', false));
    });

    testWidgets('flag, Next and Previous; the subject follows the question', (tester) async {
      await pump(tester);
      await start(tester);
      final id = (await running(tester))!.attemptId;
      final previous = find.descendant(
        of: find.byKey(const ValueKey('exam-previous')),
        matching: find.byType(IconButton),
      );
      expect(tester.widget<IconButton>(previous).onPressed, isNull);
      await tapFlag(tester);
      await tester.pumpAndSettle();
      expect(find.text('Flagged'), findsOneWidget);
      expect((await saved(tester, id))['q1'], (null, true));
      for (var i = 0; i < 2; i++) {
        await tester.tap(find.text('Next'));
        await tester.pumpAndSettle();
      }
      expect(at(3, 5), findsOneWidget);
      expect(find.textContaining('Chemistry'), findsOneWidget);
      expect(find.text('Flag'), findsOneWidget);
      await tester.tap(find.byTooltip('Previous'));
      await tester.pumpAndSettle();
      expect(at(2, 5), findsOneWidget);
      expect(find.textContaining('Physics'), findsOneWidget);
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(at(5, 5), findsOneWidget);
      expect(find.text('Next'), findsNothing); // the last question offers Submit instead
      expect(find.text('Hand in'), findsNWidgets(2)); // the band's and the one at the foot
    });

    testWidgets('the timer counts down; under 5 minutes it turns red', (tester) async {
      await pump(tester);
      await start(tester);
      clock.advance(const Duration(minutes: 10, seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.text('34:59'), findsOneWidget);
      final normal = tester.widget<Text>(find.text('34:59')).style?.color;
      clock.advance(const Duration(minutes: 30));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.text('04:59'), findsOneWidget);
      final low = tester.widget<Text>(find.text('04:59')).style?.color;
      final error = Theme.of(tester.element(find.byType(ExamScreen))).colorScheme.error;
      expect(low, error);
      expect(normal, isNot(error));
    });

    double timerScale(WidgetTester tester) => tester
        .widget<Transform>(
          find.descendant(of: find.byKey(const ValueKey('exam-timer')), matching: find.byType(Transform)),
        )
        .transform
        .storage[0];

    for (final reduced in [false, true]) {
      testWidgets(
        reduced ? 'Reduce Motion: the timer turns red without pulsing' : 'the timer pill pulses once as it turns red and at each whole minute after, never before and never endlessly',
        (tester) async {
          if (reduced) {
            tester.platformDispatcher.accessibilityFeaturesTestValue = _ReducedMotion();
            addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
          }
          await pump(tester);
          await start(tester);
          clock.advance(const Duration(minutes: 10, seconds: 1)); // 34:59: a new minute, not yet low
          await tester.pump(const Duration(seconds: 1));
          await tester.pump(const Duration(milliseconds: 300));
          expect(timerScale(tester), 1, reason: 'no pulse before the last 5 minutes');
          clock.advance(const Duration(minutes: 30)); // 04:59: low
          await tester.pump(const Duration(seconds: 1));
          await tester.pump(const Duration(milliseconds: 300));
          expect(timerScale(tester), reduced ? 1 : greaterThan(1));
          await tester.pump(const Duration(milliseconds: 400));
          expect(timerScale(tester), 1, reason: 'one pulse, then still');
          clock.advance(const Duration(seconds: 2)); // 04:57: same minute, no pulse
          await tester.pump(const Duration(seconds: 1));
          await tester.pump(const Duration(milliseconds: 300));
          expect(timerScale(tester), 1);
          clock.advance(const Duration(minutes: 1)); // 03:57: a whole minute later, one more
          await tester.pump(const Duration(seconds: 1));
          await tester.pump(const Duration(milliseconds: 300));
          expect(timerScale(tester), reduced ? 1 : greaterThan(1));
        },
      );
    }

    testWidgets('stepping second by second, the pulse comes at 05:00 and 04:00 only, one each', (tester) async {
      await pump(tester);
      await start(tester);
      clock.advance(const Duration(minutes: 39, seconds: 58)); // 05:02
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1)); // any earlier pulse is over
      final pulses = <String>[];
      for (var i = 0; i < 64; i++) {
        clock.advance(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        final shown = tester
            .widget<Text>(find.descendant(of: find.byKey(const ValueKey('exam-timer')), matching: find.byType(Text)))
            .data!;
        if (timerScale(tester) > 1) pulses.add(shown);
        await tester.pump(const Duration(milliseconds: 600)); // let it settle before the next second
      }
      expect(pulses, ['05:00', '04:00']);
    });

    testWidgets("a chosen bubble fills in once (at once under Reduce Motion), and so does the question's number", (
      tester,
    ) async {
      double ink(String letter) => tester
          .widget<ScaleTransition>(
            find.descendant(
              of: find.descendant(
                of: option(letter),
                matching: find.byWidgetPredicate((w) => w is OptionBubble && w.label == letter),
              ),
              matching: find.byType(ScaleTransition),
            ),
          )
          .scale
          .value;
      await pump(tester);
      await start(tester);
      expect(filledNumbers(tester), 0);
      expect(ink('ক'), 0);
      await tester.tap(option('ক'));
      // The choice shows once it is saved; then the bubble fills in.
      for (var i = 0; i < 50 && chosen('ক').evaluate().isEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
        await tester.pump();
      }
      await tester.pump(const Duration(milliseconds: 40));
      expect(ink('ক'), inExclusiveRange(0, 1));
      await tester.pumpAndSettle();
      expect(ink('ক'), 1);
      expect(filledNumbers(tester), 1);
      // Shown again (Next, then Previous): already filled, it doesn't fill in a second time.
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Previous'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      expect(ink('ক'), 1, reason: 'an answered question shown again is filled from the start');
      tester.platformDispatcher.accessibilityFeaturesTestValue = _ReducedMotion();
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await tester.pumpAndSettle();
      await tester.tap(option('খ'));
      for (var i = 0; i < 50 && chosen('খ').evaluate().isEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
        await tester.pump();
      }
      await tester.pump();
      expect(ink('খ'), 1);
    });

    testWidgets('a number over the question goes there; it says whether it is answered or flagged', (tester) async {
      await pump(tester);
      await start(tester);
      await tapOption(tester, 'ক');
      await tester.tap(find.byKey(const ValueKey('exam-number-3')));
      await tester.pumpAndSettle();
      expect(at(4, 5), findsOneWidget);
      await tapFlag(tester);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Question 1, answered'), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Question 4, not answered, flagged')),
        isSemantics(isButton: true, isSelected: true, hasTapAction: true),
      );
      expect(tester.getSize(find.byKey(const ValueKey('exam-number-0'))).width, greaterThanOrEqualTo(48));
    });

    testWidgets('a save that fails says so and shows no choice', (tester) async {
      late FailingExamStore store;
      await pump(tester, store: (db) => store = FailingExamStore(db));
      await start(tester);
      store.failAnswer = true;
      await tapOption(tester, 'ক');
      expect(find.text("That answer couldn't be saved. Tap again."), findsOneWidget);
      expect(chosen('ক'), findsNothing);
      await toTop(tester);
      expect(filledNumbers(tester), 0);
      store.failAnswer = false;
      await tapOption(tester, 'ক');
      expect(chosen('ক'), findsOneWidget);
    });

    testWidgets('options and the flag are at least 48 dp tall', (tester) async {
      await pump(tester);
      await start(tester);
      for (final letter in ['ক', 'খ', 'গ', 'ঘ']) {
        await reveal(tester, option(letter));
        expect(tester.getSize(option(letter)).height, greaterThanOrEqualTo(48), reason: letter);
      }
      await toTop(tester);
      expect(tester.getSize(find.byKey(const ValueKey('exam-flag'))).height, greaterThanOrEqualTo(48));
    });

    testWidgets('back asks first: Stay keeps the exam; Leave goes home, where Continue brings it back', (tester) async {
      await pump(tester);
      await start(tester);
      await tapOption(tester, 'গ');
      final handled = await tester.binding.handlePopRoute();
      expect(handled, isTrue);
      await tester.pumpAndSettle();
      expect(find.text('Leaving for a moment?'), findsOneWidget);
      expect(
        find.text('The clock keeps running. You can come back from Home at any time, your answers stay.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Stay in the exam'));
      await tester.pumpAndSettle();
      expect(find.byType(ExamScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Leave'));
      await tester.pumpAndSettle();
      expect(find.byType(CourseHomeScreen), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Back to the exam'), findsOneWidget);
      expect(await running(tester), isNotNull);
      await reveal(tester, find.widgetWithText(FilledButton, 'Back to the exam'));
      await tester.tap(find.widgetWithText(FilledButton, 'Back to the exam'));
      await tester.pumpAndSettle();
      expect(chosen('গ'), findsOneWidget);
    });

    testWidgets('a question-level figure that can\'t be drawn is announced, never silently dropped', (tester) async {
      final paper = jsonDecode(bnPaper()) as Map<String, Object?>;
      ((paper['questions'] as List).first as Map)['svg'] = '<svg xmlns="http://www.w3.org/2000/svg"></svg>';
      papers.bundles['DU_A_2025-26'] = jsonEncode(paper);
      await pump(tester);
      await start(tester);
      expect(find.text("A figure in this question can't be shown."), findsOneWidget);
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.text("A figure in this question can't be shown."), findsNothing);
    });

    testWidgets("an exam that isn't running says so, with a way home", (tester) async {
      await pump(tester);
      router(tester).go(Routes.exam('no-such-attempt'));
      await tester.pumpAndSettle();
      expect(find.text("This exam isn't running any more."), findsOneWidget);
      await tester.tap(find.text('Go to Home'));
      await tester.pumpAndSettle();
      expect(find.byType(CourseHomeScreen), findsOneWidget);
    });
  });

  group('answer sheet', () {
    testWidgets('the rows show answered, flagged and blank as printed; a tap jumps there', (tester) async {
      await pump(tester);
      await start(tester);
      await tapOption(tester, 'খ'); // q1 answered
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      await tapFlag(tester); // q2 flagged, blank
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      await tapOption(tester, 'ক'); // q3 answered and flagged
      await tapFlag(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Answer sheet'));
      await tester.pumpAndSettle();
      expect(find.byType(AnswerSheetScreen), findsOneWidget);
      // 2 filled (q1, q3), 3 empty, 2 flagged (q2, q3): always adding up to the paper.
      expect(find.text('2 filled, 3 empty, 2 flagged'), findsOneWidget);
      expect(find.bySemanticsLabel('Question 1, answered'), findsOneWidget);
      expect(find.bySemanticsLabel('Question 2, not answered, flagged'), findsOneWidget);
      expect(find.bySemanticsLabel('Question 3, answered, flagged'), findsOneWidget);
      expect(find.bySemanticsLabel('Question 4, not answered'), findsOneWidget);
      expect(find.bySemanticsLabel('Question 5, not answered'), findsOneWidget);
      // Filled bubbles cover their letters: q1's খ and q3's ক; the other rows still print them.
      expect(find.text('খ'), findsNWidgets(4));
      expect(find.text('ক'), findsNWidgets(4));
      expect(find.byKey(const ValueKey('omr-flag-dot')), findsNWidgets(2));
      expect(
        tester.getSemantics(find.bySemanticsLabel('Question 3, answered, flagged')),
        isSemantics(isButton: true, isSelected: true, hasTapAction: true),
        reason: 'the question the exam shows',
      );
      await reveal(tester, find.bySemanticsLabel('Question 5, not answered'));
      await tester.tap(find.bySemanticsLabel('Question 5, not answered'));
      await tester.pumpAndSettle();
      expect(find.byType(ExamScreen), findsOneWidget);
      expect(at(5, 5), findsOneWidget);
      expect(find.textContaining('Mathematics'), findsOneWidget);
    });

    testWidgets('in Bangla', (tester) async {
      await pump(tester, locale: const Locale('bn'));
      await start(tester);
      await tester.tap(find.byTooltip('উত্তরপত্র'));
      await tester.pumpAndSettle();
      expect(find.text('০টা ভরাট, ৫টা খালি, ০টায় চিহ্ন'), findsOneWidget);
      expect(find.text('খালি রাখলে নম্বর কাটে না'), findsOneWidget);
      expect(find.text('১'), findsOneWidget);
      expect(find.text('জমা দাও'), findsOneWidget);
    });
  });

  /// The blanks the sheet that asks before handing in counts, in bubbles.
  String stillEmpty(WidgetTester tester) => RegExp('[0-9০-৯]+')
      .firstMatch(
        tester
            .widget<BubbleField>(find.descendant(of: find.byType(BottomSheet), matching: find.byType(BubbleField)))
            .semanticLabel!,
      )!
      .group(0)!;

  group('submitting', () {
    testWidgets('the confirmation counts the blanks; the empty ones can be looked at; Hand in shows the result', (
      tester,
    ) async {
      await pump(tester);
      await start(tester);
      final id = (await running(tester))!.attemptId;
      await tapOption(tester, 'ক');
      await tester.tap(submitButton());
      await tester.pumpAndSettle();
      expect(find.byWidgetPredicate((w) => w is BubbleField && w.semanticLabel != null), findsOneWidget);
      expect(stillEmpty(tester), '4');
      expect(find.text('questions still empty'), findsOneWidget);
      expect(find.text("After handing in you can't change anything."), findsOneWidget);
      await tester.tap(find.text('Show me the empty ones'));
      await tester.pumpAndSettle();
      expect(find.byType(AnswerSheetScreen), findsOneWidget);
      await tester.tap(find.byTooltip('Back to the question'));
      await tester.pumpAndSettle();
      expect(find.byType(ExamScreen), findsOneWidget);
      expect(await running(tester), isNotNull);
      await tester.tap(submitButton());
      await tester.pumpAndSettle();
      await tester.tap(dialogSubmit());
      await tester.pumpAndSettle();
      expect(find.byType(ResultScreen), findsOneWidget);
      expect(find.text("Time is up. Your answers were handed in."), findsNothing); // handed in by the student
      expect(await running(tester), isNull);
      final exam = await tester.runAsync(() => ExamStore(db).exam(id));
      expect(exam!.status, ExamStatus.submitted.name);
      await tester.tap(find.byTooltip('Go to Home'));
      await tester.pumpAndSettle();
      expect(find.byType(CourseHomeScreen), findsOneWidget);
      expect(find.text('Back to the exam'), findsNothing);
    });

    testWidgets('one blank is singular; none says every question is answered', (tester) async {
      await pump(tester);
      await start(tester);
      for (var i = 0; i < 5; i++) {
        if (i < 4) await tapOption(tester, 'ক');
        if (i < 4) {
          await tester.tap(find.text('Next'));
          await tester.pumpAndSettle();
        }
      }
      await tester.tap(submitButton());
      await tester.pumpAndSettle();
      expect(stillEmpty(tester), '1');
      expect(find.text('question still empty'), findsOneWidget);
      await tester.tapAt(const Offset(10, 10)); // the scrim: back to the exam
      await tester.pumpAndSettle();
      await tapOption(tester, 'ক');
      await tester.tap(submitButton());
      await tester.pumpAndSettle();
      expect(find.text('Every bubble is filled!'), findsOneWidget);
    });

    testWidgets('in Bangla', (tester) async {
      await pump(tester, locale: const Locale('bn'));
      await start(tester);
      await tester.tap(submitButton());
      await tester.pumpAndSettle();
      expect(stillEmpty(tester), '৫');
      expect(find.text('প্রশ্ন এখনো খালি'), findsOneWidget);
    });

    testWidgets('time up hands the answers in and shows the result, saying so', (tester) async {
      await pump(tester);
      await start(tester);
      await tapOption(tester, 'ক');
      clock.advance(const Duration(minutes: 45));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.byType(ResultScreen), findsOneWidget);
      expect(find.text("Time is up. Your answers were handed in."), findsOneWidget);
      expect(await running(tester), isNull);
    });

    testWidgets('time up while the answer sheet is open still shows the result', (tester) async {
      await pump(tester);
      await start(tester);
      await tester.tap(find.byTooltip('Answer sheet'));
      await tester.pumpAndSettle();
      clock.advance(const Duration(minutes: 46));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.byType(ResultScreen), findsOneWidget);
      expect(find.byType(AnswerSheetScreen), findsNothing);
      expect(find.text("Time is up. Your answers were handed in."), findsOneWidget);
    });

    testWidgets('back from the background reads the clock at once (time up while away)', (tester) async {
      await pump(tester, tick: const Duration(hours: 1)); // the ticker won't run during this test
      await start(tester);
      clock.sleep(const Duration(minutes: 50));
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
      expect(find.byType(ResultScreen), findsOneWidget);
      expect(find.text("Time is up. Your answers were handed in."), findsOneWidget);
    });

    testWidgets('a submit that fails says so and keeps the exam open', (tester) async {
      late FailingExamStore store;
      await pump(tester, store: (db) => store = FailingExamStore(db));
      await start(tester);
      store.failSubmit = true;
      await tester.tap(submitButton());
      await tester.pumpAndSettle();
      await tester.tap(dialogSubmit());
      await tester.pumpAndSettle();
      expect(find.text("Your answers couldn't be handed in. Try again."), findsOneWidget);
      expect(find.byType(ExamScreen), findsOneWidget);
      expect(await running(tester), isNotNull);
    });
  });

  group('question numbers', () {
    testWidgets("the header and the answer sheet both use the paper's own numbers, gaps included", (tester) async {
      final paper = jsonDecode(bnPaper()) as Map<String, Object?>;
      final qs = (paper['questions'] as List).cast<Map<String, Object?>>();
      for (final (i, n) in [1, 2, 4, 5, 6].indexed) {
        qs[i]['num'] = n; // question 3 was dropped from the printed paper
      }
      papers.bundles['DU_A_2025-26'] = jsonEncode(paper);
      await pump(tester);
      await start(tester);
      expect(at(1, 6), findsOneWidget);
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(at(4, 6), findsOneWidget);
      await tester.tap(find.byTooltip('Answer sheet'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp(r'^Question 3,')), findsNothing);
      await reveal(tester, find.bySemanticsLabel('Question 6, not answered'));
      await tester.tap(find.bySemanticsLabel('Question 6, not answered'));
      await tester.pumpAndSettle();
      expect(at(6, 6), findsOneWidget);
    });
  });

  group('the paper letters', () {
    test('both languages give exactly the same 5 letters for each kind of paper (A-E, F105)', () {
      final en = jsonDecode(File('lib/l10n/app_en.arb').readAsStringSync()) as Map<String, Object?>;
      final bn = jsonDecode(File('lib/l10n/app_bn.arb').readAsStringSync()) as Map<String, Object?>;
      expect(en['examLettersEnglish'], 'A,B,C,D,E');
      expect(en['examLettersBangla'], 'ক,খ,গ,ঘ,ঙ');
      for (final key in ['examLettersBangla', 'examLettersEnglish']) {
        expect(bn[key], en[key], reason: '$key is printed paper letters, never translated');
        expect((en[key]! as String).split(','), hasLength(5), reason: key);
      }
    });
  });

  group('timer', () {
    for (final demo in [false, true]) {
      for (final locale in const [Locale('en'), Locale('bn')]) {
        for (final scale in [1.0, 1.3, 2.0]) {
          testWidgets(
            'readable at full size, question area kept, on 360×690 (${demo ? 'demo' : 'signed in'}, ${locale.languageCode}, '
            'text scale $scale)',
            (tester) async {
              tester.view.physicalSize = const Size(360, 690);
              tester.view.devicePixelRatio = 1;
              addTearDown(tester.view.reset);
              if (demo) {
                await tester.pumpWidget(const SizedBox());
                db = memoryDatabase();
                await pumpApp(
                  tester,
                  token: null,
                  locale: locale,
                  textScale: scale,
                  papers: papers,
                  database: db,
                  examClock: clock,
                );
                final tryDemo = find.text(locale.languageCode == 'bn' ? 'আগে একটু ঘুরে দেখি' : 'Look around first');
                await reveal(tester, tryDemo);
                await tester.tap(tryDemo);
                await tester.pumpAndSettle();
              } else {
                await pump(tester, locale: locale, textScale: scale);
              }
              await openStart(tester, 'DU_A_2025-26');
              final startButton = find.byType(FilledButton);
              await reveal(tester, startButton);
              await tester.tap(startButton);
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);
              final time = find.text(locale.languageCode == 'bn' ? '৪৫:০০' : '45:00');
              final style = tester.widget<Text>(time).style!;
              final rect = tester.getRect(time);
              // Drawn at its full size (never scaled down to fit), and wholly on screen.
              expect(rect.height, greaterThanOrEqualTo(style.fontSize! * scale * 0.95));
              expect(find.ancestor(of: time, matching: find.byType(FittedBox)), findsNothing);
              expect(rect.left, greaterThanOrEqualTo(0));
              expect(rect.right, lessThanOrEqualTo(360));
              expect(time.hitTestable(), findsOneWidget);
              expect(submitButton().hitTestable(), findsOneWidget);
              if (demo) expect(find.text(locale.languageCode == 'bn' ? 'ডেমো' : 'Demo'), findsOneWidget);
              final area = tester.getSize(
                find.byWidgetPredicate((w) => w is ListView && '${w.key}'.contains('question-')),
              );
              // Only the timer and Submit stay fixed: the question keeps most of the screen even at text scale 2.0
              // (code review: with the header and count fixed too, Bangla at 2.0 left 118 px, about one option).
              expect(area.height, greaterThanOrEqualTo(380));
              // And the question itself opens in view, with room to read it (code review: at 2.0 in Bangla the stem
              // once opened below the fold, under the subject and a large flag button).
              final list = tester.getRect(
                find.byWidgetPredicate((w) => w is ListView && '${w.key}'.contains('question-')),
              );
              final stem = tester.getRect(find.byType(RichQuestion).first);
              expect(
                list.bottom - stem.top,
                greaterThanOrEqualTo(scale >= 2 ? 100 : 200),
                reason: 'the stem is in view',
              );
            },
          );
        }
      }
    }
  });

  IconButton previousButton(WidgetTester tester) => tester.widget<IconButton>(
    find.descendant(of: find.byKey(const ValueKey('exam-previous')), matching: find.byType(IconButton)),
  );

  group('Previous at large text', () {
    for (final locale in const [Locale('en'), Locale('bn')]) {
      testWidgets('a round arrow named "Previous": off on question 1, back from question 2 (${locale.languageCode})', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(360, 690);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final bn = locale.languageCode == 'bn';
        await pump(tester, locale: locale, textScale: 2);
        await start(tester);
        final previous = find.byTooltip(bn ? 'আগেরটা' : 'Previous');
        expect(previous, findsOneWidget);
        expect(tester.getSize(previous).height, greaterThanOrEqualTo(48));
        expect(tester.getSize(previous).width, greaterThanOrEqualTo(48));
        expect(previousButton(tester).onPressed, isNull);
        await tester.tap(find.text(bn ? 'পরেরটা' : 'Next'));
        await tester.pumpAndSettle();
        expect(at(2, 5, bn: bn), findsOneWidget);
        expect(previousButton(tester).onPressed, isNotNull);
        await tester.tap(previous);
        await tester.pumpAndSettle();
        expect(at(1, 5, bn: bn), findsOneWidget);
        // The flag, under the options at this size: it still toggles, says so, and is a real target.
        final flag = find.text(bn ? 'চিহ্ন দাও' : 'Flag');
        await reveal(tester, flag);
        expect(tester.getSize(find.byKey(const ValueKey('exam-flag'))).height, greaterThanOrEqualTo(48));
        await tester.tap(flag);
        await tester.pumpAndSettle();
        final flagged = find.text(bn ? 'পরে দেখবো' : 'Flagged');
        await reveal(tester, flagged);
        expect(flagged, findsOneWidget);
        final semantics = tester.ensureSemantics();
        expect(
          tester.getSemantics(
            find.ancestor(
              of: flagged,
              matching: find.byWidgetPredicate((w) => w is Semantics && w.properties.toggled != null),
            ),
          ),
          isSemantics(isToggled: true),
        );
        semantics.dispose();
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('blanks, flags and the clock', () {
    testWidgets('a flagged question without an answer is counted as blank', (tester) async {
      await pump(tester);
      await start(tester);
      await tapFlag(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      await tapOption(tester, 'ক');
      await tester.tap(submitButton());
      await tester.pumpAndSettle();
      expect(stillEmpty(tester), '4');
    });

    testWidgets('time up while the submit dialog is open: the dialog goes, the answers are handed in', (tester) async {
      await pump(tester);
      await start(tester);
      await tapOption(tester, 'ক');
      await tester.tap(submitButton());
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      clock.advance(const Duration(minutes: 45));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byType(ResultScreen), findsOneWidget);
      expect(find.text("Time is up. Your answers were handed in."), findsOneWidget);
      expect(await running(tester), isNull);
    });
  });

  group('Course home and the running exam', () {
    testWidgets("Course home isn't recomputed on every tick of the exam's clock", (tester) async {
      await pump(tester);
      await start(tester);
      await tester.tap(find.byIcon(AppIcons.close));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Leave'));
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(tester.element(find.byType(CourseHomeScreen)));
      var events = 0;
      final sub = container.listen(courseHomeProvider, (_, _) => events++);
      addTearDown(sub.close);
      for (var i = 0; i < 5; i++) {
        clock.advance(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
      }
      expect(events, 0);
      expect(find.widgetWithText(FilledButton, 'Back to the exam'), findsOneWidget);
    });

    testWidgets('an exam handed in by its timer while the student is on Course home: said once, with its result', (
      tester,
    ) async {
      await pump(tester);
      await start(tester);
      await tester.tap(find.byIcon(AppIcons.close));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Leave'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(FilledButton, 'Back to the exam'), findsOneWidget);
      clock.advance(const Duration(minutes: 45));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(await running(tester), isNull);
      expect(find.text('Back to the exam'), findsNothing);
      expect(find.text("Time is up. Your answers were handed in."), findsOneWidget);
      await tester.tap(find.text('See your result'));
      await tester.pumpAndSettle();
      expect(find.byType(ResultScreen), findsOneWidget);
      await tester.tap(find.byTooltip('Go to Home'));
      await tester.pumpAndSettle();
      expect(find.byType(CourseHomeScreen), findsOneWidget);
      expect(find.text("Time is up. Your answers were handed in."), findsNothing); // said once
      expect(find.text('See your result'), findsNothing);
    });
  });

  group('exam screen states', () {
    testWidgets('while the saved exam is being read: a labelled spinner', (tester) async {
      final gate = Completer<void>();
      await pump(tester, store: (db) => GatedExamStore(db, gate.future), settle: false);
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      router(tester).go(Routes.exam('attempt-1'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.bySemanticsLabel('Opening the exam'), findsOneWidget);
      gate.complete();
      await tester.pumpAndSettle();
    });

    testWidgets("an exam store that can't be read: says so, and Try again reads it again", (tester) async {
      late FlakyOpenExamStore store;
      await pump(tester, store: (db) => store = FlakyOpenExamStore(db));
      await tester.runAsync(
        () => seedRunningExam(db, noteCode: 'DU_A_2025-26', endAt: now.add(const Duration(hours: 1))),
      );
      router(tester).go(Routes.exam('attempt-1'));
      await tester.pumpAndSettle();
      expect(find.text("The exam couldn't be opened. Try again."), findsOneWidget);
      store.broken = false;
      await tester.tap(find.widgetWithText(FilledButton, 'Try again'));
      await tester.pumpAndSettle();
      expect(at(1, 5), findsOneWidget);
    });
  });

  group('text scale 2.0 on a 360×690 phone', () {
    for (final locale in const [Locale('en'), Locale('bn')]) {
      for (final brightness in Brightness.values) {
        testWidgets('nothing overflows on the start sheet, the exam, the dialogs and the answer sheet '
            '(${locale.languageCode}, ${brightness.name})', (tester) async {
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
          tester.view.physicalSize = const Size(360, 690);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await pump(tester, locale: locale, textScale: 2);
          await openStart(tester, 'DU_A_2025-26');
          expect(tester.takeException(), isNull);
          final startButton = find.byType(FilledButton);
          await reveal(tester, startButton);
          expect(startButton.hitTestable(), findsOneWidget);
          await tester.tap(startButton);
          await tester.pumpAndSettle();
          expect(find.byType(ExamScreen), findsOneWidget);
          expect(tester.takeException(), isNull);
          final bn = locale.languageCode == 'bn';
          expect(find.text(bn ? '৪৫:০০' : '45:00').hitTestable(), findsOneWidget, reason: 'the timer is never cut off');
          await reveal(tester, find.bySemanticsLabel(RegExp(bn ? '^অপশন ঘ' : '^Option ঘ')));
          expect(tester.takeException(), isNull);
          await tester.tap(find.byIcon(AppIcons.close));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await tester.tap(find.text(bn ? 'পরীক্ষায় থাকি' : 'Stay in the exam'));
          await tester.pumpAndSettle();
          await tester.tap(submitButton());
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await tester.tapAt(const Offset(10, 10)); // the scrim
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip(bn ? 'উত্তরপত্র' : 'Answer sheet'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final last = find.bySemanticsLabel(RegExp(bn ? '^প্রশ্ন ৫' : r'^Question 5,'));
          await reveal(tester, last);
          expect(tester.takeException(), isNull);
          expect(last.hitTestable(), findsOneWidget);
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
