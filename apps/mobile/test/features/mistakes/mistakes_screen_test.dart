// F053: Fix my mistakes on the Practice screen (FR-6.2): the count, a session of them, and a question leaving the
// list once answered right. EN and BN, the demo, text scale 2.0. No real server.
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/router.dart';
import 'package:studyroom_course/app/routes.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/auth/session.dart';
import 'package:studyroom_course/core/bubbles/bubble_field.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/db/exam_store.dart';
import 'package:studyroom_course/features/practice/data/drill_controller.dart';
import 'package:studyroom_course/features/practice/presentation/drill_screen.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/exam_fakes.dart';
import '../../helpers/papers_fakes.dart';
import '../../helpers/sync_fakes.dart';

const noteCode = 'DU_A_2025-26';
final t0 = DateTime.utc(2026, 12, 24, 9);

void main() {
  late AppDatabase db;

  // paperText(): q1 A, q2 B (physics); q3 C, q4 D held (chemistry); q5 bonus without a key (math).
  FakePapersRepository downloaded(String language) => FakePapersRepository()
    ..stored[noteCode] = 'v1-test'
    ..bundles[noteCode] = paperText(noteCode: noteCode, language: language);

  /// A mock handed in [minutes] after t0 with [answers], [demo] or not.
  Future<void> handedIn(Map<String, String> answers, {int minutes = 0, bool demo = false, String id = 'm1'}) =>
      seedSubmittedExam(
        db,
        attemptId: id,
        startedAt: t0.add(Duration(minutes: minutes)),
        noteCode: noteCode,
        demo: demo,
        result: resultText(),
        answers: answers,
      );

  Future<void> open(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    double textScale = 1,
    bool demo = false,
    Future<void> Function()? seed,
  }) async {
    await tester.pumpWidget(const SizedBox());
    db = memoryDatabase();
    if (seed != null) await tester.runAsync(seed);
    await pumpApp(
      tester,
      locale: locale,
      textScale: textScale,
      database: db,
      token: demo ? null : 'test-token',
      papers: downloaded(locale.languageCode),
      courseApi: FakeCourseApi()..onSubmit = (_) async => throw const CourseApiUnavailable('attempts'),
      overrides: [drillRandomProvider.overrideWithValue(() => Random(5))],
    );
    if (demo) {
      final tryDemo = find.text(locale.languageCode == 'bn' ? 'আগে একটু ঘুরে দেখি' : 'Look around first');
      await tester.ensureVisible(tryDemo);
      await tester.tap(tryDemo);
      await tester.pumpAndSettle();
    }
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

  Future<void> tapOption(WidgetTester tester, String letter) async {
    final option = find.bySemanticsLabel(RegExp('^Option ${RegExp.escape(letter)}(\$|\n)'));
    await reveal(tester, option);
    await tester.tap(option.first);
    await tester.pumpAndSettle();
  }

  /// The hub's "Fix mistakes" tile: a tap opens its sheet when there is something to fix; Start there starts it.
  final tile = find.byKey(const ValueKey('hub-mistakes'));

  Future<void> tapTile(WidgetTester tester) async {
    await reveal(tester, tile);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('mistakes-start')));
    await tester.pumpAndSettle();
  }

  bool showing(String id) => find.textContaining('Question $id', findRichText: true).evaluate().isNotEmpty;

  testWidgets('nothing yet: says what will appear here, with nothing to start', (tester) async {
    await open(tester);
    await reveal(tester, find.text('Fix mistakes'));
    expect(find.text('Nothing to fix. Questions you get wrong or leave blank come here.'), findsOneWidget);
    expect(tester.getSemantics(tile), isSemantics(isButton: true, isEnabled: false, hasTapAction: false));
    await tester.tap(tile, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.byType(DrillScreen, skipOffstage: false), findsNothing, reason: 'nothing to start');
  });

  testWidgets('after a mock: its wrong and blank questions (never a held or bonus one), in Bangla too', (tester) async {
    // q1 wrong, q2 blank, q3 right, q4 held, q5 bonus
    await open(tester, seed: () => handedIn({'q1': 'B', 'q3': 'C', 'q4': 'A', 'q5': 'A'}));
    await reveal(tester, find.text('2 are waiting'));
    expect(tester.getSemantics(tile), isSemantics(isButton: true, isEnabled: true, hasTapAction: true));
    await reveal(tester, tile);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(find.textContaining('Oldest first, up to 20 at a time'), findsOneWidget);
    await open(tester, locale: const Locale('bn'), seed: () => handedIn({'q1': 'B', 'q3': 'C', 'q4': 'A', 'q5': 'A'}));
    await reveal(tester, find.text('ভুল ঠিক করো'));
    expect(find.text('২টা জমে আছে'), findsOneWidget);
    expect(tester.getSemantics(tile), isSemantics(isButton: true, isEnabled: true, hasTapAction: true));
    await reveal(tester, tile);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(find.byWidgetPredicate((w) => w is BubbleField && w.semanticLabel == '২'), findsOneWidget);
    expect(find.textContaining('একবারে সর্বোচ্চ ২০টা'), findsOneWidget);
  });

  testWidgets('a session asks only the mistakes; one answered right leaves the list, one got wrong stays', (
    tester,
  ) async {
    await open(tester, seed: () => handedIn({'q1': 'B', 'q3': 'C'})); // q1 wrong, q2 blank
    await tapTile(tester);
    expect(find.text('Question 1 of 2'), findsOneWidget);
    expect(showing('q1'), isTrue, reason: 'the oldest first: q1 before q2 in the same mock');
    await tapOption(tester, 'A'); // right now
    await tapText(tester, 'Next');
    expect(showing('q2'), isTrue);
    await tapOption(tester, 'A'); // wrong again
    await tapText(tester, 'Finish');
    expect(find.text('Practice done'), findsOneWidget);
    expect(find.bySemanticsLabel('Right: 1'), findsOneWidget);
    await reveal(tester, find.text('Fix mistakes'));
    expect(find.text('Fix mistakes'), findsOneWidget, reason: 'the summary names the session');
    await tapText(tester, 'Done');
    await reveal(tester, find.text('1 is waiting'));
    // The answers were saved and closed as drill sessions (sent like any drill).
    final drills = await tester.runAsync(() => ExamStore(db).submittedDrills('DU-A-bn', demo: false));
    expect(drills!.single.mode, 'drill');
    expect(
      {
        for (final a in (await tester.runAsync(() => ExamStore(db).answers(drills.single.attemptId)))!)
          a.questionId: a.choice,
      },
      {'q1': 'A', 'q2': 'A'},
    );
  });

  testWidgets('a quick tap on both start buttons opens one drill, not two', (tester) async {
    tester.view.physicalSize = const Size(800, 2000); // tall, so both tiles show at once
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await open(tester, seed: () => handedIn({'q1': 'B', 'q3': 'C'}));
    final subject = find.byKey(const ValueKey('hub-quick'));
    await reveal(tester, subject);
    expect(subject.hitTestable(), findsOneWidget, reason: 'both buttons on screen at once');
    expect(tile.hitTestable(), findsOneWidget);
    await tester.tap(subject);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(find.byType(DrillScreen, skipOffstage: false), findsOneWidget);
  });

  testWidgets('a drill closed by a sign-out does not leave the start buttons stuck', (tester) async {
    await open(tester);
    await tapText(tester, 'Quick quiz');
    expect(find.byType(DrillScreen), findsOneWidget);
    final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
    await tester.runAsync(() => container.read(sessionProvider.notifier).signOut());
    await tester.pumpAndSettle();
    expect(find.byType(DrillScreen, skipOffstage: false), findsNothing, reason: 'the redirect removed it, no pop');
    final tryDemo = find.text('Look around first');
    await tester.ensureVisible(tryDemo);
    await tester.tap(tryDemo);
    await tester.pumpAndSettle();
    await tapText(tester, 'DU');
    await tapText(tester, 'Unit A');
    await tapText(tester, 'Bangla version');
    container.read(routerProvider).go(Routes.practice);
    await tester.pumpAndSettle();
    await tapText(tester, 'Quick quiz');
    expect(find.byType(DrillScreen), findsOneWidget, reason: 'the quick quiz starts again');
  });

  testWidgets('a later mock that answers them right empties the list', (tester) async {
    await open(
      tester,
      seed: () async {
        await handedIn({'q1': 'B'});
        await handedIn({'q1': 'A', 'q2': 'B', 'q3': 'C'}, minutes: 60, id: 'm2');
      },
    );
    await reveal(tester, find.text('Nothing to fix. Questions you get wrong or leave blank come here.'));
  });

  testWidgets("the demo counts only the demo's own attempts", (tester) async {
    await open(tester, demo: true, seed: () => handedIn({'q1': 'B', 'q3': 'C'})); // a signed-in student's mock
    await reveal(tester, find.text('Fix mistakes'));
    expect(find.text('Nothing to fix. Questions you get wrong or leave blank come here.'), findsOneWidget);
    await open(tester, demo: true, seed: () => handedIn({'q1': 'B', 'q3': 'C'}, demo: true));
    await reveal(tester, find.text('2 are waiting'));
  });

  group('text scale 2.0 on a 360×690 phone', () {
    for (final locale in const [Locale('en'), Locale('bn')]) {
      testWidgets('nothing overflows and the button can be reached (${locale.languageCode})', (tester) async {
        tester.view.physicalSize = const Size(360, 690);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await open(tester, locale: locale, textScale: 2, seed: () => handedIn({'q1': 'B'}));
        expect(tester.takeException(), isNull);
        await reveal(tester, tile);
        expect(tester.takeException(), isNull);
        expect(tile.hitTestable(), findsOneWidget);
        await tester.tap(tile);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final start = find.byKey(const ValueKey('mistakes-start'));
        await tester.ensureVisible(start);
        await tester.pumpAndSettle();
        await tester.tap(start);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(DrillScreen), findsOneWidget, reason: 'the tile can be reached and started');
      });
    }
  });
}
