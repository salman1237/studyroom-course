// F091: the three-step introduction, once per phone, before the target: before sign-in on a fresh install, or before
// the picker for a student signed in without a target; Skip and Get started both mark it seen (kept on the phone).
// EN and BN, light and dark, text scale 2.0 on a 360 dp phone, Reduce Motion.
import 'dart:ui' show AccessibilityFeatures;

import 'package:drift/native.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/nav_bar.dart';
import 'package:studyroom_course/app/router.dart';
import 'package:studyroom_course/app/routes.dart';
import 'package:studyroom_course/core/auth/session.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/app/theme/sheet.dart';
import 'package:studyroom_course/features/auth/presentation/sign_in_screen.dart';
import 'package:studyroom_course/features/onboarding/data/onboarding_controller.dart';
import 'package:studyroom_course/features/onboarding/presentation/onboarding_screen.dart';
import 'package:studyroom_course/features/onboarding/presentation/target_screen.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/auth_fakes.dart';
import '../../helpers/papers_fakes.dart';
import '../../helpers/real_fonts.dart';

class _ReducedMotion implements AccessibilityFeatures {
  @override
  bool get disableAnimations => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => false;
}

/// The introduction's check itself failing (the router's own fallback): it must never trap the student.
class _BrokenOnboarding extends OnboardingController {
  @override
  Future<bool> build() async => throw StateError('unreadable');
}

/// An on-device database whose introduction preference can't be read ([read] false: can't be saved).
class _BrokenPrefs extends AppDatabase {
  _BrokenPrefs({required this.read}) : super(NativeDatabase.memory());

  final bool read;

  @override
  Future<String?> preference(Preference key) async {
    if (read && key == Preference.onboardingSeen) throw StateError('unreadable');
    return super.preference(key);
  }

  @override
  Future<void> setPreference(Preference key, String value) async {
    if (key == Preference.onboardingSeen) throw StateError('unwritable');
    return super.setPreference(key, value);
  }
}

const _en = ['Real questions, just as they were set', 'Just like the exam hall', 'See for yourself what is weak'];
const _bn = ['আসল প্রশ্ন, যেভাবে এসেছিল', 'হলের মতোই পরীক্ষা', 'কোথায় দুর্বল, নিজেই দেখো'];

