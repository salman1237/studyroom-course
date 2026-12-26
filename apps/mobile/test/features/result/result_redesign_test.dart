// F095: the result in Redesign 2.0 (D-078): the mark in a ring on the gradient, the counts and the time on one card,
// subject bars, confetti only for a new personal best, Reduce Motion showing the end state.
import 'dart:ui' show AccessibilityFeatures;

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/router.dart';
import 'package:studyroom_course/app/routes.dart';
import 'package:studyroom_course/app/theme/tokens.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/widgets/app_card.dart';
import 'package:studyroom_course/features/result/presentation/result_screen.dart';
import 'package:studyroom_course/features/review/presentation/review_screen.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/exam_fakes.dart';
import '../../helpers/sync_fakes.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 20, 9);
  late AppDatabase db;

  Future<void> open(
    WidgetTester tester,
    Future<void> Function() seed, {
    Locale locale = const Locale('en'),
    double textScale = 1,
    bool demo = false,
    bool settle = true,
  }) async {
    db = memoryDatabase();
    await tester.runAsync(seed);
    await pumpApp(
      tester,
      locale: locale,
      textScale: textScale,
      database: db,
      token: demo ? null : 'test-token',
      courseApi: FakeCourseApi()..onSubmit = (_) async => throw const CourseApiUnavailable('attempts'),
    );
    if (demo) {
      final tryDemo = find.text(locale.languageCode == 'bn' ? 'ডেমো চালু করুন' : 'Try the demo');
      await tester.ensureVisible(tryDemo);
      await tester.tap(tryDemo);
      await tester.pumpAndSettle();
    }
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).read(routerProvider).go(Routes.result('a2'));
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump(); // the result read from the phone's store
    }
  }

  Future<void> reveal(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      100,
      scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first,
    );
    await tester.pumpAndSettle();
  }

  /// Earlier attempts of the same paper with [marks], then this one (a2: 61.75), then a later one with 80.
  Future<void> Function() history(List<String> marks, {String now = '61.75', bool demo = false}) => () async {
    for (final (i, mark) in marks.indexed) {
      await seedSubmittedExam(
        db,
        attemptId: 'a0$i',
        startedAt: t0.subtract(Duration(days: marks.length - i)),
        result: resultText(mark: mark, percent: '50.0'),
        demo: demo,
      );
    }
    // Another paper's higher mark: not this paper's best.
    await seedSubmittedExam(
      db,
      attemptId: 'x',
      noteCode: 'DU_A_2024-25',
      startedAt: t0.subtract(const Duration(hours: 5)),
      result: resultText(mark: '89.00', percent: '98.9'),
      demo: demo,
    );
    await seedSubmittedExam(
      db,
      attemptId: 'a2',
      startedAt: t0,
      result: resultText(mark: now),
      demo: demo,
    );
    // A later attempt (higher) is not "earlier": it doesn't take this one's best away.
    await seedSubmittedExam(
      db,
      attemptId: 'a3',
      startedAt: t0.add(const Duration(days: 1)),
      result: resultText(mark: '80.00', percent: '88.9'),
      demo: demo,
    );
  };

  final best = find.byKey(const ValueKey('result-best'));
  final confetti = find.byType(Confetti);

  group('a new personal best', () {
    testWidgets('beats every earlier attempt of the paper: the pill and the confetti, which TalkBack never hears', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await open(tester, history(['50.00', '58.00']));
      expect(best, findsOneWidget);
      expect(find.text('New personal best'), findsOneWidget);
      expect(confetti, findsOneWidget);
      // No semantics node of its own: each piece belongs to a node far larger than it (the page's), so TalkBack never
      // stops on it.
      for (var i = 0; i < Confetti.pieces.length; i++) {
        final piece = find.byKey(ValueKey('confetti-$i'));
        expect(tester.getSemantics(piece).rect.width, greaterThan(tester.getSize(piece).width * 4), reason: 'piece $i');
      }
      expect(
        find.ancestor(of: find.byKey(const ValueKey('result-confetti')), matching: find.byType(IgnorePointer)),
        findsWidgets,
      );
      handle.dispose();
    });

    for (final (what, marks) in [
      ('the first attempt', <String>[]),
      ('a tie with an earlier one', ['50.00', '61.75']),
      ('lower than an earlier one (not the last)', ['63.00', '58.00']),
    ]) {
      testWidgets('not on $what: no pill, no confetti', (tester) async {
        await open(tester, history(marks));
        expect(best, findsNothing);
        expect(confetti, findsNothing);
        expect(find.text('New personal best'), findsNothing);
      });
    }

    for (final (what, earlier, isBest) in [
      ('an earlier higher mark on another release (the paper corrected since): no best', '63.00', false),
      ('an earlier lower mark on another release: still a best', '50.00', true),
    ]) {
      testWidgets('any release counts: $what', (tester) async {
        await open(tester, () async {
          await seedSubmittedExam(
            db,
            attemptId: 'a1',
            release: 'v0-old',
            startedAt: t0.subtract(const Duration(days: 1)),
            result: resultText(mark: earlier, percent: '50.0'),
          );
          await seedSubmittedExam(db, attemptId: 'a2', startedAt: t0, result: resultText());
        });
        expect(best, isBest ? findsOneWidget : findsNothing);
        expect(confetti, isBest ? findsOneWidget : findsNothing);
      });
    }

    testWidgets('not while an earlier attempt of the paper has no mark yet (it could turn out higher)', (tester) async {
      await open(tester, () async {
        await seedSubmittedExam(
          db,
          attemptId: 'a0',
          startedAt: t0.subtract(const Duration(days: 2)),
          result: resultText(mark: '40.00', percent: '44.4'),
        );
        await seedSubmittedExam(db, attemptId: 'a1', startedAt: t0.subtract(const Duration(days: 1)), result: null);
        await seedSubmittedExam(db, attemptId: 'a2', startedAt: t0, result: resultText());
      });
      expect(best, findsNothing);
      expect(confetti, findsNothing);
      expect(find.text('Last time: 40.00 (44.4%)'), findsOneWidget, reason: 'the last one with a mark, as before');
    });

    testWidgets('a negative mark that beats an earlier lower one is still a best (marks compared exactly)', (
      tester,
    ) async {
      await open(tester, history(['-3.50'], now: '-1.25'));
      expect(best, findsOneWidget);
    });

    testWidgets('the confetti falls into place once; under Reduce Motion it is already in place', (tester) async {
      Future<List<double>> opacities() async => [
        for (final o in tester.widgetList<Opacity>(
          find.descendant(of: find.byKey(const ValueKey('result-confetti')), matching: find.byType(Opacity)),
        ))
          o.opacity,
      ];
      await open(tester, history(['50.00']), settle: false);
      await tester.pump(const Duration(milliseconds: 100));
      expect((await opacities()).any((o) => o < 1), isTrue, reason: 'still falling');
      await tester.pumpAndSettle();
      expect(await opacities(), everyElement(1.0));
      // Where it lands, within the confetti's own layer (the page may still be sliding in below).
      Offset at(String key) =>
          tester.getTopLeft(find.byKey(ValueKey(key))) -
          tester.getTopLeft(find.byKey(const ValueKey('result-confetti')));
      final landed = at('confetti-0');

      await tester.pumpWidget(const SizedBox());
      tester.platformDispatcher.accessibilityFeaturesTestValue = _ReducedMotion();
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await open(tester, history(['50.00']), settle: false);
      await tester.pump();
      expect(await opacities(), everyElement(1.0));
      expect(at('confetti-0'), landed);
    });
  });

  group('the score ring', () {
    double fill(WidgetTester tester) =>
        (tester
                    .widget<CustomPaint>(
                      find.descendant(
                        of: find.byKey(const ValueKey('result-ring')),
                        matching: find.byType(CustomPaint),
                      ),
                    )
                    .painter!
                as ScoreRingPainter)
            .value;

    testWidgets('fills to the percent once; the mark and percent inside are heard as one', (tester) async {
      await open(tester, history([]), settle: false);
      await tester.pump(const Duration(milliseconds: 200));
      expect(fill(tester), lessThan(0.686));
      await tester.pumpAndSettle();
      expect(fill(tester), closeTo(0.686, 1e-9));
      expect(find.bySemanticsLabel('Mark 61.75, 68.6%'), findsOneWidget);
      final ring = tester.getRect(find.byKey(const ValueKey('result-ring')));
      for (final text in ['61.75', '68.6%']) {
        final rect = tester.getRect(find.text(text));
        expect(ring.contains(rect.topLeft) && ring.contains(rect.bottomRight), isTrue, reason: '$text in the ring');
      }
    });

    testWidgets('a 0% mark draws no arc; under Reduce Motion the ring is full at once', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = _ReducedMotion();
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await open(tester, history([]), settle: false);
      await tester.pump();
      expect(fill(tester), closeTo(0.686, 1e-9));
      await tester.pumpWidget(const SizedBox());
      await open(
        tester,
        () => seedSubmittedExam(
          db,
          attemptId: 'a2',
          startedAt: t0,
          result: resultText(mark: '-2.00', percent: '0.0'),
        ),
      );
      expect(fill(tester), 0);
      expect(find.text('\u22122.00'), findsOneWidget);
    });

    for (final locale in const [Locale('en'), Locale('bn')]) {
      testWidgets('at text scale 2.0 on 360 dp the mark is whole: in the ring, or under it (${locale.languageCode})', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(360, 690);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await open(tester, history([]), locale: locale, textScale: 2);
        expect(tester.takeException(), isNull);
        final mark = find.text(locale.languageCode == 'bn' ? '৬১.৭৫' : '61.75');
        final paragraph = tester.renderObject<RenderParagraph>(mark);
        expect(paragraph.size.width, greaterThanOrEqualTo(paragraph.getMaxIntrinsicWidth(double.infinity) - 0.5));
        final ring = tester.getRect(
          find.descendant(of: find.byKey(const ValueKey('result-ring')), matching: find.byType(CustomPaint)).first,
        );
        final rect = tester.getRect(mark);
        final inside = ring.contains(rect.topLeft) && ring.contains(rect.bottomRight);
        expect(inside || rect.top >= ring.bottom, isTrue, reason: 'never over the ring\'s edge');
        expect(rect.right, lessThanOrEqualTo(360));
      });
    }
  });

  group('the counts card', () {
    testWidgets('right, wrong, blank, held and the time, each with its icon and word; bonus when there is any', (
      tester,
    ) async {
      await open(
        tester,
        () => seedSubmittedExam(db, attemptId: 'a2', startedAt: t0, result: resultText(bonus: 1, held: 2)),
      );
      for (final label in [
        'Right: 66',
        'Wrong: 17',
        'Not answered: 7',
        'Under review, not scored: 2',
        'Bonus: 1',
        'Time taken: 43:00',
      ]) {
        expect(find.bySemanticsLabel(label), findsOneWidget, reason: label);
      }
      final card = find.byKey(const ValueKey('result-counts'));
      for (final icon in [Icons.check_circle, Icons.cancel, Icons.remove_circle_outline, Icons.timer_outlined]) {
        expect(find.descendant(of: card, matching: find.byIcon(icon)), findsOneWidget);
      }
      // Six tiles: two even rows of three.
      Rect tile(String label) => tester.getRect(find.bySemanticsLabel(label));
      expect(tile('Not answered: 7').top, tile('Right: 66').top);
      expect(tile('Time taken: 43:00').top, tile('Bonus: 1').top);
      expect(tile('Under review, not scored: 2').top, greaterThan(tile('Right: 66').bottom));
    });

    /// The bar style that wins at the status bar (the deepest region under its middle), as the system reads it.
    SystemUiOverlayStyle? barStyle(WidgetTester tester) =>
        tester.binding.renderViews.first.debugLayer!.find<SystemUiOverlayStyle>(const Offset(200, 20));

    for (final brightness in Brightness.values) {
      testWidgets('status bar icons: white over the gradient, the theme\'s over the ground (${brightness.name})', (
        tester,
      ) async {
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        tester.view.physicalSize = const Size(400, 500); // short, so the page scrolls well past the hero
        tester.view.devicePixelRatio = 1;
        tester.view.padding = const FakeViewPadding(top: 40);
        addTearDown(tester.view.reset);
        await open(tester, history([]));
        final themed = brightness == Brightness.dark ? Brightness.light : Brightness.dark;
        expect(barStyle(tester)?.statusBarIconBrightness, Brightness.light, reason: 'the gradient is under the bar');
        await tester.drag(find.byType(ListView), const Offset(0, -100));
        await tester.pumpAndSettle();
        expect(barStyle(tester)?.statusBarIconBrightness, Brightness.light, reason: 'the hero is still under it');
        await tester.drag(find.byType(ListView), const Offset(0, -2000));
        await tester.pumpAndSettle();
        expect(barStyle(tester)?.statusBarIconBrightness, themed, reason: 'the hero has gone: the ground is under it');
        expect(
          barStyle(tester)?.systemNavigationBarColor,
          Theme.of(tester.element(find.byType(ListView))).scaffoldBackgroundColor,
        );
      });
    }

    testWidgets('a strip behind the status bar once the page scrolls: the hero\'s gradient, then the ground', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(400, 500); // short, so the page scrolls well past the hero
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 40);
      addTearDown(tester.view.reset);
      await open(tester, history([]));
      final stripFinder = find.byKey(const ValueKey('result-status-strip'));
      StatusStripPainter strip() => tester.widget<CustomPaint>(stripFinder).painter! as StatusStripPainter;
      final ground = Theme.of(tester.element(stripFinder)).scaffoldBackgroundColor;
      expect(tester.getRect(stripFinder).height, 40);
      expect(stripFinder, paintsNothing, reason: 'at the top the hero itself is under the bar');
      final heroHeight = tester.getSize(find.byKey(const ValueKey('result-hero'))).height;
      await tester.drag(find.byType(ListView), const Offset(0, -100));
      await tester.pumpAndSettle();
      expect(strip().heroHeight, heroHeight);
      expect(strip().gradient, BrandColors.of(tester.element(stripFinder)).heroGradient);
      // The ground, then the gradient laid where the hero is (scrolled up by the offset), its foot rounded.
      final offset = strip().offset;
      expect(offset, greaterThan(0));
      final heroRect = Rect.fromLTWH(0, -offset, 400, heroHeight);
      expect(
        stripFinder,
        paints
          ..rect(rect: const Rect.fromLTWH(0, 0, 400, 40), color: ground)
          ..clipRect(rect: const Rect.fromLTWH(0, 0, 400, 40))
          ..rrect(rrect: const BorderRadius.vertical(bottom: Radius.circular(36)).toRRect(heroRect)),
      );
      await tester.drag(find.byType(ListView), const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(stripFinder, paints..rect(rect: const Rect.fromLTWH(0, 0, 400, 40), color: ground));
      expect(stripFinder, isNot(paints..rrect()), reason: 'the hero has gone: all ground');
      await tester.drag(find.byType(ListView), const Offset(0, 4000));
      await tester.pumpAndSettle();
      expect(stripFinder, paintsNothing);
    });

    testWidgets('the strip follows the hero when it grows without a scroll (a larger text size)', (tester) async {
      tester.view.physicalSize = const Size(400, 500);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 40);
      addTearDown(tester.view.reset);
      await open(tester, history([]));
      await tester.drag(find.byType(ListView), const Offset(0, -100));
      await tester.pumpAndSettle();
      final stripFinder = find.byKey(const ValueKey('result-status-strip'));
      StatusStripPainter strip() => tester.widget<CustomPaint>(stripFinder).painter! as StatusStripPainter;
      final before = strip().heroHeight;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      final grown = tester.getSize(find.byKey(const ValueKey('result-hero'))).height;
      expect(grown, greaterThan(before));
      expect(strip().heroHeight, grown, reason: 'read again from the page, with no scroll');
    });

    testWidgets('the card sits over the foot of the gradient, below everything written on it', (tester) async {
      await open(tester, history([]));
      final hero = tester.getRect(find.byKey(const ValueKey('result-hero')));
      final status = tester.getRect(find.byKey(const ValueKey('result-status-pill')));
      final counts = tester.getRect(
        find.ancestor(of: find.byKey(const ValueKey('result-counts')), matching: find.byType(AppCard)),
      );
      expect(counts.top, lessThan(hero.bottom), reason: 'over the foot');
      expect(counts.top, greaterThan(status.bottom), reason: 'never over the words');
    });
  });

  group('subjects and the way on', () {
    testWidgets('each subject: name, mark, a bar of its right answers, the counts in words', (tester) async {
      await open(tester, history([]));
      await reveal(tester, find.byKey(const ValueKey('subject-mark-chemistry')));
      expect(tester.widget<Text>(find.byKey(const ValueKey('subject-mark-physics'))).data, '11.50');
      expect(find.text('12 right, 2 wrong, 1 not answered'), findsOneWidget);
      expect(find.byKey(const ValueKey('subject-bar-physics')), findsOneWidget);
    });

    testWidgets('Back home and Review answers side by side on a wide screen; Review opens the review', (tester) async {
      await open(tester, history([]));
      final review = find.text('Review answers');
      await reveal(tester, review);
      // One row: the two labels share a line, home first.
      final homeLabel = tester.getRect(find.text('Back to Course home'));
      expect(tester.getRect(review).center.dy, closeTo(homeLabel.center.dy, 0.5));
      expect(homeLabel.right, lessThan(tester.getRect(review).left));
      await tester.tap(review);
      await tester.pumpAndSettle();
      expect(find.byType(ReviewScreen), findsOneWidget);
    });

    for (final locale in const [Locale('en'), Locale('bn')]) {
      for (final brightness in Brightness.values) {
        testWidgets('360×690 at text 2.0 (${locale.languageCode}, ${brightness.name}): whole, Review above home', (
          tester,
        ) async {
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
          tester.view.physicalSize = const Size(360, 690);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final bn = locale.languageCode == 'bn';
          await open(tester, history(['50.00'], demo: true), locale: locale, textScale: 2, demo: true);
          expect(tester.takeException(), isNull);
          expect(find.text(bn ? 'ডেমো' : 'Demo'), findsOneWidget); // on the hero (FR-1.2)
          expect(find.text(bn ? 'নতুন ব্যক্তিগত সেরা' : 'New personal best'), findsOneWidget);
          final home = find.widgetWithText(OutlinedButton, bn ? 'কোর্স হোমে ফিরুন' : 'Back to Course home');
          await reveal(tester, home);
          final review = find.text(bn ? 'উত্তর পর্যালোচনা করুন' : 'Review answers');
          expect(tester.getRect(review).bottom, lessThan(tester.getRect(home).top));
          expect(tester.takeException(), isNull);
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
