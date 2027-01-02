// F130: Admission Aid's leaderboard with a fake course-service: Weekly / Monthly / All time, everyone or my unit, the
// student's own row, what the next place needs, how XP is earned, leaving the board, "Not available" on a shape the app doesn't read, offline, one refresh on a refused token, hidden
// in demo mode, Bangla, and text scale 2.0 on a 360×690 phone.
import 'dart:ui' show AccessibilityFeatures;

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/router.dart';
import 'package:studyroom_course/app/routes.dart';
import 'package:studyroom_course/app/theme/tokens.dart';
import 'package:studyroom_course/core/api/campus365_api.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/widgets/bubble_message.dart';
import 'package:studyroom_course/app/theme/sheet.dart';
import 'package:studyroom_course/core/widgets/pill_button.dart';
import 'package:studyroom_course/core/widgets/status_chip.dart';
import 'package:studyroom_course/core/widgets/switch_row.dart';
import 'package:studyroom_course/features/auth/presentation/sign_in_screen.dart';
import 'package:studyroom_course/features/leaderboard/domain/xp_board.dart';
import 'package:studyroom_course/features/leaderboard/presentation/leaderboard_screen.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/auth_fakes.dart';
import '../../helpers/sync_fakes.dart';

XpBoard board({int count = 3, XpPlace? you, int total = 57, int? toNext, bool visible = true}) => XpBoard(
  places: [
    for (var i = 1; i <= count; i++) XpPlace(rank: i, name: 'Test Learner $i', points: 2000 - i * 100),
    if (you != null && you.rank <= count + 1) you,
  ],
  me: you,
  total: total,
  toNext: toNext,
  visible: visible,
);

const me = XpPlace(rank: 14, name: 'Test Student', points: 1234, mine: true);