/// Which of the three step bubbles are filled.
List<bool> _filled(WidgetTester tester) => [
  for (var i = 0; i < 3; i++)
    switch (tester.widget<AnimatedContainer>(find.byKey(ValueKey('onboarding-dot-$i'))).decoration) {
      BoxDecoration(:final color) => color == SheetPalette.onSheet,
      _ => false,
    },
];

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(360, 690);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  late AppDatabase db;

  setUp(() => db = memoryDatabase());

  /// A fresh install: nothing stored, signed out unless [token] is given.
  Future<void> pumpFresh(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    String? token,
    MemoryTargetStore? target,
    double textScale = 1,
  }) => pumpApp(
    tester,
    locale: locale,
    token: token,
    database: db,
    onboarded: false,
    target: target ?? MemoryTargetStore(),
    papers: FakePapersRepository(),
    textScale: textScale,
  );

  Future<String?> seen(WidgetTester tester) => tester.runAsync<String?>(() => db.preference(Preference.onboardingSeen));

  Future<void> tapNext(WidgetTester tester) async {
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
  }

  group('fresh install, signed out', () {
    testWidgets('the introduction comes first: step 1, Skip, Next, no bottom bar', (tester) async {
      await pumpFresh(tester);
      expect(find.byType(OnboardingScreen), findsOneWidget);
      expect(find.text(_en[0]), findsOneWidget);
      expect(find.text('Skip'), findsOneWidget);
      expect(find.text('Next'), findsOneWidget);
      expect(find.text("Let's start"), findsNothing);
      expect(find.byType(AppNavBar), findsNothing);
      expect(find.byType(SignInScreen), findsNothing);
    });

    testWidgets('Next walks the three steps; the last says Get started, which opens sign-in and is remembered', (
      tester,
    ) async {
      await pumpFresh(tester);
      await tapNext(tester);
      expect(find.text(_en[1]), findsOneWidget);
      await tapNext(tester);
      expect(find.text(_en[2]), findsOneWidget);
      expect(find.text('Next'), findsNothing);
      await tester.tap(find.text("Let's start"));
      await tester.pumpAndSettle();
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(find.byType(OnboardingScreen), findsNothing);
      expect(await seen(tester), 'yes');
    });

    testWidgets('Skip on step 1 opens sign-in and is remembered; the next launch goes straight to sign-in', (
      tester,
    ) async {
      await pumpFresh(tester);
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(await seen(tester), 'yes');

      // The app opened again on the same phone: the stored answer is read, the introduction is not shown.
      await tester.pumpWidget(const SizedBox());
      await pumpFresh(tester);
      expect(find.byType(OnboardingScreen), findsNothing);
      expect(find.byType(SignInScreen), findsOneWidget);
    });

    testWidgets('a swipe moves between steps too; the dots tell TalkBack where you are', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpFresh(tester);
      expect(find.bySemanticsLabel('Step 1 of 3'), findsOneWidget);
      await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
      await tester.pumpAndSettle();
      expect(find.text(_en[1]), findsOneWidget);
      expect(find.bySemanticsLabel('Step 2 of 3'), findsOneWidget);
      // the step's heading is read as a heading
      expect(tester.getSemantics(find.text(_en[1])), isSemantics(label: _en[1], isHeader: true));
      semantics.dispose();
    });

    testWidgets('the steps are bubbles, filled up to the current one', (tester) async {
      await pumpFresh(tester);
      expect(_filled(tester), [true, false, false]);
      await tapNext(tester);
      expect(_filled(tester), [true, true, false]);
      await tapNext(tester);
      expect(_filled(tester), [true, true, true]);
    });
  });

  group('signed in without a target', () {
    testWidgets('the introduction, then the target picker (not sign-in)', (tester) async {
      await pumpFresh(tester, token: 'test-token');
      expect(find.byType(OnboardingScreen), findsOneWidget);
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(find.byType(TargetScreen), findsOneWidget);
    });

    testWidgets('with a target already chosen (a phone updated to this version): straight to Course home', (
      tester,
    ) async {
      await pumpFresh(tester, token: 'test-token', target: MemoryTargetStore('DU-A-bn'));
      expect(find.byType(OnboardingScreen), findsNothing);
      expect(find.byType(AppNavBar), findsOneWidget);
      // saved as seen, so signing out later (or an expired sign-in) goes straight to sign-in
      expect(await seen(tester), 'yes');
      final container = ProviderScope.containerOf(tester.element(find.byType(AppNavBar)));
      await container.read(sessionProvider.notifier).signOut();
      await tester.pumpAndSettle();
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(find.byType(OnboardingScreen), findsNothing);
    });
  });

  testWidgets('a failing introduction check counts as seen: sign-in, never stuck', (tester) async {
    await pumpApp(
      tester,
      token: null,
      onboarded: false,
      overrides: [onboardingProvider.overrideWith(_BrokenOnboarding.new)],
    );
    expect(find.byType(OnboardingScreen), findsNothing);
    expect(find.byType(SignInScreen), findsOneWidget);
  });

  testWidgets('an unreadable store counts as seen: sign-in, never stuck', (tester) async {
    final broken = _BrokenPrefs(read: true);
    addTearDown(broken.close);
    await pumpApp(tester, token: null, database: broken, onboarded: false, target: MemoryTargetStore());
    expect(find.byType(OnboardingScreen), findsNothing);
    expect(find.byType(SignInScreen), findsOneWidget);
  });

  testWidgets('a store that cannot save: Skip still leaves (it may show again next launch)', (tester) async {
    final broken = _BrokenPrefs(read: false);
    addTearDown(broken.close);
    await pumpApp(tester, token: null, database: broken, onboarded: false, target: MemoryTargetStore());
    expect(find.byType(OnboardingScreen), findsOneWidget);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('signing out later does not show it again: the stored answer survives sign-out', (tester) async {
    await pumpFresh(tester, token: 'test-token');
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.byType(TargetScreen), findsOneWidget);
    final container = ProviderScope.containerOf(tester.element(find.byType(TargetScreen)));
    await container.read(sessionProvider.notifier).signOut();
    await tester.pumpAndSettle();
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(await seen(tester), 'yes');
    // and the app opened again on this phone, signed out: still no introduction
    await tester.pumpWidget(const SizedBox());
    await pumpFresh(tester);
    expect(find.byType(OnboardingScreen), findsNothing);
    expect(find.byType(SignInScreen), findsOneWidget);
  });

  testWidgets('Bangla: the steps, the buttons and the dots with Bangla digits', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpFresh(tester, locale: const Locale('bn'));
    expect(find.text(_bn[0]), findsOneWidget);
    expect(find.text('বাদ দাও'), findsOneWidget);
    expect(find.bySemanticsLabel('ধাপ ১ / ৩'), findsOneWidget);
    await tester.tap(find.text('এরপর'));
    await tester.pumpAndSettle();
    expect(find.text(_bn[1]), findsOneWidget);
    await tester.tap(find.text('এরপর'));
    await tester.pumpAndSettle();
    expect(find.text(_bn[2]), findsOneWidget);
    expect(find.text('চলো শুরু করি'), findsOneWidget);
    semantics.dispose();
  });

  for (final locale in const [Locale('en'), Locale('bn')]) {
    for (final brightness in Brightness.values) {
      testWidgets('${brightness.name}, text scale 2.0 on 360 dp (${locale.languageCode}): every step, no overflow', (
        tester,
      ) async {
        await tester.runAsync(loadRealFonts); // what fits depends on the glyphs' real widths
        _phone(tester);
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        await pumpFresh(tester, locale: locale, textScale: 2);
        final titles = locale.languageCode == 'bn' ? _bn : _en;
        final next = locale.languageCode == 'bn' ? 'এরপর' : 'Next';
        for (var i = 0; i < 3; i++) {
          expect(tester.takeException(), isNull, reason: 'step ${i + 1}');
          expect(find.text(titles[i]), findsOneWidget);
          // the heading is on screen whole (scrolled into view if the large text pushes it down)
          await tester.ensureVisible(find.text(titles[i]));
          await tester.pumpAndSettle();
          final rect = tester.getRect(find.text(titles[i]));
          expect(rect.left >= 0 && rect.right <= 360 && rect.top >= 0 && rect.bottom <= 690, isTrue, reason: '$rect');
          expect(Theme.of(tester.element(find.text(titles[i]))).brightness, brightness);
          if (i < 2) {
            await tester.tap(find.text(next));
            await tester.pumpAndSettle();
          }
        }
        // the button stays a full tap target at the bottom of the screen
        final button = tester.getRect(find.byKey(const ValueKey('onboarding-next')));
        expect(button.height, greaterThanOrEqualTo(48));
        expect(button.bottom, lessThanOrEqualTo(690));
      });
    }
  }

  testWidgets('Reduce Motion: Next shows the next step on the very next frame', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = _ReducedMotion();
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await pumpFresh(tester);
    await tester.tap(find.text('Next'));
    await tester.pump();
    await tester.pump();
    expect(find.text(_en[1]), findsOneWidget);
    expect(_filled(tester), [true, true, false]);
  });

  group('redirect', () {
    const signedIn = AsyncData<Session>(SignedIn(user: testUser));
    const signedOut = AsyncData<Session>(SignedOut());
    const none = AsyncData<String?>(null);
    const chosen = AsyncData<String?>('DU-A-bn');
    const notSeen = AsyncData<bool>(false);
    const seenIt = AsyncData<bool>(true);

    test('not seen: signed out or without a target → the introduction, from anywhere but itself', () {
      for (final location in [Routes.launch, Routes.signIn, Routes.home, Routes.target]) {
        expect(appRedirect(signedOut, none, location, onboarded: notSeen), Routes.onboarding, reason: location);
        expect(appRedirect(signedIn, none, location, onboarded: notSeen), Routes.onboarding, reason: location);
      }
      expect(appRedirect(signedOut, none, Routes.onboarding, onboarded: notSeen), isNull);
    });

    test('seen: the introduction moves on (sign-in, the picker or home)', () {
      expect(appRedirect(signedOut, none, Routes.onboarding, onboarded: seenIt), Routes.signIn);
      expect(appRedirect(signedIn, none, Routes.onboarding, onboarded: seenIt), Routes.target);
      expect(appRedirect(signedIn, chosen, Routes.onboarding, onboarded: seenIt), Routes.home);
    });

    test('not seen but a target chosen: never the introduction', () {
      expect(appRedirect(signedIn, chosen, Routes.launch, onboarded: notSeen), Routes.home);
      expect(appRedirect(signedIn, chosen, Routes.papers, onboarded: notSeen), isNull);
    });

    test('a guest without a target, a failed launch check: the introduction too, as for anyone without one', () {
      expect(appRedirect(const AsyncData(GuestSession()), none, Routes.home, onboarded: notSeen), Routes.onboarding);
      final failed = AsyncError<Session>(StateError('x'), StackTrace.empty);
      expect(appRedirect(failed, none, Routes.signIn, onboarded: notSeen), Routes.onboarding);
      expect(appRedirect(failed, none, Routes.onboarding, onboarded: seenIt), Routes.signIn);
    });

    test('the launch check running, or the target being read, waits on the launch screen even when not seen', () {
      expect(appRedirect(const AsyncLoading(), none, Routes.onboarding, onboarded: notSeen), Routes.launch);
      expect(appRedirect(signedIn, const AsyncLoading(), Routes.onboarding, onboarded: notSeen), Routes.launch);
      expect(appRedirect(signedIn, const AsyncLoading(), Routes.onboarding, onboarded: seenIt), Routes.launch);
    });

    test('while it is read: wait on the launch screen', () {
      expect(appRedirect(signedOut, none, Routes.signIn, onboarded: const AsyncLoading()), Routes.launch);
      expect(appRedirect(signedOut, none, Routes.launch, onboarded: const AsyncLoading()), isNull);
    });
  });
}
