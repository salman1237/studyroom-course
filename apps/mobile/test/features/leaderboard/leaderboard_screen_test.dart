// F043: the Campus365 Study Room leaderboard screen with a fake Campus365 client: Weekly / Monthly / All time, the
// student's own row, "Not available" on a shape the app doesn't read, offline, one refresh on a refused token, hidden
// in demo mode, Bangla, and text scale 2.0 on a 360×690 phone.
import 'dart:ui' show AccessibilityFeatures;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/router.dart';
import 'package:studyroom_course/app/routes.dart';
import 'package:studyroom_course/app/theme/tokens.dart';
import 'package:studyroom_course/core/widgets/app_card.dart';
import 'package:studyroom_course/core/widgets/gradient_hero.dart';
import 'package:studyroom_course/core/widgets/pill_button.dart';
import 'package:studyroom_course/core/widgets/status_chip.dart';
import 'package:studyroom_course/core/api/campus365_api.dart';
import 'package:studyroom_course/core/telemetry/event_log.dart';
import 'package:studyroom_course/features/auth/presentation/sign_in_screen.dart';
import 'package:studyroom_course/features/leaderboard/presentation/leaderboard_screen.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/auth_fakes.dart';
import '../../helpers/sync_fakes.dart';

Leaderboard board({int count = 3, LeaderboardEntry? you, int? total = 57}) => Leaderboard(
  entries: [
    for (var i = 1; i <= count; i++) LeaderboardEntry(rank: i, name: 'Test Learner $i', points: 2000 - i * 100),
    if (you != null && you.rank <= count + 1) you,
  ],
  currentUser: you,
  totalParticipants: total,
);

const me = LeaderboardEntry(rank: 14, name: 'Test Student', points: 1234, isCurrentUser: true);

