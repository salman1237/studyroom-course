import 'dart:convert';
// F041: the practice setup and the subject drill screens (FR-6.1, FR-4.7, Rule E5).
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/router.dart';
import 'package:studyroom_course/app/routes.dart';
import 'package:studyroom_course/app/theme/icons.dart';
import 'package:studyroom_course/app/theme/tokens.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/db/exam_store.dart';
import 'package:studyroom_course/core/subjects/subject_look.dart';
import 'package:studyroom_course/core/widgets/answer_parts.dart';
import 'package:studyroom_course/core/widgets/ask_sheet.dart';
import 'package:studyroom_course/core/widgets/option_bubble.dart';
import 'package:studyroom_course/core/widgets/pill_button.dart';
import 'package:studyroom_course/core/widgets/rich_question.dart';
import 'package:studyroom_course/core/widgets/sheet_hero.dart';
import 'package:studyroom_course/core/widgets/step_bubbles.dart';
import 'package:studyroom_course/features/course_home/data/course_home_data.dart';
import 'package:studyroom_course/features/course_home/domain/home.dart';
import 'package:studyroom_course/features/practice/data/drill_controller.dart';
import 'package:studyroom_course/features/practice/presentation/drill_screen.dart';

import '../../helpers/activity_fakes.dart';
import '../../helpers/app_harness.dart';
import '../../helpers/exam_fakes.dart';
import '../../helpers/papers_fakes.dart';
import '../../helpers/ranked_fakes.dart';
import '../../helpers/sync_fakes.dart';

/// Saving a drill answer fails.
class _BrokenStore extends ExamStore {
  _BrokenStore(super.db);

  @override
  Future<void> saveDrillAnswer({
    required String attemptId,
    required String questionId,
    required String? choice,
    required DateTime at,
  }) async => throw StateError('disk full');
}

