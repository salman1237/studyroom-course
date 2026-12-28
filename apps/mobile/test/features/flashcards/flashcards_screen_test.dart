// F054: flash cards from Practice (FR-6.3, Q-29): flip to the answer and the explanation, then "Know it" / "Again" by
// button or swipe; leaving asks; the summary; nothing saved. EN and BN, text scale 2.0. No real server.
import 'dart:convert';
import 'dart:math';
import 'dart:ui' show AccessibilityFeatures;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/router.dart';
import 'package:studyroom_course/app/routes.dart';
import 'package:studyroom_course/app/theme/tokens.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/db/exam_store.dart';
import 'package:studyroom_course/features/practice/presentation/drill_screen.dart';
import 'package:studyroom_course/features/flashcards/presentation/flashcards_screen.dart';
import 'package:studyroom_course/features/practice/data/drill_controller.dart';
import 'package:studyroom_course/features/practice/presentation/practice_screen.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/exam_fakes.dart';
import '../../helpers/papers_fakes.dart';

const noteCode = 'DU_A_2025-26';

void main() {
  late AppDatabase db;

  // paperText(): q1 A, q2 B (physics); q3 C, q4 D held (chemistry); q5 bonus without a key (math).
  String bundle(String language) =>
      paperText(noteCode: noteCode, language: language, explanations: const {'q1': 'Why q1 is A', 'q2': 'Why q2 is B'});

  FakePapersRepository downloaded(String text) => FakePapersRepository()
    ..stored[noteCode] = 'v1-test'
    ..bundles[noteCode] = text;

  Future<void> open(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    double textScale = 1,
    String? paper,
  }) async {
    await tester.pumpWidget(const SizedBox());
    db = memoryDatabase();
    await pumpApp(
      tester,
      locale: locale,
      textScale: textScale,
      database: db,
      papers: downloaded(paper ?? bundle(locale.languageCode)),
      overrides: [drillRandomProvider.overrideWithValue(() => Random(5))],
    );
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).read(routerProvider).go(Routes.practice);
    await tester.pumpAndSettle();
  }

  Future<void> reveal(WidgetTester tester, Finder finder) async {
    final down = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);
    if (finder.evaluate().isEmpty && down.evaluate().isNotEmpty) {
      await tester.scrollUntilVisible(finder, 200, scrollable: down.last);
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

  /// Opens a deck from the hub (F096): the Flash cards tile, then the sheet's start (its subject and count as chosen).
  Future<void> openDeck(WidgetTester tester, {bool bn = false, String? subject}) async {
    final tile = find.byKey(const ValueKey('hub-flash'));
    await reveal(tester, tile);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    if (subject != null) {
      final chip = find.descendant(of: find.byType(BottomSheet), matching: find.widgetWithText(ChoiceChip, subject));
      await tester.tap(chip);
      await tester.pumpAndSettle();
    }
    await tapText(tester, bn ? 'ফ্ল্যাশ কার্ড শুরু করুন' : 'Start flash cards');
  }

  Finder label(String text) => find.bySemanticsLabel(RegExp('^${RegExp.escape(text)}(\$|\n)'));

  /// The question id on the card shown.
  String shown() =>
      ['q1', 'q2'].singleWhere((id) => find.textContaining('Question $id', findRichText: true).evaluate().isNotEmpty);

  String key(String id) => id == 'q1' ? 'A' : 'B';

  Future<void> swipe(WidgetTester tester, double dx) async {
    await tester.drag(find.byType(Dismissible), Offset(dx, 0));
    await tester.pumpAndSettle();
  }

  testWidgets('the front hides the answer; "Show answer" turns it to the correct option and the explanation', (
    tester,
  ) async {
    await open(tester);
    await openDeck(tester);
    expect(find.byType(FlashcardsScreen), findsOneWidget);
    expect(find.text('0 of 2 known'), findsOneWidget);
    final id = shown();
    for (final c in ['A', 'B', 'C', 'D']) {
      expect(find.textContaining('$c of $id', findRichText: true), findsOneWidget);
    }
    expect(find.text('Correct answer'), findsNothing);
    expect(find.textContaining('Why $id', findRichText: true), findsNothing);
    expect(find.text('Know it'), findsNothing, reason: 'rated only once the answer was seen');
    expect(
      tester.widget<Dismissible>(find.byType(Dismissible)).direction,
      DismissDirection.none,
      reason: 'no swipe on the front',
    );
    await tapText(tester, 'Show answer');
    expect(label('Option ${key(id)}, Correct answer'), findsOneWidget);
    expect(find.text('Correct answer'), findsOneWidget);
    expect(find.textContaining('Why $id is ${key(id)}', findRichText: true), findsOneWidget);
    expect(find.text('Know it'), findsOneWidget);
    expect(find.text('Again'), findsOneWidget);
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('a five-option card shows option E and turns to E as the answer (F105, scale $scale)', (tester) async {
      final data = jsonDecode(bundle('en')) as Map<String, Object?>;
      for (final q in (data['questions']! as List).cast<Map<String, Object?>>()) {
        final options = q['options']! as Map<String, Object?>;
        options['E'] = {'html': 'E of ${q['id']}', 'latex_ok': true};
        q['answer'] = 'E';
      }
      await open(tester, textScale: scale, paper: jsonEncode(data));
      await openDeck(tester);
      final id = shown();
      await reveal(tester, find.textContaining('E of $id', findRichText: true));
      await tapText(tester, 'Show answer');
      await reveal(tester, label('Option E, Correct answer'));
      expect(label('Option E, Correct answer'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a held question never becomes a card; the source line; no explanation said so', (tester) async {
    await open(tester);
    await openDeck(tester, subject: 'Chemistry (1)');
    expect(find.text('0 of 1 known'), findsOneWidget, reason: 'q4 is held: only q3');
    expect(find.textContaining('Question q3', findRichText: true), findsOneWidget);
    expect(find.text('From: Test University admission test $noteCode'), findsOneWidget);
    await tapText(tester, 'Show answer');
    expect(label('Option C, Correct answer'), findsOneWidget);
    expect(find.text('There is no explanation for this question.'), findsOneWidget);
  });

  testWidgets('a question with a figure says the figure is not shown', (tester) async {
    final paper = jsonDecode(bundle('en')) as Map<String, Object?>;
    for (final q in (paper['questions']! as List).cast<Map<String, Object?>>()) {
      if (q['subject'] == 'physics') q['svg'] = '<svg xmlns="http://www.w3.org/2000/svg"></svg>';
    }
    await open(tester, paper: jsonEncode(paper));
    await openDeck(tester);
    expect(find.text("A figure in this question can't be shown."), findsOneWidget);
  });

  testWidgets('a tap on the card turns it over too', (tester) async {
    await open(tester);
    await openDeck(tester);
    await tester.tap(find.textContaining('Question ${shown()}', findRichText: true));
    await tester.pumpAndSettle();
    expect(find.text('Correct answer'), findsOneWidget);
  });

  testWidgets('"Again" puts a card at the back, "Know it" takes it out; the summary; back to Practice; nothing saved', (
    tester,
  ) async {
    await open(tester);
    await openDeck(tester);
    final first = shown();
    await tapText(tester, 'Show answer');
    await tapText(tester, 'Again');
    expect(find.text('0 of 2 known'), findsOneWidget);
    final second = shown();
    expect(second, isNot(first));
    expect(find.text('Correct answer'), findsNothing, reason: 'the next card shows its front');
    await tapText(tester, 'Show answer');
    await tapText(tester, 'Know it');
    expect(find.text('1 of 2 known'), findsOneWidget);
    expect(shown(), first, reason: 'the card seen again comes back');
    await tapText(tester, 'Show answer');
    await tapText(tester, 'Know it');
    expect(find.text('Deck done'), findsOneWidget);
    expect(label('Known first time: 1 of 2'), findsOneWidget);
    expect(label('Seen again: 1'), findsOneWidget);
    expect(find.textContaining("aren't saved"), findsOneWidget);
    await tapText(tester, 'Back to Practice');
    expect(find.byType(PracticeScreen), findsOneWidget);
    expect(find.byType(FlashcardsScreen), findsNothing);
    final sessions = await tester.runAsync(() => db.select(db.examSessions).get());
    expect(sessions, isEmpty, reason: 'self-rated: nothing is saved or sent');
  });

  testWidgets('once the answer shows, a swipe right is "Know it" and a swipe left is "Again"', (tester) async {
    await open(tester);
    await openDeck(tester);
    final first = shown();
    await tapText(tester, 'Show answer');
    await swipe(tester, -600); // left: again
    expect(find.text('0 of 2 known'), findsOneWidget);
    expect(shown(), isNot(first));
    await tapText(tester, 'Show answer');
    await swipe(tester, 600); // right: know it
    expect(find.text('1 of 2 known'), findsOneWidget);
    expect(shown(), first);
  });

  testWidgets('leaving asks: "Keep going" stays, "End flash cards" goes back to Practice', (tester) async {
    await open(tester);
    await openDeck(tester);
    await tester.tap(find.byTooltip('End flash cards'));
    await tester.pumpAndSettle();
    expect(find.text('End flash cards?'), findsOneWidget);
    await tester.tap(find.text('Keep going'));
    await tester.pumpAndSettle();
    expect(find.byType(FlashcardsScreen), findsOneWidget);
    await tester.tap(find.byTooltip('End flash cards'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'End flash cards'));
    await tester.pumpAndSettle();
    expect(find.byType(FlashcardsScreen), findsNothing);
    expect(find.byType(PracticeScreen), findsOneWidget);
  });

  /// The largest Y turn of the card now (0 = flat).
  double turn(WidgetTester tester) {
    // The card's half turn on the Y axis: 0 flat (either face), up to 1 edge-on.
    final flip = tester.widget<Transform>(find.byKey(const ValueKey('card-flip')));
    return 1 - flip.transform.entry(0, 0).abs();
  }

  testWidgets('the card turns over when flipped', (tester) async {
    await open(tester);
    await openDeck(tester);
    await tester.tap(find.text('Show answer'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(turn(tester), greaterThan(0.1), reason: 'part way through the flip, the card is turned');
    expect(find.text('Correct answer'), findsNothing, reason: 'the front until it is edge-on');
    await tester.pumpAndSettle();
    expect(find.text('Correct answer'), findsOneWidget, reason: 'then the back, the right way round');
    expect(turn(tester), lessThan(1e-6));
  });

  testWidgets('with Reduce Motion the card shows its answer at once, without turning', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = _ReducedMotion();
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await open(tester);
    await openDeck(tester);
    await tester.tap(find.text('Show answer'));
    await tester.pump();
    expect(find.text('Correct answer'), findsOneWidget);
    expect(turn(tester), lessThan(1e-6));
    expect(tester.widget<Dismissible>(find.byType(Dismissible)).movementDuration, Duration.zero);
  });

  group('scrolling a long card at text scale 2.0', () {
    double offset(WidgetTester tester) => tester
        .state<ScrollableState>(
          find.descendant(of: find.byKey(const ValueKey('card-flip')), matching: find.byType(Scrollable)).first,
        )
        .position
        .pixels;

    Future<void> scrollCard(WidgetTester tester, double dy) async {
      await tester.drag(
        find.descendant(of: find.byKey(const ValueKey('card-flip')), matching: find.byType(Scrollable)).first,
        Offset(0, dy),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('the back opens where the front was; a card back after "Again" starts at the top', (tester) async {
      tester.view.physicalSize = const Size(360, 690);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await open(tester, textScale: 2);
      await openDeck(tester);
      final first = shown();
      await scrollCard(tester, -120);
      final front = offset(tester);
      expect(front, greaterThan(0));
      await tester.tap(find.text('Show answer'));
      await tester.pumpAndSettle();
      expect(offset(tester), front, reason: 'the flip keeps the place');
      await scrollCard(tester, -2000); // to the end of the back
      await tester.tap(find.text('Again'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Show answer'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Know it'));
      await tester.pumpAndSettle();
      expect(shown(), first);
      expect(offset(tester), 0, reason: 'the question is in view again');
    });
  });

  testWidgets('the system back asks too', (tester) async {
    await open(tester);
    await openDeck(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('End flash cards?'), findsOneWidget);
    expect(find.byType(FlashcardsScreen), findsOneWidget);
  });

  testWidgets("a wipe of the phone's data closes the deck", (tester) async {
    await open(tester);
    await openDeck(tester);
    final store = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).read(examStoreProvider);
    await tester.runAsync(store.clear);
    await tester.pumpAndSettle();
    expect(find.text("These flash cards aren't open any more."), findsOneWidget);
    await tapText(tester, 'Back to Practice');
    expect(find.byType(PracticeScreen), findsOneWidget);
  });

  testWidgets('a quick tap on "Flash cards" and "Start practice" opens only the sheet, no drill under it', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2000); // tall: the tile and Start practice show at once
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await open(tester);
    final start = find.text('Start practice');
    expect(start.hitTestable(), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('hub-flash')));
    await tester.tap(start); // the same frame: the sheet isn't on screen yet
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.byType(DrillScreen, skipOffstage: false), findsNothing);
    await tester.tap(find.text('Start flash cards'));
    await tester.pumpAndSettle();
    expect(find.byType(FlashcardsScreen), findsOneWidget);
    expect(find.byType(DrillScreen, skipOffstage: false), findsNothing);
  });

  testWidgets('a double tap on "Flash cards" opens one sheet', (tester) async {
    await open(tester);
    final tile = find.byKey(const ValueKey('hub-flash'));
    await reveal(tester, tile);
    await tester.tap(tile);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
  });

  testWidgets('the sheet starts the subject and number chosen in it; closed, it starts nothing', (tester) async {
    await open(tester);
    final tile = find.byKey(const ValueKey('hub-flash'));
    await reveal(tester, tile);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(find.text('Number of cards'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10)); // the scrim
    await tester.pumpAndSettle();
    expect(find.text('Number of cards'), findsNothing);
    expect(find.byType(FlashcardsScreen, skipOffstage: false), findsNothing);
    await openDeck(tester);
    expect(find.byType(FlashcardsScreen), findsOneWidget);
  });

  testWidgets('Bangla: words and digits', (tester) async {
    await open(tester, locale: const Locale('bn'));
    await openDeck(tester, bn: true);
    expect(find.text('২টির মধ্যে ০টি জানা'), findsOneWidget);
    await tapText(tester, 'উত্তর দেখুন');
    expect(find.text('জানি'), findsOneWidget);
    expect(find.text('আবার'), findsOneWidget);
    await tapText(tester, 'জানি');
    expect(find.text('২টির মধ্যে ১টি জানা'), findsOneWidget);
    await tapText(tester, 'উত্তর দেখুন');
    await tapText(tester, 'জানি');
    expect(find.text('কার্ড শেষ'), findsOneWidget);
    expect(label('প্রথমবারেই জানা: ২টির মধ্যে ২টি'), findsOneWidget);
  });

  group('text scale 2.0 on a 360×690 phone', () {
    for (final locale in const [Locale('en'), Locale('bn')]) {
      testWidgets('nothing overflows; both faces can be rated (${locale.languageCode})', (tester) async {
        tester.view.physicalSize = const Size(360, 690);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final bn = locale.languageCode == 'bn';
        await open(tester, locale: locale, textScale: 2);
        await openDeck(tester, bn: bn);
        expect(tester.takeException(), isNull);
        final show = find.text(bn ? 'উত্তর দেখুন' : 'Show answer');
        expect(show.hitTestable(), findsOneWidget);
        await tester.tap(show);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text(bn ? 'জানি' : 'Know it').hitTestable(), findsOneWidget);
        expect(find.text(bn ? 'আবার' : 'Again').hitTestable(), findsOneWidget);
      });
    }
  });

  group('the new look (F096)', () {
    for (final brightness in Brightness.values) {
      testWidgets(
        'header, Question then Answer on the card, the deck behind, tinted Again / Know it (${brightness.name})',
        (tester) async {
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
          await open(tester);
          await openDeck(tester);
          final context = tester.element(find.byType(FlashcardsScreen));
          final theme = Theme.of(context);
          final answers = theme.extension<AnswerColors>()!;
          final card = BrandColors.of(context).card;
          expect(find.text('Flash cards'), findsOneWidget);
          expect(find.byKey(const ValueKey('flash-known')), findsOneWidget);
          expect(find.byKey(const ValueKey('flash-side-front')), findsOneWidget);
          expect(find.byKey(const ValueKey('flash-side-back')), findsNothing);
          final front = tester.widget<Text>(
            find.descendant(of: find.byKey(const ValueKey('flash-side-front')), matching: find.text('Question')),
          );
          expect(front.style?.color, theme.colorScheme.primary);
          // Two cards behind, drawn under the card and never read out.
          final stack = tester.widget<Stack>(find.byKey(const ValueKey('flash-stack')));
          expect(stack.children, hasLength(3));
          for (final shape in stack.children.take(2)) {
            expect((shape as Positioned).child, isA<ExcludeSemantics>());
          }
          await tapText(tester, 'Show answer');
          expect(find.byKey(const ValueKey('flash-side-back')), findsOneWidget);
          final back = tester.widget<Text>(
            find.descendant(of: find.byKey(const ValueKey('flash-side-back')), matching: find.text('Answer')),
          );
          expect(back.style?.color, answers.correct);
          for (final (key, color, word) in [
            ('flash-again', answers.wrong, 'Again'),
            ('flash-know', answers.correct, 'Know it'),
          ]) {
            final button = find.byKey(ValueKey(key));
            final material = tester.widget<Material>(
              find.descendant(of: button, matching: find.byType(Material)).first,
            );
            expect(material.color, Color.alphaBlend(color.withValues(alpha: 0.10), card), reason: key);
            expect(tester.widget<Text>(find.descendant(of: button, matching: find.text(word))).style?.color, color);
            expect(tester.widget<Icon>(find.descendant(of: button, matching: find.byType(Icon))).color, color);
            expect(tester.getSize(button).height, greaterThanOrEqualTo(AppSizes.buttonHeight));
            expect(tester.getSemantics(button), isSemantics(label: word, isButton: true, hasTapAction: true));
          }
        },
      );
    }

    testWidgets('the flip takes at most 300 ms (Rules E6)', (tester) async {
      await open(tester);
      await openDeck(tester);
      await tester.tap(find.text('Show answer'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(turn(tester), lessThan(1e-6));
      expect(find.text('Correct answer'), findsOneWidget);
    });
  });
}

class _ReducedMotion implements AccessibilityFeatures {
  @override
  bool get disableAnimations => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => false;
}
