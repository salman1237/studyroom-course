import 'dart:convert';

// F041: the practice setup and the subject drill screens (FR-6.1, FR-4.7, Rule E5).
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/router.dart';
import 'package:studyroom_course/app/routes.dart';
import 'package:studyroom_course/app/theme/tokens.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/db/exam_store.dart';
import 'package:studyroom_course/core/widgets/answer_parts.dart';
import 'package:studyroom_course/core/widgets/app_card.dart';
import 'package:studyroom_course/core/widgets/rich_question.dart';
import 'package:studyroom_course/core/widgets/status_chip.dart';
import 'package:studyroom_course/features/practice/data/drill_controller.dart';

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
      final tryDemo = find.text(locale.languageCode == 'bn' ? 'ডেমো চালু করুন' : 'Try the demo');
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
      expect(find.text('Subject drill'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Physics (2)'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Chemistry (1)'), findsOneWidget);
      expect(find.textContaining('Mathematics'), findsNothing); // its only question is a bonus without a key
      for (final n in ['10', '20', '30']) {
        expect(find.widgetWithText(ChoiceChip, n), findsOneWidget);
      }
      expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Physics (2)')).selected, isTrue);
      expect(find.text('2 questions in this subject are on this phone, so the drill will have 2.'), findsOneWidget);
    });

    testWidgets('a set not downloaded is not drawn from', (tester) async {
      final repo = downloaded()..bundles['DU_A_2024-25'] = paperText(noteCode: 'DU_A_2024-25'); // listed, not stored
      await open(tester, repo: repo);
      expect(find.widgetWithText(ChoiceChip, 'Physics (2)'), findsOneWidget);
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
      expect(find.widgetWithText(ChoiceChip, 'Physics (2)'), findsOneWidget, reason: 'its 6 physics are not counted');
    });

    testWidgets('a paper served without its answers is never drawn from', (tester) async {
      final repo = downloaded()
        ..stored['DU_A_2024-25'] = 'v1-test'
        ..bundles['DU_A_2024-25'] = withheldPaperOf(paperText(noteCode: 'DU_A_2024-25'));
      await open(tester, repo: repo);
      expect(find.widgetWithText(ChoiceChip, 'Physics (2)'), findsOneWidget);
    });

    testWidgets('nothing downloaded: says so, with a way to Past papers', (tester) async {
      await open(tester, repo: downloaded(any: false));
      expect(find.textContaining('There are no papers on this phone yet.'), findsOneWidget);
      expect(find.text('Start practice'), findsNothing);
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
      expect(find.widgetWithText(ChoiceChip, 'Physics (2)'), findsOneWidget);
      // A correction: q2 now held (never drawn, never shown with a key).
      await store(
        'v2-test',
        paperText(
          noteCode: 'DU_A_2025-26',
          release: 'v2-test',
          questions: const [('q1', 'physics', 'A', false, false), ('q2', 'physics', null, true, false)],
        ),
      );
      expect(find.widgetWithText(ChoiceChip, 'Physics (1)'), findsOneWidget);
      await tapText(tester, 'Start practice');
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
      expect(find.widgetWithText(ChoiceChip, 'Physics (1)'), findsOneWidget); // q2 held in the new release
      expect(repo.bundleCalls, 1);
      // The server still answers an older release than it lists: fetched once, not again at every read.
      repo.bundles['DU_A_2025-26'] = paperText(noteCode: 'DU_A_2025-26', release: 'v0-old');
      await tester.runAsync(
        () => db.saveBundle(noteCode: 'X', release: 'v1', etag: null, json: '{}', at: DateTime.utc(2026, 12, 23)),
      );
      await tester.pumpAndSettle();
      expect(repo.bundleCalls, 1);
      await open(tester, repo: older()..bundleFailWith = const CourseApiUnavailable('bundle'));
      expect(find.widgetWithText(ChoiceChip, 'Physics (2)'), findsOneWidget); // offline: the copy on the phone
    });

    testWidgets('sign-out warns that practice answers not sent would be lost (not counted as mocks)', (tester) async {
      final repo = downloaded()
        ..bundles['DU_A_2024-25'] = paperText(
          noteCode: 'DU_A_2024-25',
          questions: const [('r1', 'physics', 'B', false, false)],
        )
        ..stored['DU_A_2024-25'] = 'v1-test';
      await open(tester, repo: repo);
      await tapText(tester, 'Start practice');
      for (var i = 0; i < 3; i++) {
        await tapOption(tester, 'D');
        await tapText(tester, i == 2 ? 'See summary' : 'Next question');
      }
      expect(await tester.runAsync(() => db.select(db.syncQueue).get()), hasLength(2)); // one per set
      await tapText(tester, 'Back to Practice');
      await tester.tap(find.text('Home').last); // sign-out is on Course home
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Sign out'));
      await tester.pumpAndSettle();
      final dialog = find.byType(AlertDialog);
      expect(
        find.descendant(of: dialog, matching: find.textContaining("Practice answers that haven't been sent yet")),
        findsOneWidget,
      );
      expect(find.descendant(of: dialog, matching: find.textContaining('mock')), findsNothing); // not counted as mocks
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
    });

    testWidgets('?subject= preselects a subject', (tester) async {
      await open(tester, location: Routes.practiceIn('chemistry'));
      expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Chemistry (1)')).selected, isTrue);
    });

    testWidgets("the course can't be read: an error with Try again", (tester) async {
      final repo = downloaded()..courseFailWith = const CourseApiUnavailable('course');
      await open(tester, repo: repo);
      expect(find.text("Practice couldn't be opened. Try again."), findsOneWidget);
      repo.courseFailWith = null;
      await tapText(tester, 'Try again');
      expect(find.text('Subject drill'), findsOneWidget);
    });
  });

  group('the drill (instant explanation)', () {
    testWidgets('a question with a figure the app cannot draw says so', (tester) async {
      final paper = jsonDecode(paperText(noteCode: 'DU_A_2025-26')) as Map<String, Object?>;
      for (final q in (paper['questions'] as List).cast<Map<String, Object?>>()) {
        q['svg'] = '<svg xmlns="http://www.w3.org/2000/svg"></svg>';
      }
      await open(tester, repo: downloaded()..bundles['DU_A_2025-26'] = jsonEncode(paper));
      await tapText(tester, 'Start practice');
      expect(find.text("A figure in this question can't be shown."), findsOneWidget);
    });

    testWidgets('right: "Right", your answer is the correct one, the explanation; then the next question', (
      tester,
    ) async {
      await open(tester);
      await tapText(tester, 'Start practice');
      expect(find.text('Question 1 of 2'), findsOneWidget);
      expect(find.text('From: Test University admission test DU_A_2025-26'), findsOneWidget); // Rule A4
      expect(find.text('Next question'), findsNothing);
      final id = shown(tester);
      final key = id == 'q1' ? 'A' : 'B';
      await tapOption(tester, key);
      expect(label('Right'), findsOneWidget);
      expect(label('Option $key, Your answer, Correct answer'), findsOneWidget);
      expect(find.text('Explanation'), findsOneWidget);
      await tapText(tester, 'Next question');
      expect(find.text('Question 2 of 2'), findsOneWidget);
      expect(label('Right'), findsNothing);
    });

    testWidgets('wrong: "Wrong", your option and the correct one; summary counts; back to Practice', (tester) async {
      await open(tester);
      await tapText(tester, 'Start practice');
      await tapOption(tester, 'D'); // wrong on either
      expect(label('Wrong'), findsOneWidget);
      expect(label('Option D, Your answer'), findsOneWidget);
      final key = shown(tester) == 'q1' ? 'A' : 'B';
      expect(label('Option $key, Correct answer'), findsOneWidget);
      await tapText(tester, 'Next question');
      final key2Id = shown(tester);
      await tapText(tester, 'Skip');
      expect(label('Skipped'), findsOneWidget);
      final key2 = key2Id == 'q1' ? 'A' : 'B';
      await reveal(tester, label('Option $key2, Correct answer')); // skipped: the answer is still shown
      expect(find.bySemanticsLabel(RegExp('Your answer')), findsNothing);
      await tapText(tester, 'See summary');
      expect(find.text('Practice done'), findsOneWidget);
      expect(label('Right: 0'), findsOneWidget);
      expect(label('Wrong: 1'), findsOneWidget);
      expect(label('Skipped: 1'), findsOneWidget);
      expect(find.text('2 of 2 questions done'), findsOneWidget);
      await tapText(tester, 'Back to Practice');
      expect(find.text('Practice done'), findsNothing);
      await reveal(tester, find.text('Subject drill')); // the list keeps its scroll position
      expect(find.text('Subject drill'), findsOneWidget);
    });

    testWidgets('leaving early asks; "Keep practising" stays; "End practice" keeps what was answered', (tester) async {
      await open(tester);
      await tapText(tester, 'Start practice');
      await tapOption(tester, 'A');
      await tester.tap(find.byTooltip('End practice'));
      await tester.pumpAndSettle();
      expect(find.text('End this practice?'), findsOneWidget);
      await tapText(tester, 'Keep practising');
      expect(find.text('Question 1 of 2'), findsOneWidget);
      final back = find.byType(BackButtonListener);
      expect(back, findsNothing);
      await tester.binding.handlePopRoute(); // the system back
      await tester.pumpAndSettle();
      expect(find.text('End this practice?'), findsOneWidget);
      await tapText(tester, 'End practice');
      expect(find.text('Practice done'), findsOneWidget);
      expect(find.text('1 of 2 questions done'), findsOneWidget);
      final rows = await tester.runAsync(() => db.select(db.examSessions).get());
      expect(rows!.single.status, ExamStatus.submitted.name);
      expect(await tester.runAsync(() => db.select(db.syncQueue).get()), hasLength(1));
    });

    testWidgets("an answer that can't be saved: said, and not shown as answered", (tester) async {
      await open(tester, store: _BrokenStore.new);
      await tapText(tester, 'Start practice');
      await tapOption(tester, 'A');
      expect(find.text("Your answer couldn't be saved. Try again."), findsOneWidget);
      expect(label('Right'), findsNothing);
      expect(find.text('Next question'), findsNothing);
    });

    testWidgets('the drill screen opened with no drill: says so, with a way back', (tester) async {
      await open(tester, location: Routes.drill);
      expect(find.text("This practice isn't open any more."), findsOneWidget);
      await tapText(tester, 'Back to Practice');
      expect(find.text('Subject drill'), findsOneWidget);
    });
  });

  group('in Bangla', () {
    testWidgets("Bangla digits, the paper's letters and words", (tester) async {
      await open(tester, locale: const Locale('bn'));
      expect(find.text('বিষয়ভিত্তিক অনুশীলন'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'পদার্থবিজ্ঞান (২)'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, '১০'), findsOneWidget);
      await tapText(tester, 'অনুশীলন শুরু করুন');
      expect(find.text('প্রশ্ন ১/২'), findsOneWidget);
      await tapOption(tester, 'ঘ', word: 'অপশন');
      expect(label('ভুল'), findsOneWidget);
      await tapText(tester, 'পরের প্রশ্ন');
      await tapText(tester, 'বাদ দিন');
      await tapText(tester, 'সারাংশ দেখুন');
      expect(label('ভুল: ১'), findsOneWidget);
      expect(find.text('২টির মধ্যে ২টি প্রশ্ন শেষ'), findsOneWidget);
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
      await tapText(tester, bn ? 'অনুশীলন শুরু করুন' : 'Start practice');
      expect(tester.takeException(), isNull);
      await tapOption(tester, bn ? 'ক' : 'A', word: bn ? 'অপশন' : 'Option');
      await tapText(tester, bn ? 'পরের প্রশ্ন' : 'Next question');
      await tapOption(tester, bn ? 'ক' : 'A', word: bn ? 'অপশন' : 'Option');
      await tapText(tester, bn ? 'সারাংশ দেখুন' : 'See summary');
      expect(find.text(bn ? 'অনুশীলন শেষ' : 'Practice done'), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(await tester.runAsync(() => db.select(db.syncQueue).get()), isEmpty); // the demo sends nothing
    });
  }

  group('the new look (F070)', () {
    /// The circle round [letter]'s option: its fill (null when outlined).
    Color? fill(WidgetTester tester, String letter) =>
        tester.widget<AnswerLetter>(find.byWidgetPredicate((w) => w is AnswerLetter && w.letter == letter)).color;

    double contrast(Color a, Color b) {
      final (l1, l2) = (a.computeLuminance(), b.computeLuminance());
      return (l1 > l2 ? l1 + 0.05 : l2 + 0.05) / (l1 > l2 ? l2 + 0.05 : l1 + 0.05);
    }

    for (final brightness in Brightness.values) {
      testWidgets('setup: white words on the hero, subject and count as pills (${brightness.name})', (tester) async {
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        await open(tester);
        expectWhiteOnHero(tester);
        final physics = tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Physics (2)'));
        expect(physics.selected, isTrue);
        expect(physics.showCheckmark, isFalse);
        final primary = Theme.of(tester.element(find.byType(ChoiceChip).first)).colorScheme.primary;
        expect(physics.color!.resolve({WidgetState.selected}), primary);
        expect(tester.takeException(), isNull);
      });

      testWidgets('drill: letters outlined until answered; then yours red, the correct green (${brightness.name})', (
        tester,
      ) async {
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        await open(tester);
        await tapText(tester, 'Start practice');
        for (final letter in ['A', 'B', 'C', 'D']) {
          expect(fill(tester, letter), isNull, reason: letter);
        }
        final key = shown(tester) == 'q1' ? 'A' : 'B';
        await tapOption(tester, 'D');
        final colors = brightness == Brightness.dark ? AnswerColors.dark : AnswerColors.light;
        expect(fill(tester, 'D'), colors.wrong);
        expect(fill(tester, key), colors.correct);
        expect(fill(tester, 'C'), isNull);
        for (final letter in ['D', key]) {
          final ink = tester
              .widget<Text>(
                find.descendant(
                  of: find.byWidgetPredicate((w) => w is AnswerLetter && w.letter == letter),
                  matching: find.text(letter),
                ),
              )
              .style!
              .color!;
          expect(contrast(ink, fill(tester, letter)!), greaterThanOrEqualTo(4.5), reason: letter);
        }
      });
    }

    testWidgets('drill: the outcome is a chip read out at once; the explanation in its box; the bar moves on', (
      tester,
    ) async {
      await open(tester);
      await tapText(tester, 'Start practice');
      double bar() => tester
          .widget<FractionallySizedBox>(
            find.descendant(
              of: find.byKey(const ValueKey('drill-progress')),
              matching: find.byType(FractionallySizedBox),
            ),
          )
          .widthFactor!;
      expect(bar(), 0);
      await tapOption(tester, 'D');
      expect(bar(), 0.5); // one of two done
      final chip = tester.widget<StatusChip>(find.byType(StatusChip));
      expect((chip.label, chip.tone, chip.icon), ('Wrong', ChipTone.danger, Icons.cancel));
      final live = tester.widget<Semantics>(
        find.ancestor(of: find.byType(StatusChip), matching: find.byType(Semantics)).first,
      );
      expect(live.properties.liveRegion, isTrue);
      await reveal(tester, find.byType(ExplanationBox));
      expect(find.descendant(of: find.byType(ExplanationBox), matching: find.text('Explanation')), findsOneWidget);
      for (final text in tester.widgetList<RichQuestion>(find.byType(RichQuestion))) {
        expect((text.style?.fontWeight ?? FontWeight.normal).value, lessThanOrEqualTo(FontWeight.w500.value));
      }
    });

    for (final brightness in Brightness.values) {
      testWidgets('the subject pill shows on the grey ground, and its words read (${brightness.name})', (tester) async {
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        await open(tester);
        await tapText(tester, 'Start practice');
        final pill = find.byType(SubjectPill);
        final context = tester.element(pill);
        final brand = BrandColors.of(context);
        final background = SubjectPill.backgroundOf(context);
        final box = tester.widget<DecoratedBox>(find.descendant(of: pill, matching: find.byType(DecoratedBox)).first);
        expect((box.decoration as BoxDecoration).color, background);
        expect(background, isNot(brand.ground));
        expect(contrast(brand.muted, background), greaterThanOrEqualTo(4.5));
      });
    }

    testWidgets('a question with no explanation says so, in the explanation box', (tester) async {
      final repo = FakePapersRepository()
        ..stored['DU_A_2025-26'] = 'v1-test'
        ..bundles['DU_A_2025-26'] = paperText(noteCode: 'DU_A_2025-26');
      await open(tester, repo: repo);
      await tapText(tester, 'Start practice');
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

    testWidgets('summary: on the hero, the counts as cards', (tester) async {
      await open(tester);
      await tapText(tester, 'Start practice');
      await tapOption(tester, 'D');
      await tapText(tester, 'Next question');
      await tapText(tester, 'Skip');
      await tapText(tester, 'See summary');
      expectWhiteOnHero(tester);
      for (final count in ['Right: 0', 'Wrong: 1', 'Skipped: 1']) {
        expect(
          find.ancestor(of: find.text(count), matching: find.byType(AppCard)),
          findsOneWidget,
          reason: count,
        );
      }
    });

    testWidgets('dark mode at text scale 2.0 on 360×690: setup and an answered question fit', (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      tester.view.physicalSize = const Size(360, 690);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await open(tester, textScale: 2);
      expect(tester.takeException(), isNull);
      await tapText(tester, 'Start practice');
      await tapOption(tester, 'D');
      await reveal(tester, find.text('Next question'));
      expect(tester.takeException(), isNull);
    });
  });
}