void main() {
  late FakeCampus365Api api;
  late MemoryTokenStore tokens;

  setUp(() {
    api = FakeCampus365Api()
      ..leaderboards = {
        'weekly': () async => board(you: me),
        'monthly': () async => board(
          count: 2,
          you: const LeaderboardEntry(rank: 3, name: 'Test Student', points: 300, isCurrentUser: true),
        ),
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
    EventLog log = const DeveloperEventLog(),
  }) async {
    await tester.pumpWidget(const SizedBox());
    await pumpApp(
      tester,
      locale: locale,
      textScale: textScale,
      api: api,
      tokens: tokens,
      overrides: [eventLogProvider.overrideWithValue(log)],
    );
    container(tester).read(routerProvider).push(Routes.leaderboard);
    await tester.pumpAndSettle();
  }

  Finder row(String label) => find.bySemanticsLabel(label);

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
    expect(find.text('Shared with Campus365 Study Room.'), findsOneWidget);
    expect(find.text('Your place: #14 · 1,234 points'), findsOneWidget);
    expect(find.text('57 students on this leaderboard'), findsOneWidget);
    expect(row('Rank 1: Test Learner 1, 1,900 points'), findsOneWidget);
    expect(row('Rank 3: Test Learner 3, 1,700 points'), findsOneWidget);
    expect(find.text('You'), findsNothing); // not in the first rows: shown in "Your place" only
    expect(api.calls.where((c) => c.startsWith('leaderboard')), ['leaderboard weekly test-token']);
  });

  testWidgets('monthly: the student\'s own row marked "You"; all time not served: Not available', (tester) async {
    await open(tester);
    await tab(tester, 'Monthly');
    expect(row('Rank 3: you, 300 points'), findsOneWidget);
    expect(find.text('You'), findsOneWidget);
    await tab(tester, 'All time');
    expect(find.text("This leaderboard isn't available right now."), findsOneWidget);
    expect(api.calls, contains('leaderboard all test-token'));
  });

  testWidgets('the student\'s row known only from current_user_entry is still marked "You"', (tester) async {
    api.leaderboards['weekly'] = () async => const Leaderboard(
      entries: [
        LeaderboardEntry(rank: 1, name: 'Test Learner 1', points: 900, userId: 'u-1'),
        LeaderboardEntry(rank: 2, name: 'Test Student', points: 800, userId: 'u-2'), // no is_current_user flag
      ],
      currentUser: LeaderboardEntry(rank: 2, name: 'Test Student', points: 800, userId: 'u-2'),
    );
    await open(tester);
    expect(row('Rank 2: you, 800 points'), findsOneWidget);
    expect(row('Rank 1: Test Learner 1, 900 points'), findsOneWidget);
  });

  testWidgets('another student with the same name and a tied rank is not marked "You"', (tester) async {
    api.leaderboards['weekly'] = () async => const Leaderboard(
      entries: [
        LeaderboardEntry(rank: 2, name: 'Test Student', points: 800, userId: 'u-other'),
        LeaderboardEntry(rank: 2, name: 'Test Student', points: 800, userId: 'u-me'),
      ],
      currentUser: LeaderboardEntry(rank: 2, name: 'Test Student', points: 800, userId: 'u-me'),
    );
    await open(tester);
    expect(row('Rank 2: you, 800 points'), findsOneWidget);
    expect(row('Rank 2: Test Student, 800 points'), findsOneWidget);
  });

  testWidgets('without a user_id, only is_current_user marks a row "You"', (tester) async {
    api.leaderboards['weekly'] = () async => const Leaderboard(
      entries: [LeaderboardEntry(rank: 2, name: 'Test Student', points: 800)],
      currentUser: LeaderboardEntry(rank: 2, name: 'Test Student', points: 800),
    );
    await open(tester);
    expect(row('Rank 2: Test Student, 800 points'), findsOneWidget);
    expect(find.textContaining('Your place: #2'), findsOneWidget);
  });

  testWidgets('a shape the app does not read: Not available, and Try again asks again', (tester) async {
    var shaped = false;
    api.leaderboards['weekly'] = () async =>
        shaped ? board(you: me) : throw const Campus365ShapeError('leaderboard', 200);
    await open(tester);
    expect(find.text("This leaderboard isn't available right now."), findsOneWidget);
    shaped = true;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Your place: #14 · 1,234 points'), findsOneWidget);
  });

  testWidgets('a shape error is logged as c365_shape_error with the endpoint only; a 4xx or offline is not', (
    tester,
  ) async {
    final log = SpyEventLog();
    api.leaderboards['weekly'] = () async => throw const Campus365ShapeError('leaderboard', 200);
    api.leaderboards['monthly'] = () async => throw const Campus365RequestError('leaderboard', 422);
    api.leaderboards['all'] = () async => throw const Campus365Unavailable('leaderboard');
    await open(tester, log: log);
    for (final tab in ['Monthly', 'All time']) {
      await tester.tap(period(tab));
      await tester.pumpAndSettle();
    }
    expect([for (final (name, _) in log.events) name], ['c365_shape_error']);
    expect(log.events.single.$2, {'endpoint': 'leaderboard'});
  });

  testWidgets('offline: said so, with Try again', (tester) async {
    api.leaderboards['weekly'] = () async => throw const Campus365Unavailable('leaderboard');
    await open(tester);
    expect(find.text("Can't load the leaderboard without internet. Connect and try again."), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('not ranked and an empty board', (tester) async {
    api.leaderboards['weekly'] = () async => board(count: 0, total: null);
    await open(tester);
    expect(find.text("You're not on this leaderboard yet."), findsOneWidget);
    expect(find.text('No one is on this leaderboard yet.'), findsOneWidget);
    expect(find.textContaining('students on this leaderboard'), findsNothing);
  });

  group('a refused token (Rule I4)', () {
    testWidgets('refreshed once, stored, and the call retried with the fresh token', (tester) async {
      api
        ..leaderboardToken = 'fresh-token'
        ..onRefresh = (() async => 'fresh-token')
        ..meByToken['fresh-token'] = (() async => testUser);
      await open(tester);
      expect(find.text('Your place: #14 · 1,234 points'), findsOneWidget);
      expect(api.calls.where((c) => c.startsWith('refresh')), ['refresh test-token']); // once, for every tab
      expect(await tokens.read(), 'fresh-token');
      await tab(tester, 'Monthly');
      expect(api.calls, contains('leaderboard monthly fresh-token'));
      expect(api.calls.where((c) => c.startsWith('refresh')), hasLength(1));
    });

    testWidgets('the refresh refused: back to sign-in with "Please sign in again", the token cleared', (tester) async {
      api.leaderboardToken = 'never';
      await open(tester);
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(find.text('Please sign in again.'), findsOneWidget);
      expect(await tokens.read(), isNull);
    });

    testWidgets('refused again after the refresh: no second refresh, back to sign-in', (tester) async {
      api
        ..leaderboardToken = 'never'
        ..onRefresh = () async => 'fresh-token';
      await open(tester);
      expect(api.calls.where((c) => c.startsWith('refresh')), ['refresh test-token']);
      expect(api.calls.where((c) => c.startsWith('leaderboard weekly')), [
        'leaderboard weekly test-token',
        'leaderboard weekly fresh-token',
      ]);
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(await tokens.read(), isNull);
    });

    testWidgets('Campus365 unreachable for the refresh: offline, still signed in', (tester) async {
      api
        ..leaderboardToken = 'fresh-token'
        ..onRefresh = () async => throw const Campus365Unavailable('refresh');
      await open(tester);
      expect(find.text("Can't load the leaderboard without internet. Connect and try again."), findsOneWidget);
      expect(await tokens.read(), 'test-token');
    });
  });

  group('demo mode (hidden)', () {
    Future<void> demo(WidgetTester tester) async {
      await pumpApp(tester, token: null, api: api);
      final tryDemo = find.text('Try the demo');
      await tester.ensureVisible(tryDemo);
      await tester.tap(tryDemo);
      await tester.pumpAndSettle();
    }

    testWidgets('Progress has no leaderboard link; the route says to sign in and calls nothing', (tester) async {
      await demo(tester);
      container(tester).read(routerProvider).go(Routes.progress);
      await tester.pumpAndSettle();
      expect(find.text('Campus365 Study Room leaderboard'), findsNothing);
      container(tester).read(routerProvider).push(Routes.leaderboard);
      await tester.pumpAndSettle();
      expect(find.text('Sign in with your Campus365 account to see the leaderboard.'), findsOneWidget);
      expect(find.text('Try again'), findsNothing);
      expect(api.calls.where((c) => c.startsWith('leaderboard')), isEmpty);
    });
  });

  testWidgets('signed in: Progress opens the leaderboard', (tester) async {
    await pumpApp(tester, api: api, tokens: tokens);
    container(tester).read(routerProvider).go(Routes.progress);
    await tester.pumpAndSettle();
    final link = find.text('Campus365 Study Room leaderboard');
    final down = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);
    for (var i = 0; i < 20 && link.evaluate().isEmpty; i++) {
      await tester.drag(down.last, const Offset(0, -200));
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(link);
    await tester.pumpAndSettle();
    await tester.tap(link);
    await tester.pumpAndSettle();
    expect(find.byType(LeaderboardScreen), findsOneWidget);
  });

  testWidgets('a chosen period slides its board in; under Reduce Motion it is in place on the next frame (F097)', (
    tester,
  ) async {
    double page() => tester.widget<PageView>(find.byType(PageView)).controller!.page!;
    await open(tester);
    await tester.tap(period('Monthly'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(page(), inExclusiveRange(0, 1)); // on its way
    await tester.pumpAndSettle();
    expect(page(), 1);

    tester.platformDispatcher.accessibilityFeaturesTestValue = _ReducedMotion();
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await open(tester);
    await tester.tap(period('Monthly'));
    await tester.pump();
    expect(page(), 1);
    await tester.pumpAndSettle();
    expect(row('Rank 3: you, 300 points'), findsOneWidget);
  });

  testWidgets('in Bangla: Bangla digits and words', (tester) async {
    await open(tester, locale: const Locale('bn'));
    expect(find.text('আপনার অবস্থান: #১৪ · ১,২৩৪ পয়েন্ট'), findsOneWidget);
    expect(find.text('৫৭ জন শিক্ষার্থী এই লিডারবোর্ডে'), findsOneWidget);
    expect(row('১ নম্বর: Test Learner 1, ১,৯০০ পয়েন্ট'), findsOneWidget);
    expect(period('সাপ্তাহিক'), findsOneWidget);
  });

  for (final language in ['en', 'bn']) {
    testWidgets('text scale 2.0 on 360×690 ($language): nothing overflows', (tester) async {
      tester.view.physicalSize = const Size(360, 690);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      api.leaderboards['weekly'] = () async => Leaderboard(
        entries: [
          for (var i = 1; i <= 5; i++)
            LeaderboardEntry(rank: i * 1000, name: 'A rather long display name number $i', points: 1234567),
        ],
        currentUser: const LeaderboardEntry(rank: 12345, name: 'Test Student', points: 1234567),
        totalParticipants: 123456,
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
  group('the new look (F071)', () {
    double contrast(Color a, Color b) {
      final (l1, l2) = (a.computeLuminance(), b.computeLuminance());
      return (l1 > l2 ? l1 + 0.05 : l2 + 0.05) / (l1 > l2 ? l2 + 0.05 : l1 + 0.05);
    }

    Color? wordColor(WidgetTester tester, Finder of, String text) => tester
        .renderObject<RenderParagraph>(find.descendant(of: of, matching: find.text(text)).first)
        .text
        .style
        ?.color;

    for (final brightness in Brightness.values) {
      testWidgets('the period is a segmented choice (F097): the chosen one checked in the brand colour, the others '
          'muted; a swipe moves the choice too (${brightness.name})', (tester) async {
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        await open(tester);
        final bar = find.byKey(const Key('leaderboard-tabs'));
        expect(bar, findsOneWidget);
        final context = tester.element(bar);
        final brand = BrandColors.of(context);
        final primary = Theme.of(context).colorScheme.primary;
        Color label(String name) => tester.renderObject<RenderParagraph>(period(name)).text.style!.color!;
        expect(label('Weekly'), primary);
        expect(label('Monthly'), brand.muted);
        final track = brightness == Brightness.dark ? brand.border : AppPalette.trackLight;
        expect(contrast(brand.muted, track), greaterThanOrEqualTo(4.5));
        expect(contrast(primary, brand.card), greaterThanOrEqualTo(4.5));
        expect(
          tester.getSemantics(find.bySemanticsLabel('Weekly')),
          isSemantics(isChecked: true, isInMutuallyExclusiveGroup: true),
        );
        await tab(tester, 'Monthly');
        expect((label('Weekly'), label('Monthly')), (brand.muted, primary));
        expect(row('Rank 3: you, 300 points'), findsOneWidget);
        // the boards still swipe, and the choice follows
        await tester.fling(find.byType(TabBarView), const Offset(-300, 0), 1000);
        await tester.pumpAndSettle();
        expect(label('All time'), primary);
        expect(tester.getSemantics(find.bySemanticsLabel('All time')), isSemantics(isChecked: true));
        expect(find.text("This leaderboard isn't available right now."), findsOneWidget);
      });

      testWidgets('your place on the gradient hero in white; ranks in badges; your row marked (${brightness.name})', (
        tester,
      ) async {
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        api.leaderboards['weekly'] = () async => board(
          count: 3,
          you: const LeaderboardEntry(rank: 4, name: 'Test Student', points: 85, isCurrentUser: true),
        );
        await open(tester);
        final hero = find.byKey(const Key('leaderboard-you'));
        expect(tester.widget(hero), isA<GradientHero>());
        expect(find.descendant(of: hero, matching: find.text('Your place: #4 · 85 points')), findsOneWidget);
        expectWhiteOnHero(tester);
        final context = tester.element(hero);
        final brand = BrandColors.of(context);
        final primary = Theme.of(context).colorScheme.primary;
        final badges = tester.widgetList<RankBadge>(find.byType(RankBadge)).toList();
        expect([for (final b in badges) b.rank], [1, 2, 3, 4]);
        for (final badge in badges) {
          final box = find.byWidget(badge);
          final decoration =
              tester
                      .widget<Container>(find.descendant(of: box, matching: find.byKey(const Key('rank-badge'))))
                      .decoration!
                  as BoxDecoration;
          final word = wordColor(tester, box, '#${badge.rank}');
          if (badge.rank <= 3) {
            expect((decoration.gradient, word), (brand.heroGradient, Colors.white));
          } else {
            expect(decoration.gradient, isNull);
            expect(word, primary);
            expect(contrast(primary, decoration.color!), greaterThanOrEqualTo(4.5));
          }
        }
        // the student's own row: a highlighted card and the words "You" in a chip (not colour alone)
        final mine = find.ancestor(of: find.text('You'), matching: find.byType(AppCard));
        expect(tester.widget<AppCard>(mine).highlighted, isTrue);
        expect(find.ancestor(of: find.text('You'), matching: find.byType(StatusChip)), findsOneWidget);
        final others = tester.widgetList<AppCard>(find.byType(AppCard)).where((c) => !c.highlighted);
        expect(others, hasLength(3));
        expect(row('Rank 4: you, 85 points'), findsOneWidget);
      });
    }

    testWidgets('offline: the notice, and Try again as a pill button', (tester) async {
      api.leaderboards['weekly'] = () async => throw const Campus365Unavailable('leaderboard');
      await open(tester);
      expect(find.widgetWithText(PillButton, 'Try again'), findsOneWidget); // the new look, not a plain button
      expect(find.byIcon(Icons.error_outline), findsOneWidget);
    });

    testWidgets('dark mode at text scale 2.0 on 360×690: badges grow, long ranks fit, nothing overflows', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 690);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      api.leaderboards['weekly'] = () async => Leaderboard(
        entries: [
          const LeaderboardEntry(rank: 1, name: 'Test Learner 1', points: 2000),
          for (var i = 2; i <= 4; i++)
            LeaderboardEntry(rank: i * 1000, name: 'A rather long display name number $i', points: 1234567),
        ],
        currentUser: null,
        totalParticipants: 123456,
      );
      await open(tester, textScale: 2);
      expect(tester.takeException(), isNull);
      final down = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);
      for (var i = 0; i < 10 && find.byType(RankBadge).evaluate().isEmpty; i++) {
        await tester.drag(down.last, const Offset(0, -200));
        await tester.pumpAndSettle();
      }
      expect(tester.getSize(find.byKey(const Key('rank-badge')).first), const Size(80, 80));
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
