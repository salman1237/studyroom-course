// F039: the result screen (FR-5.1, Exam_Engine_Spec §5).
import 'dart:ui' show AccessibilityFeatures;

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/app/router.dart';
import 'package:studyroom_course/app/routes.dart';
import 'package:studyroom_course/app/theme/tokens.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/db/exam_store.dart';
import 'package:studyroom_course/core/widgets/gradient_hero.dart';
import 'package:studyroom_course/domain/exact.dart';
import 'package:studyroom_course/features/course_home/presentation/course_home_screen.dart';
import 'package:studyroom_course/features/result/data/attempt_sync.dart';
import 'package:studyroom_course/features/result/domain/attempt_result.dart' show SubjectLine;
import 'package:studyroom_course/features/result/presentation/result_screen.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/sync_fakes.dart';
import '../../helpers/exam_fakes.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 20, 9);
  late AppDatabase db;

  ProviderContainer container(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));

  /// The app with [seed] stored on the phone, opened at [attemptId]'s result.
  Future<void> open(
    WidgetTester tester,
    Future<void> Function() seed, {
    String attemptId = 'a2',
    Locale locale = const Locale('en'),
    double textScale = 1,
    String? token = 'test-token',
    Duration? examTick,
    FakeExamClock? examClock,
    bool demo = false,
    CourseApi? courseApi,
  }) async {
    db = memoryDatabase();
    await tester.runAsync(seed);
    await pumpApp(
      tester,
      locale: locale,
      textScale: textScale,
      database: db,
      token: demo ? null : token,
      examTick: examTick,
      examClock: examClock,
      // Offline unless a test says otherwise: the test HTTP client answers every real call with 400.
      courseApi: courseApi ?? (FakeCourseApi()..onSubmit = (_) async => throw const CourseApiUnavailable('attempts')),
    );
    if (demo) {
      final tryDemo = find.text(locale.languageCode == 'bn' ? 'ডেমো চালু করুন' : 'Try the demo');
      await tester.ensureVisible(tryDemo);
      await tester.tap(tryDemo);
      await tester.pumpAndSettle();
    }
    container(tester).read(routerProvider).go(Routes.result(attemptId));
    await tester.pumpAndSettle();
  }

  Future<void> reveal(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      100,
      scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first,
    );
    await tester.pumpAndSettle();
  }

  Future<void> one({
    String id = 'a2',
    String? result,
    String source = 'local',
    bool timeUp = false,
    bool demo = false,
  }) => seedSubmittedExam(
    db,
    attemptId: id,
    startedAt: t0,
    result: result ?? resultText(),
    source: source,
    timeUp: timeUp,
    demo: demo,
  );

  group('the result', () {
    testWidgets('mark, percent, right/wrong/blank/held, time taken and subjects, with icon and words', (tester) async {
      await open(tester, () => one());
      expect(find.byType(ResultScreen), findsOneWidget);
      expect(find.text('Result'), findsOneWidget);
      expect(find.text('61.75'), findsOneWidget);
      expect(find.text('68.6%'), findsOneWidget);
      expect(find.bySemanticsLabel('Mark 61.75, 68.6%'), findsOneWidget);
      expect(find.text('90 questions counted'), findsOneWidget);
      for (final (label, count) in [
        ('Right', 66),
        ('Wrong', 17),
        ('Not answered', 7),
        ('Under review, not scored', 0),
      ]) {
        expect(find.bySemanticsLabel('$label: $count'), findsOneWidget, reason: label);
      }
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      expect(find.byIcon(Icons.cancel), findsOneWidget);
      expect(find.text('Bonus'), findsNothing); // only when a paper has bonus questions
      expect(find.bySemanticsLabel('Time taken: 43:00'), findsOneWidget); // the time tile (F095)
      expect(find.text('43:00'), findsOneWidget);
      expect(find.text('Your first attempt at this paper.'), findsOneWidget);
      // The status is on the hero, with the mark.
      expect(find.text("Not sent yet. It will be sent when you're online."), findsOneWidget);
      await reveal(tester, find.text('Chemistry'));
      expect(find.text('Physics'), findsOneWidget);
      // A subject's row is heard as one line (F095): its name, mark and counts; the counts are written under its bar.
      expect(find.bySemanticsLabel('Physics, Mark 11.50 · 12 right, 2 wrong, 1 not answered'), findsOneWidget);
      expect(find.text('12 right, 2 wrong, 1 not answered'), findsOneWidget);
      expect(find.text("Time's up. Your answers were submitted."), findsNothing);
    });

    testWidgets('in Bangla: Bangla digits and subject names', (tester) async {
      await open(tester, () => one(), locale: const Locale('bn'));
      expect(find.text('ফলাফল'), findsOneWidget);
      expect(find.text('৯০টি প্রশ্ন গণনা করা হয়েছে'), findsOneWidget); // the count too, not "90টি"
      expect(find.text('৬১.৭৫'), findsOneWidget);
      expect(find.text('৬৮.৬%'), findsOneWidget);
      expect(find.bySemanticsLabel('সময় লেগেছে: ৪৩:০০'), findsOneWidget);
      expect(find.bySemanticsLabel('সঠিক: ৬৬'), findsOneWidget);
      await reveal(tester, find.text('রসায়ন'));
      expect(find.text('পদার্থবিজ্ঞান'), findsOneWidget);
      expect(
        find.bySemanticsLabel('পদার্থবিজ্ঞান, নম্বর ১১.৫০ · ১২টি সঠিক, ২টি ভুল, ১টির উত্তর দেওয়া হয়নি'),
        findsOneWidget,
      );
      expect(find.text('১২টি সঠিক, ২টি ভুল, ১টির উত্তর দেওয়া হয়নি'), findsOneWidget);
    });

    for (final (locale, mark) in const [(Locale('en'), '\u22120.75'), (Locale('bn'), '\u2212০.৭৫')]) {
      testWidgets('a negative mark has a real minus sign, as the negative marking line has (${locale.languageCode})', (
        tester,
      ) async {
        await open(
          tester,
          () => one(
            result: resultText(mark: '-0.75', percent: '0.0'),
          ),
          locale: locale,
        );
        expect(find.text(mark), findsOneWidget);
        expect(find.textContaining('-0'), findsNothing);
      });
    }

    testWidgets('bonus questions are counted when the paper has them', (tester) async {
      await open(tester, () => one(result: resultText(bonus: 1, held: 2)));
      expect(find.bySemanticsLabel('Bonus: 1'), findsOneWidget);
      expect(find.bySemanticsLabel('Under review, not scored: 2'), findsOneWidget);
    });

    testWidgets('handed in by the timer: it says so', (tester) async {
      await open(tester, () => one(timeUp: true));
      expect(find.text("Time's up. Your answers were submitted."), findsOneWidget);
    });
  });

  group('comparison with the last attempt of the same paper', () {
    testWidgets('the last earlier one, and the change', (tester) async {
      await open(tester, () async {
        await seedSubmittedExam(
          db,
          attemptId: 'a0',
          startedAt: t0.subtract(const Duration(days: 2)),
          result: resultText(mark: '50.00', percent: '55.6'),
        );
        await seedSubmittedExam(
          db,
          attemptId: 'a1',
          startedAt: t0.subtract(const Duration(days: 1)),
          result: resultText(mark: '58.00', percent: '64.4'),
        );
        // another paper, and a later attempt: neither is "last time"
        await seedSubmittedExam(
          db,
          attemptId: 'x',
          noteCode: 'DU_A_2024-25',
          startedAt: t0.subtract(const Duration(hours: 5)),
          result: resultText(mark: '10.00', percent: '11.1'),
        );
        await one();
        await seedSubmittedExam(
          db,
          attemptId: 'a3',
          startedAt: t0.add(const Duration(days: 1)),
          result: resultText(mark: '80.00', percent: '88.9'),
        );
      });
      expect(find.text('Last time: 58.00 (64.4%)'), findsOneWidget);
      expect(find.text('Change since last time: +3.75'), findsOneWidget);
      expect(find.textContaining('Updated paper'), findsNothing);
    });

    testWidgets('a lower mark, on a corrected release: "Updated paper"', (tester) async {
      await open(tester, () async {
        await seedSubmittedExam(
          db,
          attemptId: 'a1',
          release: 'v0-old',
          startedAt: t0.subtract(const Duration(days: 1)),
          result: resultText(mark: '63.00', percent: '70.0'),
        );
        await one();
      });
      expect(find.text('Change since last time: \u22121.25'), findsOneWidget);
      expect(find.text('Updated paper: corrected since your last attempt'), findsOneWidget);
      // The arrow says what the words say: down.
      expect(find.byIcon(Icons.trending_down), findsOneWidget);
      expect(find.byIcon(Icons.trending_up), findsNothing);
    });

    testWidgets('an earlier attempt without a result is skipped', (tester) async {
      await open(tester, () async {
        await seedSubmittedExam(db, attemptId: 'a1', startedAt: t0.subtract(const Duration(days: 1)));
        await one();
      });
      expect(find.text('Your first attempt at this paper.'), findsOneWidget);
    });
  });

  group('the server result', () {
    testWidgets('replaces the phone\'s while the screen is open, shown as it is', (tester) async {
      await open(tester, () => one());
      expect(find.text('61.75'), findsOneWidget);
      await tester.runAsync(() => ExamStore(db).storeServerResult('a2', resultText(mark: '61.50', percent: '68.3')));
      container(tester).read(syncRevisionProvider.notifier).bump();
      await tester.pumpAndSettle();
      expect(find.text('61.50'), findsOneWidget);
      expect(find.text('61.75'), findsNothing);
      await reveal(tester, find.text('Checked by the server.'));
    });

    testWidgets('handed in ungraded: the mark comes when the server has checked it', (tester) async {
      await open(tester, () => seedSubmittedExam(db, attemptId: 'a2', startedAt: t0));
      expect(
        find.text('Your answers are saved. Your mark will appear once the server has checked them.'),
        findsOneWidget,
      );
      expect(find.text('Mark'), findsNothing);
    });

    for (final (code, line) in const [
      ('unavailable', "Not sent yet. It will be sent when you're online."),
      (
        'unauthorized',
        "Not sent yet: the server didn't accept your sign-in. It will be tried again the next time you open the app.",
      ),
      ('http_422', "Not sent yet: the server didn't accept it. It will be tried again later."),
      ('conflict', "Not sent yet: the server didn't accept it. It will be tried again later."),
      ('bad_response', "Not sent yet: the server didn't accept it. It will be tried again later."),
    ]) {
      testWidgets('waiting after "$code": the line says why, not just "when you\'re online"', (tester) async {
        await open(tester, () async {
          await one();
          // not due while the test runs (the app's own sync would try it and replace the reason)
          await ExamStore(db)
              .retryLater('a2', tries: 1, next: DateTime.now().add(const Duration(hours: 1)), code: code);
        });
        await reveal(tester, find.text(line));
        expect(find.text('Checked by the server.'), findsNothing);
      });
    }

    testWidgets('a demo attempt: kept on this phone only', (tester) async {
      await open(tester, () => seedSubmittedExam(db, attemptId: 'a2', startedAt: t0, demo: true, result: resultText()));
      await reveal(tester, find.text('Demo: kept on this phone only.'));
    });

    testWidgets("a demo attempt the phone couldn't mark says so", (tester) async {
      await open(tester, () => seedSubmittedExam(db, attemptId: 'a2', startedAt: t0, demo: true));
      expect(find.text("This paper couldn't be marked on this phone."), findsOneWidget);
    });
  });

  group('states and ways out', () {
    testWidgets('no such attempt on the phone: said, with a way home and no retry', (tester) async {
      await open(tester, () async {}, attemptId: 'missing');
      expect(find.text("This result isn't on this phone."), findsOneWidget);
      expect(find.text('Try again'), findsNothing);
      await tester.tap(find.text('Back to Course home'));
      await tester.pumpAndSettle();
      expect(find.byType(CourseHomeScreen), findsOneWidget);
    });

    testWidgets('a running exam has no result yet', (tester) async {
      await open(
        tester,
        () => seedRunningExam(
          db,
          attemptId: 'a2',
          noteCode: 'DU_A_2025-26',
          endAt: DateTime.now().add(const Duration(hours: 1)),
        ),
        examTick: const Duration(days: 1), // no ticks: the screen settles
        examClock: FakeExamClock(DateTime.now()),
      );
      expect(find.text("This result isn't on this phone."), findsOneWidget);
    });

    testWidgets('back and close go home', (tester) async {
      await open(tester, () => one());
      await tester.tap(find.byTooltip('Back to Course home'));
      await tester.pumpAndSettle();
      expect(find.byType(CourseHomeScreen), findsOneWidget);
      container(tester).read(routerProvider).go(Routes.result('a2'));
      await tester.pumpAndSettle();
      final handled = await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(handled, isTrue);
      expect(find.byType(CourseHomeScreen), findsOneWidget);
    });

    for (final locale in const [Locale('en'), Locale('bn')]) {
      testWidgets('text scale 2.0 on 360×690 (${locale.languageCode}): nothing overflows, the way home is reachable', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(360, 690);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await open(
          tester,
          () => one(timeUp: true, result: resultText(bonus: 1, held: 2), demo: true),
          locale: locale,
          textScale: 2,
          demo: true,
        );
        expect(tester.takeException(), isNull);
        // The title is whole, not cut beside the close button and the Demo badge (on the phone "আপনার ফলাফল" was).
        final title = find.text(locale.languageCode == 'bn' ? 'ফলাফল' : 'Result');
        expect(title, findsOneWidget);
        expect(find.descendant(of: find.byType(AppBar), matching: title), findsNothing);
        expect(tester.renderObject<RenderParagraph>(title).didExceedMaxLines, isFalse);
        expect(find.text(locale.languageCode == 'bn' ? 'ডেমো' : 'Demo'), findsOneWidget);
        // Beside "Review answers", the way home is the secondary pill.
        final home = find.widgetWithText(
          OutlinedButton,
          locale.languageCode == 'bn' ? 'কোর্স হোমে ফিরুন' : 'Back to Course home',
        );
        await reveal(tester, home);
        expect(tester.takeException(), isNull);
        await tester.tap(home);
        await tester.pumpAndSettle();
        expect(find.byType(CourseHomeScreen), findsOneWidget);
      });
    }
  });

  group('the new look (F069)', () {
    test('a counting mark is the reported mark scaled exactly, at its places, and the mark itself at the end', () {
      expect(countingMark('61.75', 0), '0.00');
      expect(countingMark('61.75', 0.5), '30.88'); // 30.875, half up
      expect(countingMark('61.75', 0.999), '61.69');
      expect(countingMark('61.75', 1), '61.75');
      expect(countingMark('-1.25', 0.5), '-0.63');
      expect(countingMark('-0.25', 0.001), '0.00'); // rounds to zero: no sign
      expect(countingMark('58', 0.5), '29');
      expect(countingMark('not a mark', 0.5), 'not a mark');
    });

    test("a subject's bar is its right answers among those counted", () {
      expect(subjectFill(const SubjectLine(mark: '11.50', right: 12, wrong: 2, blank: 1)), 0.8);
      expect(subjectFill(const SubjectLine(mark: '0.00', right: 0, wrong: 0, blank: 0)), 0);
    });

    Future<void> pumpMark(WidgetTester tester, String mark) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: CountingMark(mark: mark)),
      ),
    );

    testWidgets('the mark counts up from zero once, then stands as reported', (tester) async {
      await pumpMark(tester, '61.75');
      expect(find.text('0.00'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 150));
      final midway = Exact.tryParse(tester.widget<Text>(find.byType(Text)).data)!;
      expect(midway > Exact.zero && midway < Exact.tryParse('61.75')!, isTrue, reason: '$midway');
      await tester.pumpAndSettle();
      expect(find.text('61.75'), findsOneWidget);
      // The server's mark arriving: in place at once, no counting again.
      await pumpMark(tester, '61.50');
      expect(find.text('61.50'), findsOneWidget);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('a negative mark counts down with a real minus sign', (tester) async {
      await pumpMark(tester, '-3.25');
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.widget<Text>(find.byType(Text)).data, startsWith('\u2212'));
      await tester.pumpAndSettle();
      expect(find.text('\u22123.25'), findsOneWidget);
    });

    testWidgets('Reduce Motion: the mark is there at once, and the bars are full at once', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = _ReducedMotion();
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await pumpMark(tester, '61.75');
      expect(find.text('61.75'), findsOneWidget);
      expect(tester.hasRunningAnimations, isFalse);
      await open(tester, () => one());
      await reveal(tester, find.byKey(const ValueKey('subject-bar-physics')));
      final bar = tester.widget<TweenAnimationBuilder<double>>(find.byKey(const ValueKey('subject-bar-physics')));
      expect(bar.duration, Duration.zero);
    });

    testWidgets('the mark is said whole while it counts', (tester) async {
      db = memoryDatabase();
      await tester.runAsync(() => one());
      await pumpApp(
        tester,
        database: db,
        courseApi: FakeCourseApi()..onSubmit = (_) async => throw const CourseApiUnavailable('attempts'),
      );
      container(tester).read(routerProvider).go(Routes.result('a2'));
      for (var i = 0; i < 20 && find.byType(CountingMark).evaluate().isEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
        await tester.pump();
      }
      expect(find.byType(CountingMark), findsOneWidget);
      // Past the page's first frame, still counting: TalkBack reads the node the counting digits belong to, the
      // whole mark, never a step on the way.
      await tester.pump(const Duration(milliseconds: 50));
      final digits = find.descendant(of: find.byType(CountingMark), matching: find.byType(Text));
      expect(tester.widget<Text>(digits).data, isNot('61.75'));
      expect(tester.getSemantics(find.byType(CountingMark)).label, 'Mark 61.75, 68.6%');
      await tester.pumpAndSettle();
      expect(find.text('61.75'), findsOneWidget);
    });

    testWidgets("the server's mark arriving while the result is read again: no spinner, no counting again", (
      tester,
    ) async {
      db = memoryDatabase();
      final store = _SlowResults(db);
      await tester.runAsync(() => one());
      await pumpApp(
        tester,
        database: db,
        examStore: store,
        courseApi: FakeCourseApi()..onSubmit = (_) async => throw const CourseApiUnavailable('attempts'),
      );
      container(tester).read(routerProvider).go(Routes.result('a2'));
      await tester.pumpAndSettle();
      expect(find.text('61.75'), findsOneWidget);
      final mark = tester.state(find.byType(CountingMark));
      await tester.runAsync(() => store.storeServerResult('a2', resultText(mark: '61.50', percent: '68.3')));
      store.slow = true; // the phone's database answering more slowly than a frame
      container(tester).read(syncRevisionProvider.notifier).bump();
      final shown = <String?>[];
      for (var frame = 0; frame < 12; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(find.byType(CircularProgressIndicator), findsNothing, reason: 'frame $frame');
        shown.add(
          tester.widget<Text>(find.descendant(of: find.byType(CountingMark), matching: find.byType(Text))).data,
        );
      }
      await tester.pumpAndSettle();
      expect(shown.toSet().difference({'61.75', '61.50'}), isEmpty, reason: '$shown');
      expect(find.text('61.50'), findsOneWidget);
      expect(tester.state(find.byType(CountingMark)), same(mark));
    });

    testWidgets('the by-subject bars fill to each subject\'s share of right answers', (tester) async {
      await open(tester, () => one());
      double fill(String subject) => tester
          .widget<FractionallySizedBox>(
            find.descendant(
              of: find.byKey(ValueKey('subject-bar-$subject')),
              matching: find.byType(FractionallySizedBox),
            ),
          )
          .widthFactor!;
      await reveal(tester, find.byKey(const ValueKey('subject-bar-chemistry')));
      expect(fill('physics'), closeTo(12 / 15, 1e-9));
      expect(fill('chemistry'), closeTo(10 / 15, 1e-9));
      final bar = tester.widget<TweenAnimationBuilder<double>>(find.byKey(const ValueKey('subject-bar-physics')));
      expect(bar.duration, AppDurations.fill);
      expect(bar.tween.begin, 0);
    });

    for (final brightness in Brightness.values) {
      testWidgets('the hero is white words on the gradient, the status a white pill (${brightness.name})', (
        tester,
      ) async {
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        await open(tester, () => one(source: 'server'));
        expect(
          find.descendant(of: find.byType(GradientHero), matching: find.text('Checked by the server.')),
          findsOneWidget,
        );
        expectWhiteOnHero(tester, whiteBoxes: find.byKey(const ValueKey('result-status-pill')));
        final status = tester.renderObject<RenderParagraph>(find.text('Checked by the server.'));
        expect(status.text.style?.color, AnswerColors.light.correct); // the pill is white in dark mode too
      });
    }

    testWidgets('the counts are tiles on one card, the rows kept even (F095); one to a row at text scale 2.0', (
      tester,
    ) async {
      await open(tester, () => one());
      Rect tile(String label) => tester.getRect(find.bySemanticsLabel(label));
      // Five tiles fit four to a row on this 800 dp screen: two even rows of three and two, not four and one.
      expect(tile('Right: 66').top, tile('Wrong: 17').top);
      expect(tile('Not answered: 7').top, tile('Right: 66').top);
      expect(tile('Under review, not scored: 0').top, greaterThan(tile('Right: 66').bottom));
      expect(tile('Time taken: 43:00').top, tile('Under review, not scored: 0').top);
      await tester.pumpWidget(const SizedBox());
      tester.view.physicalSize = const Size(360, 690);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await open(tester, () => one(), textScale: 2);
      await reveal(tester, find.bySemanticsLabel('Wrong: 17'));
      expect(tile('Wrong: 17').top, greaterThan(tile('Right: 66').bottom - 1));
      expect(tile('Wrong: 17').left, tile('Right: 66').left);
    });
  });

  test('the arrow beside the change follows its sign', () {
    expect(changeIcon('61.75', '58.00'), Icons.trending_up);
    expect(changeIcon('61.75', '63.00'), Icons.trending_down);
    expect(changeIcon('58.00', '58'), Icons.trending_flat);
    expect(changeIcon('-1.00', '-2.50'), Icons.trending_up);
  });

  test('the change since last time: at the mark\'s places, with its sign', () {
    expect(markChange('61.75', '58.00'), '+3.75');
    expect(markChange('61.75', '63.00'), '\u22121.25');
    expect(markChange('58.00', '58'), '0.00');
  });
}

class _ReducedMotion implements AccessibilityFeatures {
  @override
  bool get disableAnimations => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => false;
}

/// The exam store, with results read more slowly once [slow] is set (as a phone's database can be).
class _SlowResults extends ExamStore {
  _SlowResults(super.db);

  bool slow = false;

  @override
  Future<StoredResult?> result(String attemptId) async {
    if (slow) await Future<void>.delayed(const Duration(milliseconds: 80));
    return super.result(attemptId);
  }
}
