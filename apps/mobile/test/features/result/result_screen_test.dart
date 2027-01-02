// F039: the result screen (FR-5.1, Exam_Engine_Spec §5).
import 'dart:convert';

import 'dart:ui' show AccessibilityFeatures;

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/core/bubbles/bubble_field.dart';
import 'package:studyroom_course/core/widgets/fill_bar.dart';
import 'package:studyroom_course/app/theme/sheet.dart';
import 'package:studyroom_course/app/router.dart';
import 'package:studyroom_course/app/routes.dart';
import 'package:studyroom_course/app/theme/icons.dart';
import 'package:studyroom_course/app/theme/tokens.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/db/exam_store.dart';
import 'package:studyroom_course/core/widgets/sheet_hero.dart';
import 'package:studyroom_course/features/course_home/presentation/course_home_screen.dart';
import 'package:studyroom_course/features/result/data/attempt_sync.dart';
import 'package:studyroom_course/features/result/domain/attempt_result.dart' show SubjectLine;
import 'package:studyroom_course/features/result/presentation/result_screen.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/exam_fakes.dart';
import '../../helpers/sync_fakes.dart';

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
      final tryDemo = find.text(locale.languageCode == 'bn' ? 'আগে একটু ঘুরে দেখি' : 'Look around first');
      await tester.ensureVisible(tryDemo);
      await tester.tap(tryDemo);
      await tester.pumpAndSettle();
    }
    container(tester).read(routerProvider).go(Routes.result(attemptId));
    await tester.pumpAndSettle();
  }

  /// The mark written in bubbles on the sheet, and what TalkBack says for it.
  void expectMark(WidgetTester tester, String mark, String said) {
    final field = find.byKey(const ValueKey('result-mark'));
    expect(tester.widget<BubbleField>(field).rows, writeBubbles(mark, width: 20));
    expect(find.bySemanticsLabel(said), findsOneWidget);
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
      expectMark(tester, '61.75', 'Mark 61.75, 68.6%');
      expect(find.text('You got 68.6%'), findsOneWidget);
      expect(find.text(practiceNoteEn), findsOneWidget); // D-095
      expect(find.text('61.75 out of 90 · took 43:00'), findsOneWidget);
      for (final (label, count) in [('Right', 66), ('Wrong', 17), ('Blank', 7)]) {
        expect(find.bySemanticsLabel('$count, $label'), findsOneWidget, reason: label);
      }
      // only when a paper has any
      expect(find.text('Bonus'), findsNothing);
      expect(find.text('Not scored'), findsNothing);
      expect(find.text('Your first attempt at this paper.'), findsOneWidget);
      expect(find.text("Not sent yet. It will be sent when you're online."), findsOneWidget);
      await reveal(tester, find.text('Chemistry'));
      expect(find.text('Physics'), findsOneWidget);
      // A subject's row is heard as one line (F095): its name, mark and counts; the counts are written under its bar.
      expect(find.bySemanticsLabel('Physics, Mark 11.50: 12 right, 2 wrong, 1 blank'), findsOneWidget);
      expect(find.text('12 right, 2 wrong, 1 blank'), findsOneWidget);
      expect(find.text("Time is up. Your answers were handed in."), findsNothing);
    });

    for (final (locale, words) in [
      (const Locale('en'), '71.25 out of 93.75'),
      (const Locale('bn'), '৯৩.৭৫ নম্বরে ৭১.২৫'),
    ]) {
      testWidgets("a paper's own mark per right answer: out of its full marks (${locale.languageCode}, F115)", (
        tester,
      ) async {
        final result = resultText(
          mark: '71.25',
          percent: '76.0',
          scored: 75,
          right: 60,
          wrong: 15,
          blank: 0,
          fullMarks: '93.75', //
        );
        await open(tester, () => one(result: result), locale: locale);
        expect(find.textContaining(words), findsOneWidget);
      });
    }

    testWidgets('the XP it earned once the server has counted it (F130); none is not said', (tester) async {
      String counted(int? xp) => jsonEncode({...jsonDecode(resultText()) as Map, 'xp': xp});
      await open(tester, () => one(result: counted(54), source: 'server'));
      expect(find.text('+54 XP'), findsOneWidget);
      for (final xp in [0, null]) {
        await tester.pumpWidget(const SizedBox());
        await open(tester, () => one(result: counted(xp), source: 'server'));
        expect(find.byKey(const ValueKey('result-xp')), findsNothing);
      }
    });

    testWidgets('in Bangla: Bangla digits and subject names', (tester) async {
      await open(tester, () => one(), locale: const Locale('bn'));
      expect(find.text('ফলাফল'), findsOneWidget);
      expectMark(tester, '৬১.৭৫', 'নম্বর ৬১.৭৫, ৬৮.৬%');
      expect(find.text('৬৮.৬% পেয়েছো'), findsOneWidget);
      expect(find.text('৯০ নম্বরে ৬১.৭৫ · সময় লেগেছে ৪৩:০০'), findsOneWidget);
      expect(find.bySemanticsLabel('৬৬, সঠিক'), findsOneWidget);
      await reveal(tester, find.text('রসায়ন'));
      expect(find.text('পদার্থবিজ্ঞান'), findsOneWidget);
      expect(find.bySemanticsLabel('পদার্থবিজ্ঞান, নম্বর ১১.৫০: ১২টা সঠিক, ২টা ভুল, ১টা খালি'), findsOneWidget);
      expect(find.text('১২টা সঠিক, ২টা ভুল, ১টা খালি'), findsOneWidget);
    });

    for (final (locale, mark, said) in const [
      (Locale('en'), '\u22120.75', 'Mark \u22120.75, 0.0%'),
      (Locale('bn'), '\u2212০.৭৫', 'নম্বর \u2212০.৭৫, ০.০%'),
    ]) {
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
        expectMark(tester, mark, said);
        expect(find.textContaining(mark), findsOneWidget); // and in words under it
        expect(find.textContaining('-0'), findsNothing);
      });
    }

    testWidgets('bonus questions are counted when the paper has them', (tester) async {
      await open(tester, () => one(result: resultText(bonus: 1, held: 2)));
      expect(find.bySemanticsLabel('1, Bonus'), findsOneWidget);
      expect(find.bySemanticsLabel('2, Not scored'), findsOneWidget);
    });

    testWidgets('handed in by the timer: it says so', (tester) async {
      await open(tester, () => one(timeUp: true));
      expect(find.text("Time is up. Your answers were handed in."), findsOneWidget);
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
      expect(find.byIcon(AppIcons.trendDown), findsOneWidget);
      expect(find.byIcon(AppIcons.trendUp), findsNothing);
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
      expectMark(tester, '61.75', 'Mark 61.75, 68.6%');
      await tester.runAsync(() => ExamStore(db).storeServerResult('a2', resultText(mark: '61.50', percent: '68.3')));
      container(tester).read(syncRevisionProvider.notifier).bump();
      await tester.pumpAndSettle();
      expectMark(tester, '61.50', 'Mark 61.50, 68.3%');
      expect(find.textContaining('61.75'), findsNothing);
      await reveal(tester, find.text('Checked by the server.'));
    });

    testWidgets('handed in ungraded: the mark comes when the server has checked it', (tester) async {
      await open(tester, () => seedSubmittedExam(db, attemptId: 'a2', startedAt: t0));
      expect(find.text('Once the server has marked them, your result and the answers appear here.'), findsOneWidget);
      expect(find.text('Your answers are safe'), findsOneWidget);
      expect(find.byKey(const ValueKey('result-mark')), findsNothing);
      expect(find.textContaining('out of'), findsNothing);
    });

    for (final (code, line) in const [
      ('unavailable', "Not sent yet. It will be sent when you're online."),
      (
        'unauthorized',
        "Not sent yet: the server didn't accept your sign-in. It is tried again the next time you open the app.",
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
      await tester.tap(find.text('Go to Home'));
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
      await tester.tap(find.byTooltip('Go to Home'));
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
        // The title is whole, not cut beside the close button and the Demo badge.
        final bn = locale.languageCode == 'bn';
        final title = find.text(bn ? 'ফলাফল' : 'Result');
        expect(title, findsOneWidget);
        expect(tester.renderObject<RenderParagraph>(title).didExceedMaxLines, isFalse);
        expect(find.text(bn ? 'ডেমো' : 'Demo'), findsOneWidget);
        expect(find.text(bn ? 'ভুলগুলো দেখো' : 'See what went wrong').hitTestable(), findsOneWidget);
        final down = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first;
        for (var i = 0; i < 20; i++) {
          await tester.drag(down, const Offset(0, -300));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
        await tester.drag(down, const Offset(0, 20000));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip(bn ? 'হোমে যাও' : 'Go to Home'));
        await tester.pumpAndSettle();
        expect(find.byType(CourseHomeScreen), findsOneWidget);
      });
    }
  });

  group('the look (F109)', () {
    test("a subject's bar is its right answers among those counted", () {
      expect(subjectFill(const SubjectLine(mark: '11.50', right: 12, wrong: 2, blank: 1)), 0.8);
      expect(subjectFill(const SubjectLine(mark: '0.00', right: 0, wrong: 0, blank: 0)), 0);
    });

    double progress(WidgetTester tester) =>
        (tester
                    .widget<CustomPaint>(
                      find.descendant(
                        of: find.byKey(const ValueKey('result-mark')),
                        matching: find.byType(CustomPaint),
                      ),
                    )
                    .painter!
                as BubblePainter)
            .progress;

    Future<void> openFast(WidgetTester tester) async {
      db = memoryDatabase();
      await tester.runAsync(() => one());
      await pumpApp(
        tester,
        database: db,
        courseApi: FakeCourseApi()..onSubmit = (_) async => throw const CourseApiUnavailable('attempts'),
      );
      container(tester).read(routerProvider).go(Routes.result('a2'));
      for (var i = 0; i < 20 && find.byKey(const ValueKey('result-mark')).evaluate().isEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
        await tester.pump();
      }
    }

    testWidgets('the mark fills in once, and is the reported mark, said whole, all the while', (tester) async {
      await openFast(tester);
      await tester.pump(const Duration(milliseconds: 50));
      expect(progress(tester), lessThan(1));
      expectMark(tester, '61.75', 'Mark 61.75, 68.6%'); // never another number on the way
      await tester.pumpAndSettle();
      expect(progress(tester), 1);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('Reduce Motion: the mark is there at once, and the bars are full at once', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = _ReducedMotion();
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await openFast(tester);
      expect(progress(tester), 1);
      await tester.pumpAndSettle();
      await reveal(tester, find.byKey(const ValueKey('subject-bar-physics')));
      final bar = tester.widget<TweenAnimationBuilder<double>>(find.byKey(const ValueKey('subject-bar-physics')));
      expect(bar.duration, Duration.zero);
    });

    testWidgets("the server's mark arriving while the result is read again: no spinner, no flicker", (tester) async {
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
      expectMark(tester, '61.75', 'Mark 61.75, 68.6%');
      await tester.runAsync(() => store.storeServerResult('a2', resultText(mark: '61.50', percent: '68.3')));
      store.slow = true; // the phone's database answering more slowly than a frame
      container(tester).read(syncRevisionProvider.notifier).bump();
      final shown = <String?>[];
      for (var frame = 0; frame < 12; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(find.byType(CircularProgressIndicator), findsNothing, reason: 'frame $frame');
        shown.add(tester.widget<Text>(find.textContaining('out of')).data);
      }
      await tester.pumpAndSettle();
      expect(
        shown.toSet().difference({'61.75 out of 90 · took 43:00', '61.50 out of 90 · took 43:00'}),
        isEmpty,
        reason: '$shown',
      );
      expectMark(tester, '61.50', 'Mark 61.50, 68.3%');
    });

    testWidgets('the by-subject bars fill to each subject\'s share of right answers', (tester) async {
      await open(tester, () => one());
      double fill(String subject) => tester
          .widget<FillBarTrack>(
            find.descendant(of: find.byKey(ValueKey('subject-bar-$subject')), matching: find.byType(FillBarTrack)),
          )
          .value;
      await reveal(tester, find.byKey(const ValueKey('subject-bar-chemistry')));
      expect(fill('physics'), closeTo(12 / 15, 1e-9));
      expect(fill('chemistry'), closeTo(10 / 15, 1e-9));
      final bar = tester.widget<TweenAnimationBuilder<double>>(find.byKey(const ValueKey('subject-bar-physics')));
      expect(bar.duration, AppDurations.fill);
      expect(bar.tween.begin, 0);
    });

    for (final brightness in Brightness.values) {
      testWidgets("the mark on the student's sheet, every word in its ink (${brightness.name})", (tester) async {
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        await open(tester, () => one(source: 'server'));
        final ink = SheetColors.of(brightness, SheetColor.pencil).onHero;
        final hero = find.byType(SheetHero).first;
        expect(find.descendant(of: hero, matching: find.text('You got 68.6%')), findsOneWidget);
        for (final word in tester.renderObjectList<RenderParagraph>(
          find.descendant(of: hero, matching: find.byWidgetPredicate((w) => w is RichText && !_isIcon(w))),
        )) {
          expect(word.text.style?.color, ink, reason: word.text.toPlainText());
        }
        expect(find.text('Checked by the server.'), findsOneWidget);
      });
    }

    testWidgets('the counts side by side; two across at text scale 2.0 when there are more than two', (tester) async {
      await open(tester, () => one());
      Rect figure(String label) => tester.getRect(find.bySemanticsLabel(label));
      expect(figure('17, Wrong').top, figure('66, Right').top);
      expect(figure('7, Blank').top, figure('66, Right').top);
      await tester.pumpWidget(const SizedBox());
      tester.view.physicalSize = const Size(360, 690);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await open(tester, () => one(), textScale: 2);
      await reveal(tester, find.bySemanticsLabel('7, Blank'));
      expect(figure('17, Wrong').top, figure('66, Right').top);
      expect(figure('7, Blank').top, greaterThan(figure('66, Right').bottom - 1));
    });
  });

  test('the arrow beside the change follows its sign', () {
    expect(changeIcon('61.75', '58.00'), AppIcons.trendUp);
    expect(changeIcon('61.75', '63.00'), AppIcons.trendDown);
    expect(changeIcon('58.00', '58'), AppIcons.trendFlat);
    expect(changeIcon('-1.00', '-2.50'), AppIcons.trendUp);
  });

  test('the change since last time: at the mark\'s places, with its sign', () {
    expect(markChange('61.75', '58.00'), '+3.75');
    expect(markChange('61.75', '63.00'), '\u22121.25');
    expect(markChange('58.00', '58'), '0.00');
  });
}

/// An icon is drawn as text too, in its own colour.
bool _isIcon(RichText text) => text.text.style?.fontFamily?.contains('Lucide') ?? false;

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