void main() {
  late AppDatabase db;
  late FakePapersRepository papers;

  // paperText(): q1 A, q2 B (physics); q3 C, q4 D held (chemistry); q5 bonus without a key (math).
  FakePapersRepository downloaded({String language = 'en', bool any = true}) {
    final repo = FakePapersRepository();
    if (any) {
      repo.stored['DU_A_2025-26'] = 'v1-test';
      repo.bundles['DU_A_2025-26'] = paperText(
        noteCode: 'DU_A_2025-26',
        language: language,
        explanations: const {'q1': 'Because A.', 'q2': 'B, because of <b>this</b>.'},
      );
    }
    return repo;
  }

  Future<void> open(
    WidgetTester tester, {
    String location = Routes.practice,
    Locale locale = const Locale('en'),
    double textScale = 1,
    bool demo = false,
    FakePapersRepository? repo,
    ExamStore Function(AppDatabase db)? store,
    List<Override> extra = const [],
  }) async {
    usePhone(tester);
    db = memoryDatabase();
    papers = repo ?? downloaded(language: locale.languageCode);
    await pumpApp(
      tester,
      locale: locale,
      textScale: textScale,
      database: db,
      token: demo ? null : 'test-token',
      papers: papers,
      examStore: store?.call(db),
      courseApi: FakeCourseApi()..onSubmit = (_) async => throw const CourseApiUnavailable('attempts'),
      overrides: [drillRandomProvider.overrideWithValue(() => Random(5)), ...extra],
    );
    if (demo) {
      final tryDemo = find.text(locale.languageCode == 'bn' ? 'আগে একটু ঘুরে দেখি' : 'Look around first');
      await tester.ensureVisible(tryDemo);
      await tester.tap(tryDemo);
      await tester.pumpAndSettle();
    }
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).read(routerProvider).go(location);
    await tester.pumpAndSettle();
  }

  Finder label(String text) => find.bySemanticsLabel(RegExp('^${RegExp.escape(text)}(\$|\n)'));

  Future<void> reveal(WidgetTester tester, Finder finder) async {
    final down = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);
    if (finder.evaluate().isEmpty && down.evaluate().isNotEmpty) {
      await tester.drag(down.last, const Offset(0, 10000)); // from the top (the last: the route on top)
      await tester.pumpAndSettle();
      if (finder.evaluate().isEmpty) await tester.scrollUntilVisible(finder, 200, scrollable: down.last);
    }
    await tester.ensureVisible(finder.first);
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    final f = find.text(text);
    await reveal(tester, f);
    await tester.tap(f.first);
    await tester.pumpAndSettle();
  }

  /// Starts a drill of 10 in [subject]: its tile, then Start in its sheet.
  Future<void> startDrill(WidgetTester tester, {String subject = 'physics'}) async {
    final tile = find.byKey(ValueKey('practice-subject-$subject'));
    await reveal(tester, tile);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    final start = find.descendant(of: find.byType(BottomSheet), matching: find.byType(PillButton));
    await tester.ensureVisible(start);
    await tester.pumpAndSettle();
    await tester.tap(start);
    await tester.pumpAndSettle();
  }

  /// [line] on [subject]'s tile.
  Finder tileLine(String subject, String line) =>
      find.descendant(of: find.byKey(ValueKey('practice-subject-$subject')), matching: find.text(line));

  /// The question shown, q1 or q2 (its stem is "Question <id>"; shown at the top of a new question).
  String shown(WidgetTester tester) {
    final ids = [
      for (final id in ['q1', 'q2'])
        if (find.textContaining('Question $id', findRichText: true).evaluate().isNotEmpty) id,
    ];
    expect(ids, hasLength(1));
    return ids.single;
  }

  Future<void> tapOption(WidgetTester tester, String letter, {String word = 'Option'}) async {
    final option = find.bySemanticsLabel(RegExp('^$word ${RegExp.escape(letter)}(\$|\n)'));
    await reveal(tester, option);
    await tester.tap(option.first);
    await tester.pumpAndSettle();
  }

  group('setup', () {
    testWidgets('subjects with the questions on this phone (no held question, no bonus without a key), 10/20/30', (
      tester,
    ) async {
      await open(tester);
      expect(find.text('By subject'), findsOneWidget);
      expect(tileLine('physics', '2 questions'), findsOneWidget);
      expect(tileLine('chemistry', '1 question'), findsOneWidget);
      expect(find.textContaining('Mathematics'), findsNothing); // its only question is a bonus without a key
      await tester.tap(find.byKey(const ValueKey('practice-subject-physics')));
      await tester.pumpAndSettle();
      for (final n in [10, 20, 30]) {
        final choice = find.byKey(ValueKey('count-$n'));
        expect(tester.getSemantics(choice), isSemantics(label: '$n', isChecked: n == 10, hasTapAction: true));
      }
      expect(find.text('This subject has 2 questions on this phone, so that is what you get.'), findsOneWidget);
    });

    testWidgets('a set not downloaded is not drawn from', (tester) async {
      final repo = downloaded()..bundles['DU_A_2024-25'] = paperText(noteCode: 'DU_A_2024-25'); // listed, not stored
      await open(tester, repo: repo);
      expect(tileLine('physics', '2 questions'), findsOneWidget);
    });

    testWidgets('a ranked paper (F050) is never drawn from, even downloaded with its answers', (tester) async {
      final repo = downloaded()
        ..sets['DU-A-bn'] = [testSet('DU_A_2025-26', '2025-26'), testSet('DU_A_2024-25', '2024-25', ranked: true)]
        ..stored['DU_A_2024-25'] = 'v1-test'
        ..bundles['DU_A_2024-25'] = paperText(
          noteCode: 'DU_A_2024-25',
          questions: [for (var i = 1; i <= 6; i++) ('r$i', 'physics', 'A', false, false)],
        );
      await open(tester, repo: repo);
      expect(tileLine('physics', '2 questions'), findsOneWidget, reason: 'its 6 physics are not counted');
    });

    testWidgets('a paper served without its answers is never drawn from', (tester) async {
      final repo = downloaded()
        ..stored['DU_A_2024-25'] = 'v1-test'
        ..bundles['DU_A_2024-25'] = withheldPaperOf(paperText(noteCode: 'DU_A_2024-25'));
      await open(tester, repo: repo);
      expect(tileLine('physics', '2 questions'), findsOneWidget);
    });

    testWidgets('nothing downloaded: says so, with a way to Past papers', (tester) async {
      await open(tester, repo: downloaded(any: false));
      expect(find.textContaining('There are no papers on this phone yet.'), findsOneWidget);
      expect(find.byKey(const ValueKey('hub-quick')), findsNothing);
      await tapText(tester, 'Go to Past papers');
      expect(find.text('Past papers'), findsWidgets);
    });

    testWidgets('a paper downloaded while Practice is open joins the pool; a new release replaces the old', (
      tester,
    ) async {
      await open(tester, repo: downloaded(any: false));
      expect(find.textContaining('There are no papers on this phone yet.'), findsOneWidget);
      Future<void> store(String release, String text) async {
        papers.stored['DU_A_2025-26'] = release;
        papers.bundles['DU_A_2025-26'] = text;
        await tester.runAsync(
          () => db.saveBundle(
            noteCode: 'DU_A_2025-26',
            release: release,
            etag: null,
            json: text,
            at: DateTime.utc(2026, 12, 23),
          ),
        );
        await tester.pumpAndSettle();
      }

      await store('v1-test', paperText(noteCode: 'DU_A_2025-26')); // opened from Past papers
      expect(tileLine('physics', '2 questions'), findsOneWidget);
      // A correction: q2 now held (never drawn, never shown with a key).
      await store(
        'v2-test',
        paperText(
          noteCode: 'DU_A_2025-26',
          release: 'v2-test',
          questions: const [('q1', 'physics', 'A', false, false), ('q2', 'physics', null, true, false)],
        ),
      );
      expect(tileLine('physics', '1 question'), findsOneWidget);
      await startDrill(tester);
      expect(find.text('Question 1 of 1'), findsOneWidget);
    });

    testWidgets('a stored copy older than the release the course lists: the new release is fetched; offline the copy', (
      tester,
    ) async {
      FakePapersRepository older() => downloaded()
        // On the phone: an older release where q2 was not yet held. The course lists v1-test, where it is.
        ..storedTexts['DU_A_2025-26'] = paperText(noteCode: 'DU_A_2025-26', release: 'v0-old')
        ..bundles['DU_A_2025-26'] = paperText(
          noteCode: 'DU_A_2025-26',
          questions: const [('q1', 'physics', 'A', false, false), ('q2', 'physics', null, true, false)],
        );
      final repo = older();
      await open(tester, repo: repo);
      expect(tileLine('physics', '1 question'), findsOneWidget); // q2 held in the new release
      expect(repo.bundleCalls, 1);
      // The server still answers an older release than it lists: fetched once, not again at every read.
      repo.bundles['DU_A_2025-26'] = paperText(noteCode: 'DU_A_2025-26', release: 'v0-old');
      await tester.runAsync(
        () => db.saveBundle(noteCode: 'X', release: 'v1', etag: null, json: '{}', at: DateTime.utc(2026, 12, 23)),
      );
      await tester.pumpAndSettle();
      expect(repo.bundleCalls, 1);
      await open(tester, repo: older()..bundleFailWith = const CourseApiUnavailable('bundle'));
      expect(tileLine('physics', '2 questions'), findsOneWidget); // offline: the copy on the phone
    });

    testWidgets('sign-out warns that practice answers not sent would be lost (not counted as mocks)', (tester) async {
      final repo = downloaded()
        ..bundles['DU_A_2024-25'] = paperText(
          noteCode: 'DU_A_2024-25',
          questions: const [('r1', 'physics', 'B', false, false)],
        )
        ..stored['DU_A_2024-25'] = 'v1-test';
      await open(tester, repo: repo);
      await startDrill(tester);
      for (var i = 0; i < 3; i++) {
        await tapOption(tester, 'D');
        await tapText(tester, i == 2 ? 'Finish' : 'Next');
      }
      expect(await tester.runAsync(() => db.select(db.syncQueue).get()), hasLength(2)); // one per set
      await tapText(tester, 'Done');
      await tester.tap(find.text('Home').last);
      await tester.pumpAndSettle();
      await openProfile(tester); // sign-out is on Profile
      final signOut = find.byKey(const Key('sign-out'));
      await tester.ensureVisible(signOut);
      await tester.pumpAndSettle();
      await tester.tap(signOut);
      await tester.pumpAndSettle();
      final dialog = find.byType(AskSheet);
      expect(
        find.descendant(of: dialog, matching: find.textContaining("Practice answers that haven't been sent yet")),
        findsOneWidget,
      );
      expect(find.descendant(of: dialog, matching: find.textContaining('mock')), findsNothing); // not counted as mocks
      await tester.tap(find.text('Stay'));
      await tester.pumpAndSettle();
    });

    testWidgets("?subject= opens that subject's sheet, each time it is asked; an unknown one opens none", (
      tester,
    ) async {
      Finder inSheet(String text) => find.descendant(of: find.byType(BottomSheet), matching: find.text(text));
      await open(tester, location: Routes.practiceIn('chemistry'));
      expect(inSheet('Chemistry'), findsOneWidget);
      await tester.tapAt(const Offset(10, 10)); // the scrim
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      final router = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).read(routerProvider);
      router.go(Routes.practiceIn('chemistry')); // again, from Progress
      await tester.pumpAndSettle();
      expect(inSheet('Chemistry'), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      router.go(Routes.practiceIn('astrology'));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
    });

    testWidgets("the course can't be read: an error with Try again", (tester) async {
      final repo = downloaded()..courseFailWith = const CourseApiUnavailable('course');
      await open(tester, repo: repo);
      expect(find.text("Practice couldn't be opened. Try again."), findsOneWidget);
      repo.courseFailWith = null;
      await tapText(tester, 'Try again');
      expect(find.text('By subject'), findsOneWidget);
    });
  });

  group('the drill (instant explanation)', () {
    testWidgets('a question with a figure the app cannot draw says so', (tester) async {
      final paper = jsonDecode(paperText(noteCode: 'DU_A_2025-26')) as Map<String, Object?>;
      for (final q in (paper['questions'] as List).cast<Map<String, Object?>>()) {
        q['svg'] = '<svg xmlns="http://www.w3.org/2000/svg"></svg>';
      }
      await open(tester, repo: downloaded()..bundles['DU_A_2025-26'] = jsonEncode(paper));
      await startDrill(tester);
      expect(find.text("A figure in this question can't be shown."), findsOneWidget);
    });

    testWidgets('right: "Right", your answer is the correct one, the explanation; then the next question', (
      tester,
    ) async {
      await open(tester);
      await startDrill(tester);
      expect(find.text('Question 1 of 2'), findsOneWidget);
      expect(find.text('From: DU A 2025-26'), findsOneWidget);
      expect(find.text(practiceNoteEn), findsOneWidget); // D-095
      expect(find.text('Next'), findsNothing);
      final id = shown(tester);
      final key = id == 'q1' ? 'A' : 'B';
      await tapOption(tester, key);
      expect(label('Right'), findsOneWidget);
      expect(label('Option $key, Your answer, Correct answer'), findsOneWidget);
      expect(find.text('Explanation'), findsOneWidget);
      await tapText(tester, 'Next');
      expect(find.text('Question 2 of 2'), findsOneWidget);
      expect(label('Right'), findsNothing);
    });

    testWidgets('wrong: "Wrong", your option and the correct one; summary counts; back to Practice', (tester) async {
      await open(tester);
      await startDrill(tester);
      await tapOption(tester, 'D'); // wrong on either
      final key = shown(tester) == 'q1' ? 'A' : 'B';
      expect(label('Wrong. It is $key'), findsOneWidget);
      expect(label('Option D, Your answer'), findsOneWidget);
      expect(label('Option $key, Correct answer'), findsOneWidget);
      await tapText(tester, 'Next');
      final key2Id = shown(tester);
      await tapText(tester, 'Skip');
      final key2 = key2Id == 'q1' ? 'A' : 'B';
      expect(label('Skipped. It is $key2'), findsOneWidget);
      await reveal(tester, label('Option $key2, Correct answer')); // skipped: the answer is still shown
      expect(find.bySemanticsLabel(RegExp('Your answer')), findsNothing);
      await tapText(tester, 'Finish');
      expect(find.text('Practice done'), findsOneWidget);
      expect(label('Right: 0'), findsOneWidget);
      expect(find.text('right out of 2'), findsOneWidget);
      for (final count in ['0, Right', '1, Wrong', '1, Skipped']) {
        await reveal(tester, label(count));
        expect(label(count), findsOneWidget);
      }
      await tapText(tester, 'Done');
      expect(find.text('Practice done'), findsNothing);
      await reveal(tester, find.text('By subject')); // the list keeps its scroll position
      expect(find.text('By subject'), findsOneWidget);
    });

    testWidgets('leaving early asks; "Keep going" stays; "End" keeps what was answered', (tester) async {
      await open(tester);
      await startDrill(tester);
      await tapOption(tester, 'A');
      await tester.tap(find.byTooltip('End'));
      await tester.pumpAndSettle();
      expect(find.text('End this practice?'), findsOneWidget);
      await tapText(tester, 'Keep going');
      expect(find.text('Question 1 of 2'), findsOneWidget);
      final back = find.byType(BackButtonListener);
      expect(back, findsNothing);
      await tester.binding.handlePopRoute(); // the system back
      await tester.pumpAndSettle();
      expect(find.text('End this practice?'), findsOneWidget);
      await tapText(tester, 'End');
      expect(find.text('Practice done'), findsOneWidget);
      expect(find.text('right out of 1'), findsOneWidget);
      await reveal(tester, find.text('1 of 2 questions done'));
      final rows = await tester.runAsync(() => db.select(db.examSessions).get());
      expect(rows!.single.status, ExamStatus.submitted.name);
      expect(await tester.runAsync(() => db.select(db.syncQueue).get()), hasLength(1));
    });

    testWidgets("an answer that can't be saved: said, and not shown as answered", (tester) async {
      await open(tester, store: _BrokenStore.new);
      await startDrill(tester);
      await tapOption(tester, 'A');
      expect(find.text("Your answer couldn't be saved. Try again."), findsOneWidget);
      expect(label('Right'), findsNothing);
      expect(find.text('Next'), findsNothing);
    });

    testWidgets('the drill screen opened with no drill: says so, with a way back', (tester) async {
      await open(tester, location: Routes.drill);
      expect(find.text("This practice isn't open any more."), findsOneWidget);
      await tapText(tester, 'Back to Practice');
      expect(find.text('By subject'), findsOneWidget);
    });
  });

  group('in Bangla', () {
    testWidgets("Bangla digits, the paper's letters and words", (tester) async {
      await open(tester, locale: const Locale('bn'));
      expect(find.text('বিষয় ধরে'), findsOneWidget);
      expect(tileLine('physics', 'পদার্থবিজ্ঞান'), findsOneWidget);
      expect(tileLine('physics', '২টা প্রশ্ন'), findsOneWidget);
      await startDrill(tester);
      expect(find.text('প্রশ্ন ১/২'), findsOneWidget);
      await tapOption(tester, 'ঘ', word: 'অপশন');
      expect(find.bySemanticsLabel(RegExp('^ভুল। উত্তর |^ভুল. উত্তর ')), findsOneWidget);
      await tapText(tester, 'পরেরটা');
      await tapText(tester, 'বাদ দাও');
      await tapText(tester, 'শেষ');
      expect(find.text('২টার মধ্যে ঠিক'), findsOneWidget);
      await reveal(tester, label('১, ভুল'));
    });
  });

  for (final locale in const [Locale('en'), Locale('bn')]) {
    testWidgets('text scale 2.0 on 360×690 in the demo (${locale.languageCode}): nothing overflows', (tester) async {
      tester.view.physicalSize = const Size(360, 690);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final bn = locale.languageCode == 'bn';
      await open(tester, locale: locale, textScale: 2, demo: true);
      expect(tester.takeException(), isNull);
      expect(find.text(bn ? 'ডেমো' : 'Demo'), findsOneWidget);
      await startDrill(tester);
      expect(tester.takeException(), isNull);
      await tapOption(tester, bn ? 'ক' : 'A', word: bn ? 'অপশন' : 'Option');
      await tapText(tester, bn ? 'পরেরটা' : 'Next');
      await tapOption(tester, bn ? 'ক' : 'A', word: bn ? 'অপশন' : 'Option');
      await tapText(tester, bn ? 'শেষ' : 'Finish');
      expect(find.text(bn ? 'অনুশীলন শেষ' : 'Practice done'), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(await tester.runAsync(() => db.select(db.syncQueue).get()), isEmpty); // the demo sends nothing
    });
  }

  group('the new look (F070)', () {
    /// The circle round [letter]'s option: its fill (null when outlined).
    Color? fill(WidgetTester tester, String letter) {
      final bubble = tester.widget<OptionBubble>(find.byWidgetPredicate((w) => w is OptionBubble && w.label == letter));
      return bubble.filled ? bubble.fill : null;
    }

    double contrast(Color a, Color b) {
      final (l1, l2) = (a.computeLuminance(), b.computeLuminance());
      return (l1 > l2 ? l1 + 0.05 : l2 + 0.05) / (l1 > l2 ? l2 + 0.05 : l1 + 0.05);
    }

    for (final brightness in Brightness.values) {
      testWidgets("the quick quiz on the student's sheet, a subject in its own colour (${brightness.name})", (
        tester,
      ) async {
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        await open(tester);
        final quick = find.byKey(const ValueKey('hub-quick'));
        // Three questions here can be drilled: the quiz says 3, not 10.
        expect(
          tester.getSemantics(quick),
          isSemantics(label: 'Quick quiz, 3 questions, all subjects mixed', isButton: true, hasTapAction: true),
        );
        expect(find.descendant(of: quick, matching: find.byType(SheetHero)), findsOneWidget);
        final physics = find.byKey(const ValueKey('practice-subject-physics'));
        final ground = tester.widget<Material>(find.descendant(of: physics, matching: find.byType(Material)).first);
        expect(ground.color, SubjectLook.physics.colors(tester.element(physics)).soft);
        expect(tester.takeException(), isNull);
      });

      testWidgets('drill: letters outlined until answered; then yours red, the correct green (${brightness.name})', (
        tester,
      ) async {
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        await open(tester);
        await startDrill(tester);
        for (final letter in ['A', 'B', 'C', 'D']) {
          expect(fill(tester, letter), isNull, reason: letter);
        }
        final key = shown(tester) == 'q1' ? 'A' : 'B';
        await tapOption(tester, 'D');
        final colors = brightness == Brightness.dark ? AnswerColors.dark : AnswerColors.light;
        expect(fill(tester, 'D'), colors.wrongFill);
        expect(fill(tester, key), colors.correctFill);
        expect(fill(tester, 'C'), isNull);
        for (final letter in ['D', key]) {
          expect(contrast(colors.onFill, fill(tester, letter)!), greaterThanOrEqualTo(4.5), reason: letter);
        }
      });
    }

    testWidgets('drill: the outcome at the foot, read out at once; the explanation in its box; a bubble filled', (
      tester,
    ) async {
      await open(tester);
      await startDrill(tester);
      List<Color?> steps() => tester.widget<StepBubbles>(find.byKey(const ValueKey('drill-progress'))).colors;
      expect(steps(), [null, null]);
      await tapOption(tester, 'D');
      expect(steps(), [AnswerColors.light.wrongFill, null]); // one of two done, wrong
      final foot = find.byKey(const ValueKey('drill-outcome'));
      expect(tester.widget<Semantics>(foot).properties.liveRegion, isTrue);
      expect(find.descendant(of: foot, matching: find.byIcon(AppIcons.close)), findsOneWidget);
      expect(
        find.descendant(of: foot, matching: find.text('Wrong')),
        findsOneWidget,
        reason: 'the word too (E5)',
      );
      await reveal(tester, find.byType(ExplanationBox));
      expect(find.descendant(of: find.byType(ExplanationBox), matching: find.text('Explanation')), findsOneWidget);
      for (final text in tester.widgetList<RichQuestion>(find.byType(RichQuestion))) {
        expect((text.style?.fontWeight ?? FontWeight.normal).value, lessThanOrEqualTo(FontWeight.w500.value));
      }
    });

    testWidgets('a question with no explanation says so, in the explanation box', (tester) async {
      final repo = FakePapersRepository()
        ..stored['DU_A_2025-26'] = 'v1-test'
        ..bundles['DU_A_2025-26'] = paperText(noteCode: 'DU_A_2025-26');
      await open(tester, repo: repo);
      await startDrill(tester);
      await tapOption(tester, 'D');
      await reveal(tester, find.byType(ExplanationBox));
      expect(
        find.descendant(
          of: find.byType(ExplanationBox),
          matching: find.text('There is no explanation for this question.'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('"Once more" starts another drill in the same subject; one paper practised has none', (tester) async {
      await open(tester);
      await startDrill(tester);
      await tapOption(tester, 'D');
      await tapText(tester, 'Next');
      await tapText(tester, 'Skip');
      await tapText(tester, 'Finish');
      expect(find.text('No problem, this is how you learn. Once more?'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('drill-more')));
      await tester.pumpAndSettle();
      expect(find.text('Question 1 of 2'), findsOneWidget);
      final drill = ProviderScope.containerOf(tester.element(find.byType(DrillScreen))).read(drillControllerProvider)!;
      expect((drill.subject, drill.count, drill.finished), ('physics', 10, false));
      // Both drills are kept, each as its own session.
      expect(await tester.runAsync(() => db.select(db.examSessions).get()), hasLength(2));
    });

    for (final (what, leave, stays) in [
      ('Done', (WidgetTester tester) => tester.tap(find.byKey(const ValueKey('drill-back'))), true),
      ("the system's back", (WidgetTester tester) => tester.binding.handlePopRoute(), false),
    ]) {
      testWidgets('"Once more" and $what in the same breath: no drill is left open without a screen', (tester) async {
        await open(tester);
        await startDrill(tester);
        await tapOption(tester, 'D');
        await tapText(tester, 'Next');
        await tapText(tester, 'Skip');
        await tapText(tester, 'Finish');
        await tester.tap(find.byKey(const ValueKey('drill-more')));
        await leave(tester);
        await tester.pumpAndSettle();
        expect(find.byType(DrillScreen), stays ? findsOneWidget : findsNothing);
        if (stays) {
          expect(find.text('Question 1 of 2'), findsOneWidget);
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          await tapText(tester, 'End');
          await tester.tap(find.byKey(const ValueKey('drill-back')));
          await tester.pumpAndSettle();
        }
        // Practice still starts one.
        await startDrill(tester);
        expect(find.byType(DrillScreen), findsOneWidget);
        expect(find.text('Question 1 of 2'), findsOneWidget);
      });
    }

    testWidgets('dark mode at text scale 2.0 on 360×690: setup and an answered question fit', (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      tester.view.physicalSize = const Size(360, 690);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await open(tester, textScale: 2);
      expect(tester.takeException(), isNull);
      await startDrill(tester);
      await tapOption(tester, 'D');
      await reveal(tester, find.text('Next'));
      expect(tester.takeException(), isNull);
    });
  });

  group('the hub (F096)', () {
    SubjectTally tally(String subject, int right, int wrong) =>
        SubjectTally(subject: subject, right: right, wrong: wrong);

    Future<void> withActivity(WidgetTester tester, List<SubjectTally> subjects, {Locale locale = const Locale('en')}) =>
        open(
          tester,
          locale: locale,
          extra: [courseActivitySourceProvider.overrideWithValue(FakeActivity(CourseActivity(subjects: subjects)))],
        );

    double top(WidgetTester tester, String subject) =>
        tester.getTopLeft(find.byKey(ValueKey('practice-subject-$subject'))).dx +
        tester.getTopLeft(find.byKey(ValueKey('practice-subject-$subject'))).dy * 1000;

    testWidgets('the weakest subjects this phone can drill come first, with the share right; a tap offers 10', (
      tester,
    ) async {
      await withActivity(tester, [
        tally('physics', 6, 6), // 50 %
        tally('chemistry', 3, 7), // 30 %: the weakest
        tally('math', 0, 10), // 0 %, but no math question can be drilled here (q5 is a bonus without a key)
      ]);
      expect(find.text('Your weakest subjects come first'), findsOneWidget);
      expect(find.byKey(const ValueKey('practice-subject-math')), findsNothing);
      expect(top(tester, 'chemistry'), lessThan(top(tester, 'physics')), reason: 'the weakest first');
      expect(tileLine('chemistry', '30% right'), findsOneWidget);
      expect(tileLine('physics', '50% right'), findsOneWidget);
      await startDrill(tester, subject: 'chemistry');
      final drill = ProviderScope.containerOf(tester.element(find.byType(DrillScreen))).read(drillControllerProvider)!;
      expect((drill.subject, drill.count, drill.quick), ('chemistry', 10, false));
    });

    testWidgets("no subject with 10 answers yet: the papers' order, and nothing said about weak ones", (tester) async {
      await withActivity(tester, [tally('chemistry', 0, 9)]);
      expect(find.text('Your weakest subjects come first'), findsNothing);
      expect(top(tester, 'physics'), lessThan(top(tester, 'chemistry')));
      await withActivity(tester, const []);
      expect(find.text('Your weakest subjects come first'), findsNothing);
      expect(tileLine('physics', '2 questions'), findsOneWidget);
    });

    testWidgets('Bangla: the share in Bangla digits', (tester) async {
      await withActivity(tester, [tally('physics', 3, 7)], locale: const Locale('bn'));
      expect(find.text('দুর্বল বিষয়গুলো আগে'), findsOneWidget);
      expect(tileLine('physics', '৩০% সঠিক'), findsOneWidget);
    });

    testWidgets('quick quiz: 10 at most from every subject, never answered first; named on the summary', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.byKey(const ValueKey('hub-quick')));
      await tester.pumpAndSettle();
      final drill = ProviderScope.containerOf(tester.element(find.byType(DrillScreen))).read(drillControllerProvider)!;
      expect((drill.subject, drill.quick), (null, true));
      // Every drillable question here: q1, q2 (physics) and q3 (chemistry); never the held q4 or the keyless q5.
      expect({for (final q in drill.questions) q.question.id}, {'q1', 'q2', 'q3'});
      expect(find.text('Question 1 of 3'), findsOneWidget);
      final end = find.byTooltip('End');
      await tester.tap(end);
      await tester.pumpAndSettle();
      await tapText(tester, 'End');
      await reveal(tester, find.text('Quick quiz'));
      expect(find.text('Quick quiz'), findsOneWidget, reason: 'the summary names it');
    });

    testWidgets('the tiles: the quiz across, then two side by side; one under another at text 2.0', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await open(tester);
      Rect at(String key) => tester.getRect(find.byKey(ValueKey(key)));
      expect(at('hub-quick').width, greaterThan(at('hub-flash').width * 2));
      expect(at('hub-mistakes').top, at('hub-flash').top);
      expect(at('hub-flash').top, greaterThan(at('hub-quick').bottom));
      expect(at('hub-mistakes').height, at('hub-flash').height, reason: 'a row as tall as its tallest tile');
      for (final locale in const [Locale('en'), Locale('bn')]) {
        for (final brightness in Brightness.values) {
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
          tester.view.physicalSize = const Size(360, 690);
          await open(tester, locale: locale, textScale: 2);
          expect(tester.takeException(), isNull, reason: '${locale.languageCode} ${brightness.name}');
          final across = at('hub-quick').width;
          await reveal(tester, find.byKey(const ValueKey('hub-flash')));
          expect(at('hub-flash').width, across, reason: 'one under another');
          for (final key in [
            'hub-quick',
            'hub-mistakes',
            'hub-flash',
            'practice-subject-physics',
            'practice-subject-chemistry',
          ]) {
            await reveal(tester, find.byKey(ValueKey(key)));
            expect(tester.takeException(), isNull, reason: key);
          }
        }
      }
    });
  });
}
