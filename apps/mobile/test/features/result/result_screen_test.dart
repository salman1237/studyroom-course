// F039: the result screen (FR-5.1, Exam_Engine_Spec §5).
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/app/router.dart';
import 'package:studyroom_course/app/routes.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/db/exam_store.dart';
import 'package:studyroom_course/features/course_home/presentation/course_home_screen.dart';
import 'package:studyroom_course/features/result/data/attempt_sync.dart';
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
      expect(find.text('Time taken: 43:00'), findsOneWidget);
      expect(find.text('Your first attempt at this paper.'), findsOneWidget);
      await reveal(tester, find.text('Chemistry'));
      expect(find.text('Physics'), findsOneWidget);
      expect(find.text('Mark 11.50 · 12 right, 2 wrong, 1 not answered'), findsOneWidget);
      await reveal(tester, find.text("Not sent yet. It will be sent when you're online."));
      expect(find.text("Time's up. Your answers were submitted."), findsNothing);
    });

    testWidgets('in Bangla: Bangla digits and subject names', (tester) async {
      await open(tester, () => one(), locale: const Locale('bn'));
      expect(find.text('ফলাফল'), findsOneWidget);
      expect(find.text('৯০টি প্রশ্ন গণনা করা হয়েছে'), findsOneWidget); // the count too, not "90টি"
      expect(find.text('৬১.৭৫'), findsOneWidget);
      expect(find.text('৬৮.৬%'), findsOneWidget);
      expect(find.text('সময় লেগেছে: ৪৩:০০'), findsOneWidget);
      expect(find.bySemanticsLabel('সঠিক: ৬৬'), findsOneWidget);
      await reveal(tester, find.text('রসায়ন'));
      expect(find.text('পদার্থবিজ্ঞান'), findsOneWidget);
      expect(find.text('নম্বর ১১.৫০ · ১২টি সঠিক, ২টি ভুল, ১টির উত্তর দেওয়া হয়নি'), findsOneWidget);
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
        final home = find.widgetWithText(
          FilledButton,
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

  test('the change since last time: at the mark\'s places, with its sign', () {
    expect(markChange('61.75', '58.00'), '+3.75');
    expect(markChange('61.75', '63.00'), '\u22121.25');
    expect(markChange('58.00', '58'), '0.00');
  });
}