void main() {
  late FakeCampus365Api api;
  late FakeCourseApi course;
  late MemoryTokenStore tokens;

  setUp(() {
    api = FakeCampus365Api();
    course = FakeCourseApi()
      ..boards = {
        'weekly': () async => board(you: me),
        'monthly': () async =>
            board(count: 2, you: const XpPlace(rank: 3, name: 'Test Student', points: 300, mine: true)),
        // 'all' is not served: a 4xx, "Not available"
      };
    tokens = MemoryTokenStore('test-token');
  });

  ProviderContainer container(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));

  Future<void> open(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    double textScale = 1,
    MemoryTargetStore? target,
  }) async {
    await tester.pumpWidget(const SizedBox());
    await pumpApp(
      tester,
      locale: locale,
      textScale: textScale,
      api: api,
      tokens: tokens,
      courseApi: course,
      target: target,
    );
    container(tester).read(routerProvider).push(Routes.leaderboard);
    await tester.pumpAndSettle();
  }

  Finder row(String label) => find.bySemanticsLabel(label);

  /// The student's own place at the foot: in words for TalkBack, its rank and points to see.
  void expectYou(WidgetTester tester, String words, {required String rank, required String points}) {
    final you = find.byKey(const Key('leaderboard-you'));
    expect(tester.getSemantics(you).label, words);
    for (final shown in [rank, points]) {
      expect(find.descendant(of: you, matching: find.textContaining(shown)), findsOneWidget);
    }
  }

  /// A period's label in the segmented choice (F097).
  Finder period(String name) =>
      find.descendant(of: find.byKey(const Key('leaderboard-tabs')), matching: find.text(name));

  Future<void> tab(WidgetTester tester, String name) async {
    await tester.tap(period(name));
    await tester.pumpAndSettle();
  }

  testWidgets('weekly: the rows, the student\'s own place, the participants, the source', (tester) async {
    await open(tester);
    expect(find.text('Leaderboard'), findsOneWidget);
    expect(find.text('XP from your mocks and practice in this app'), findsOneWidget);
    expectYou(tester, 'Rank 14: you, 1,234 XP', rank: '14', points: '1,234');
    expect(find.text('57 students on this leaderboard'), findsOneWidget);
    expect(row('Rank 1: Test Learner 1, 1,900 XP'), findsOneWidget);
    expect(row('Rank 3: Test Learner 3, 1,700 XP'), findsOneWidget);
    expect(find.byType(StatusChip), findsNothing); // not in the first rows: at the foot only
    expect(course.boardCalls, ['weekly test-token']);
  });

  testWidgets('monthly: the student\'s own row marked "You"; all time not served: Not available', (tester) async {
    await open(tester);
    await tab(tester, 'Month');
    expect(row('Rank 3: you, 300 XP'), findsNWidgets(2)); // in the list, and at the foot
    expect(tester.getSemantics(find.byKey(const ValueKey('leaderboard-place-3'))).label, 'Rank 3: you, 300 XP');
    await tab(tester, 'All time');
    expect(find.text("This leaderboard isn't available right now."), findsOneWidget);
    expect(course.boardCalls, contains('all test-token'));
  });

  testWidgets('another student with the same name and a tied rank is not marked "You"', (tester) async {
    course.boards['weekly'] = () async => const XpBoard(
      places: [
        XpPlace(rank: 2, name: 'Test Student', points: 800),
        XpPlace(rank: 2, name: 'Test Student', points: 800, mine: true),
      ],
      me: XpPlace(rank: 2, name: 'Test Student', points: 800, mine: true),
      total: 2,
    );
    await open(tester);
    expect(row('Rank 2: you, 800 XP'), findsNWidgets(2)); // the row and the foot
    expect(row('Rank 2: Test Student, 800 XP'), findsOneWidget);
  });

  testWidgets('over the own place: how much the next one needs; at the top, so', (tester) async {
    course.boards
      ..['weekly'] = (() async => board(you: me, toNext: 1250))
      ..['monthly'] = (() async => board(you: me));
    await open(tester);
    expect(find.text('1,250 more XP to reach the next place'), findsOneWidget);
    await tab(tester, 'Month');
    expect(find.text("You're at the top!"), findsOneWidget);
  });

  testWidgets('with no XP yet the student is on the board too, and hears how to start', (tester) async {
    course.boards['weekly'] = () async => const XpBoard(
      places: [
        XpPlace(rank: 1, name: 'Test Learner 1', points: 12),
        XpPlace(rank: 2, name: 'Test Student', points: 0, mine: true),
      ],
      me: XpPlace(rank: 2, name: 'Test Student', points: 0, mine: true),
      total: 2,
      toNext: 12,
    );
    await open(tester);
    expect(row('Rank 2: you, 0 XP'), findsNWidgets(2));
    expect(find.text('Practise to earn your first XP'), findsOneWidget);
    expect(find.textContaining('more XP to reach'), findsNothing);
  });

  testWidgets('my unit: asked for the chosen course; a target from the question bank has no unit', (tester) async {
    course.boards['weekly unit'] = () async => board(you: me, total: 4);
    await open(tester);
    await tester.tap(find.descendant(of: find.byKey(const Key('leaderboard-scope')), matching: find.text('My unit')));
    await tester.pumpAndSettle();
    expect(course.boardCalls.last, 'weekly DU-A-bn test-token');
    expect(find.text('4 students on this leaderboard'), findsOneWidget);
    expect(find.text('XP earned for your unit in this app'), findsOneWidget);
    await open(tester, target: MemoryTargetStore('bank:RU'));
    expect(find.byType(LeaderboardScreen), findsOneWidget);
    expect(find.byKey(const Key('leaderboard-scope')), findsNothing);
  });

  group('how XP is earned', () {
    Future<void> how(WidgetTester tester) async {
      final button = find.byKey(const Key('leaderboard-how'));
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    testWidgets('each rule with what course-service gives for it', (tester) async {
      await open(tester);
      await how(tester);
      for (final points in ['+2 XP', '+3 XP', '+20 XP']) {
        expect(find.text(points), findsOneWidget);
      }
      expect(find.text('+10 XP'), findsNWidgets(2));
      expect(find.textContaining('up to 300 XP a day'), findsOneWidget);
    });

    testWidgets('leaving the board: saved there, then the board is asked again and says so', (tester) async {
      await open(tester);
      await how(tester);
      course.boards['weekly'] = () async => board(visible: false);
      await tester.tap(find.byKey(const Key('leaderboard-show-me')));
      await tester.pumpAndSettle();
      expect(course.shown, [false]);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.text("You're hidden from the leaderboard. Your XP still counts."), findsOneWidget);
    });

    testWidgets("a choice that couldn't be saved stays as it was, and says so", (tester) async {
      course.onShowMe = () async => throw const CourseApiUnavailable('show_me');
      await open(tester);
      await how(tester);
      final showMe = find.byKey(const Key('leaderboard-show-me'));
      await tester.tap(showMe);
      await tester.pumpAndSettle();
      expect(find.text("That wasn't saved. Try again."), findsOneWidget);
      expect(tester.widget<SwitchRow>(showMe).value, isTrue);
    });
  });

  testWidgets('a shape the app does not read: Not available, and Try again asks again', (tester) async {
    var shaped = false;
    course.boards['weekly'] = () async =>
        shaped ? board(you: me) : throw const CourseApiRequestError('leaderboard', 200);
    await open(tester);
    expect(find.text("This leaderboard isn't available right now."), findsOneWidget);
    shaped = true;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expectYou(tester, 'Rank 14: you, 1,234 XP', rank: '14', points: '1,234');
  });

  testWidgets('offline: said so, with Try again', (tester) async {
    course.boards['weekly'] = () async => throw const CourseApiUnavailable('leaderboard');
    await open(tester);
    expect(find.text("The leaderboard needs internet. Connect and try again."), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('not ranked and an empty board', (tester) async {
    course.boards['weekly'] = () async => board(count: 0, total: 0);
    await open(tester);
    expect(find.text("You're not on this leaderboard yet."), findsOneWidget);
    expect(find.text('No one is on this leaderboard yet.'), findsOneWidget);
    expect(find.textContaining('students on this leaderboard'), findsNothing);
  });

  group('a refused token (Rule I4)', () {
    testWidgets('refreshed once, stored, and the call retried with the fresh token', (tester) async {
      course.boardToken = 'fresh-token';
      api
        ..onRefresh = (() async => 'fresh-token')
        ..meByToken['fresh-token'] = (() async => testUser);
      await open(tester);
      expectYou(tester, 'Rank 14: you, 1,234 XP', rank: '14', points: '1,234');
      expect(api.calls.where((c) => c.startsWith('refresh')), ['refresh test-token']); // once, for every tab
      expect(await tokens.read(), 'fresh-token');
      await tab(tester, 'Month');
      expect(course.boardCalls, contains('monthly fresh-token'));
      expect(api.calls.where((c) => c.startsWith('refresh')), hasLength(1));
    });

    testWidgets('the refresh refused: back to sign-in with "Please sign in again", the token cleared', (tester) async {
      course.boardToken = 'never';
      await open(tester);
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(find.text('Please sign in again.'), findsOneWidget);
      expect(await tokens.read(), isNull);
    });

    testWidgets('refused again after the refresh: no second refresh, back to sign-in', (tester) async {
      course.boardToken = 'never';
      api.onRefresh = () async => 'fresh-token';
      await open(tester);
      expect(api.calls.where((c) => c.startsWith('refresh')), ['refresh test-token']);
      expect(course.boardCalls, ['weekly test-token', 'weekly fresh-token']);
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(await tokens.read(), isNull);
    });

    testWidgets('Campus365 unreachable for the refresh: offline, still signed in', (tester) async {
      course.boardToken = 'fresh-token';
      api.onRefresh = () async => throw const Campus365Unavailable('refresh');
      await open(tester);
      expect(find.text("The leaderboard needs internet. Connect and try again."), findsOneWidget);
      expect(await tokens.read(), 'test-token');
    });
  });

  group('demo mode (hidden)', () {
    Future<void> demo(WidgetTester tester) async {
      await pumpApp(tester, token: null, api: api, courseApi: course);
      final tryDemo = find.text('Look around first');
      await tester.ensureVisible(tryDemo);
      await tester.tap(tryDemo);
      await tester.pumpAndSettle();
    }

    testWidgets('Progress has no leaderboard link; the route says to sign in and calls nothing', (tester) async {
      await demo(tester);
      container(tester).read(routerProvider).go(Routes.progress);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('leaderboard-link')), findsNothing);
      container(tester).read(routerProvider).push(Routes.leaderboard);
      await tester.pumpAndSettle();
      expect(find.text('Sign in with your Campus365 account to see the leaderboard.'), findsOneWidget);
      expect(find.text('Try again'), findsNothing);
      expect(course.boardCalls, isEmpty);
    });
  });

  testWidgets('signed in: Progress opens the leaderboard', (tester) async {
    await pumpApp(tester, api: api, tokens: tokens, courseApi: course);
    container(tester).read(routerProvider).go(Routes.progress);
    await tester.pumpAndSettle();
    final link = find.byKey(const Key('leaderboard-link'));
    await tester.tap(link);
    await tester.pumpAndSettle();
    expect(find.byType(LeaderboardScreen), findsOneWidget);
  });

  testWidgets('a chosen period slides its board in; under Reduce Motion it is in place on the next frame (F097)', (
    tester,
  ) async {
    double page() => tester.widget<PageView>(find.byType(PageView)).controller!.page!;
    await open(tester);
    await tester.tap(period('Month'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(page(), inExclusiveRange(0, 1)); // on its way
    await tester.pumpAndSettle();
    expect(page(), 1);

    tester.platformDispatcher.accessibilityFeaturesTestValue = _ReducedMotion();
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await open(tester);
    await tester.tap(period('Month'));
    await tester.pump();
    expect(page(), 1);
    await tester.pumpAndSettle();
    expect(row('Rank 3: you, 300 XP'), findsWidgets);
  });

  testWidgets('in Bangla: Bangla digits and words', (tester) async {
    await open(tester, locale: const Locale('bn'));
    expectYou(tester, '১৪ নম্বর: তুমি, ১,২৩৪ XP', rank: '১৪', points: '১,২৩৪');
    expect(find.text('৫৭ জন শিক্ষার্থী এই লিডারবোর্ডে'), findsOneWidget);
    expect(row('১ নম্বর: Test Learner 1, ১,৯০০ XP'), findsOneWidget);
    expect(period('সপ্তাহ'), findsOneWidget);
  });

  for (final language in ['en', 'bn']) {
    testWidgets('text scale 2.0 on 360×690 ($language): nothing overflows', (tester) async {
      tester.view.physicalSize = const Size(360, 690);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      course.boards['weekly'] = () async => XpBoard(
        places: [
          for (var i = 1; i <= 5; i++)
            XpPlace(rank: i * 1000, name: 'A rather long display name number $i', points: 1234567),
        ],
        me: const XpPlace(rank: 12345, name: 'Test Student', points: 1234567),
        total: 123456,
      );
      await open(tester, locale: Locale(language), textScale: 2);
      expect(tester.takeException(), isNull);
      // every period label shown whole on one line inside its segment, never shrunk below its size at text scale 1.0
      final labels = find.descendant(of: find.byKey(const Key('leaderboard-tabs')), matching: find.byType(RichText));
      expect(labels, findsNWidgets(3));
      final track = tester.getRect(find.byKey(const Key('leaderboard-tabs')));
      for (final element in labels.evaluate()) {
        final paragraph = element.renderObject! as RenderParagraph;
        expect(paragraph.size.width, greaterThanOrEqualTo(paragraph.getMaxIntrinsicWidth(double.infinity) - 0.5));
        expect(paragraph.didExceedMaxLines, isFalse);
        final shown = tester.getRect(find.byElementPredicate((e) => e == element));
        expect(shown.height / paragraph.size.height, greaterThanOrEqualTo(0.5));
        expect(track.inflate(0.5).contains(shown.topLeft) && track.inflate(0.5).contains(shown.bottomRight), isTrue);
      }
      final down = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);
      for (var i = 0; i < 10; i++) {
        await tester.drag(down.last, const Offset(0, -300));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });
  }
  group('the look (F109)', () {
    for (final brightness in Brightness.values) {
      testWidgets('the period: the chosen one filled and checked; a swipe moves the choice too (${brightness.name})', (
        tester,
      ) async {
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        await open(tester);
        final context = tester.element(find.byKey(const Key('leaderboard-tabs')));
        final (chosen, other) = (Theme.of(context).colorScheme.onPrimary, BrandColors.of(context).muted);
        Color label(String name) => tester.renderObject<RenderParagraph>(period(name)).text.style!.color!;
        expect((label('Week'), label('Month')), (chosen, other));
        expect(
          tester.getSemantics(find.bySemanticsLabel('Week')),
          isSemantics(isChecked: true, isInMutuallyExclusiveGroup: true),
        );
        await tab(tester, 'Month');
        expect((label('Week'), label('Month')), (other, chosen));
        expect(row('Rank 3: you, 300 XP'), findsWidgets);
        // the boards still swipe, and the choice follows
        await tester.fling(find.byType(TabBarView), const Offset(-300, 0), 1000);
        await tester.pumpAndSettle();
        expect(label('All time'), chosen);
        expect(tester.getSemantics(find.bySemanticsLabel('All time')), isSemantics(isChecked: true));
        expect(find.text("This leaderboard isn't available right now."), findsOneWidget);
      });

      testWidgets(
        "the first three in large bubbles, the first the largest; your row marked in words; your place on the "
        "pen's ink (${brightness.name})",
        (tester) async {
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
          course.boards['weekly'] = () async =>
              board(count: 4, you: const XpPlace(rank: 5, name: 'Test Student', points: 85, mine: true));
          await open(tester);
          double bubble(int rank) => tester
              .getSize(
                find.descendant(
                  of: find.byKey(ValueKey('leaderboard-place-$rank')),
                  matching: find.byWidgetPredicate(
                    (w) => w is Container && (w.decoration as BoxDecoration?)?.shape == BoxShape.circle,
                  ),
                ),
              )
              .width;
          expect(bubble(1), greaterThan(bubble(2)));
          expect(bubble(2), greaterThan(bubble(3)));
          final middle = tester.getCenter(find.byKey(const ValueKey('leaderboard-place-1'))).dx;
          expect(tester.getCenter(find.byKey(const ValueKey('leaderboard-place-2'))).dx, lessThan(middle));
          expect(tester.getCenter(find.byKey(const ValueKey('leaderboard-place-3'))).dx, greaterThan(middle));
          // the student's own row says "You" in a chip (not colour alone); nobody else's does
          final mine = find.byKey(const ValueKey('leaderboard-row-5'));
          expect(find.descendant(of: mine, matching: find.widgetWithText(StatusChip, 'You')), findsOneWidget);
          expect(find.byType(StatusChip), findsOneWidget);
          final sheet = SheetColors.of(brightness, SheetColor.pencil);
          final you = find.byKey(const Key('leaderboard-you'));
          for (final word in tester.renderObjectList<RenderParagraph>(
            find.descendant(of: you, matching: find.byType(RichText)),
          )) {
            expect(word.text.style?.color, sheet.onPen, reason: word.text.toPlainText());
          }
        },
      );
    }

    testWidgets('no large bubbles when the board does not start with 1, 2, 3 (ties): every place a row', (
      tester,
    ) async {
      course.boards['weekly'] = () async => const XpBoard(
        places: [
          XpPlace(rank: 1, name: 'Test Learner 1', points: 900),
          XpPlace(rank: 1, name: 'Test Learner 2', points: 900),
          XpPlace(rank: 3, name: 'Test Learner 3', points: 800),
        ],
        total: 3,
      );
      await open(tester);
      expect(find.byKey(const ValueKey('leaderboard-place-1')), findsNothing);
      expect(row('Rank 1: Test Learner 1, 900 XP'), findsOneWidget);
      expect(row('Rank 1: Test Learner 2, 900 XP'), findsOneWidget);
      expect(row('Rank 3: Test Learner 3, 800 XP'), findsOneWidget);
    });

    testWidgets('offline: said in words with Try again', (tester) async {
      course.boards['weekly'] = () async => throw const CourseApiUnavailable('leaderboard');
      await open(tester);
      expect(find.byType(BubbleMessage), findsOneWidget);
      expect(find.widgetWithText(PillButton, 'Try again'), findsOneWidget);
    });

    testWidgets('dark mode at text scale 2.0 on 360×690: every place a row, long ranks whole, nothing overflows', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 690);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await open(tester, textScale: 2); // 1, 2, 3: large bubbles at the usual text size
      expect(find.byKey(const ValueKey('leaderboard-place-1')), findsNothing);
      expect(find.byKey(const ValueKey('leaderboard-row-1')), findsOneWidget);
      course.boards['weekly'] = () async => XpBoard(
        places: [
          const XpPlace(rank: 1, name: 'Test Learner 1', points: 2000),
          for (var i = 2; i <= 4; i++)
            XpPlace(rank: i * 1000, name: 'A rather long display name number $i', points: 1234567),
        ],
        me: null,
        total: 123456,
      );
      await open(tester, textScale: 2);
      expect(tester.takeException(), isNull);
      final down = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);
      for (var i = 0; i < 10; i++) {
        await tester.drag(down.last, const Offset(0, -300));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });
  });
}

class _ReducedMotion implements AccessibilityFeatures {
  @override
  bool get disableAnimations => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => false;
}
