// F048: launch, sign in, the target picker and the sign-out dialog in the Campus365 web's look (D-045): the brand
// header, pill buttons, the one-shot rise (none under Reduce Motion), card choices with a step bar, and the danger
// sign-out button; EN and BN, light and dark, text scale 2.0 on a 360 dp phone.
import 'dart:async';
import 'dart:ui' show AccessibilityFeatures;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/router.dart';
import 'package:studyroom_course/app/routes.dart';
import 'package:studyroom_course/app/theme/tokens.dart';
import 'package:studyroom_course/core/api/campus365_api.dart';
import 'package:studyroom_course/core/widgets/app_card.dart';
import 'package:studyroom_course/core/widgets/brand_header.dart';
import 'package:studyroom_course/core/widgets/pill_button.dart';
import 'package:studyroom_course/core/widgets/rise.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/auth_fakes.dart';
import '../../helpers/papers_fakes.dart';

class _ReducedMotion implements AccessibilityFeatures {
  @override
  bool get disableAnimations => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => false;
}

Finder _gradientAround(Finder child) => find.ancestor(
  of: child,
  matching: find.byWidgetPredicate(
    (w) => w is DecoratedBox && w.decoration is BoxDecoration && (w.decoration as BoxDecoration).gradient != null,
  ),
);

void _darkMode(WidgetTester tester) {
  tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
  addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
}

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(360, 690);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  late FakeCampus365Api api;
  late MemoryTokenStore tokens;

  setUp(() {
    api = FakeCampus365Api();
    tokens = MemoryTokenStore();
  });

  Future<void> pumpSignedOut(WidgetTester tester, {Locale locale = const Locale('en'), double textScale = 1}) =>
      pumpApp(tester, locale: locale, api: api, tokens: tokens, textScale: textScale);

  group('sign in', () {
    for (final (locale, eyebrow, tagline, title) in const [
      (
        Locale('en'),
        'Campus365 · University admission prep',
        'Real past papers, timed like the exam.',
        'Admission Aid',
      ),
      (
        Locale('bn'),
        'Campus365 · বিশ্ববিদ্যালয় ভর্তি প্রস্তুতি',
        'আসল বিগত প্রশ্ন, পরীক্ষার মতোই সময় ধরে।',
        'Admission Aid',
      ),
    ]) {
      testWidgets('the brand header (${locale.languageCode}): eyebrow, the title as a heading, the tagline', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        await pumpSignedOut(tester, locale: locale);
        expect(find.byType(BrandHeader), findsOneWidget);
        expect(find.text(eyebrow), findsOneWidget);
        expect(find.text(tagline), findsOneWidget);
        expect(tester.getSemantics(find.text(title)), matchesSemantics(label: title, isHeader: true));
        expect(_gradientAround(find.text(title)), findsWidgets);
        semantics.dispose();
      });
    }

    testWidgets('the header turns the status bar icons white', (tester) async {
      await pumpSignedOut(tester);
      final region = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
        find.descendant(of: find.byType(BrandHeader), matching: find.byType(AnnotatedRegion<SystemUiOverlayStyle>)),
      );
      expect(region.value, SystemUiOverlayStyle.light);
    });

    testWidgets('Sign in is the gradient pill; Try the demo the outlined one', (tester) async {
      await pumpSignedOut(tester);
      expect(_gradientAround(find.widgetWithText(FilledButton, 'Sign in')), findsWidgets);
      expect(_gradientAround(find.widgetWithText(OutlinedButton, 'Try the demo')), findsNothing);
      for (final button in [find.byType(FilledButton), find.byType(OutlinedButton)]) {
        expect(tester.getSize(button).height, greaterThanOrEqualTo(AppSizes.buttonHeight));
        expect(tester.widget<ButtonStyleButton>(button).style?.shape?.resolve({}), isA<StadiumBorder>());
      }
    });

    testWidgets('while signing in the button says so in words, keeps its colours and takes no second tap', (
      tester,
    ) async {
      final login = Completer<String>();
      api.onLogin = () => login.future;
      await pumpSignedOut(tester);
      await tester.enterText(find.widgetWithText(TextFormField, 'Email'), testEmail);
      await tester.enterText(find.widgetWithText(TextFormField, 'Password'), testPassword);
      await tester.tap(find.text('Sign in'));
      await tester.pump();
      expect(find.text('Signing in'), findsOneWidget);
      expect(
        find.descendant(of: find.byType(FilledButton), matching: find.byType(CircularProgressIndicator)),
        findsOne,
      );
      expect(_gradientAround(find.byType(FilledButton)), findsWidgets);
      await tester.tap(find.byType(FilledButton));
      login.complete('test-token');
      await tester.pumpAndSettle();
      expect(api.calls.where((c) => c == 'login'), hasLength(1));
    });

    List<double> riseOpacities(WidgetTester tester) => [
      for (final e in find.descendant(of: find.byType(Rise), matching: find.byType(FadeTransition)).evaluate())
        (e.widget as FadeTransition).opacity.value,
    ];

    testWidgets('the form rises in once; it can be typed in and TalkBack reads it while rising', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpApp(tester, api: api, tokens: tokens, settle: false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final opacities = riseOpacities(tester);
      expect(opacities, isNotEmpty);
      expect(opacities.any((o) => o < 1), isTrue, reason: 'still rising');
      // Mid-rise: the fields take input, and the buttons are already in the semantics tree.
      await tester.enterText(find.widgetWithText(TextFormField, 'Email'), testEmail);
      await tester.pump();
      expect(find.text(testEmail), findsOneWidget);
      expect(find.bySemanticsLabel('Try the demo'), findsOneWidget);
      expect(find.bySemanticsLabel('Sign in'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(riseOpacities(tester).every((o) => o == 1), isTrue);
      expect(tester.hasRunningAnimations, isFalse, reason: 'nothing keeps animating');
      semantics.dispose();
    });

    testWidgets('Reduce Motion: everything is in place on the first frame', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = _ReducedMotion();
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await pumpApp(tester, api: api, tokens: tokens, settle: false);
      // Wait for the sign-in screen itself (the launch check runs first), then read its first frame.
      for (var i = 0; i < 20 && find.byType(Rise).evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      final opacities = riseOpacities(tester);
      expect(opacities, isNotEmpty);
      expect(opacities.every((o) => o == 1), isTrue);
      for (final e in find.descendant(of: find.byType(Rise), matching: find.byType(Transform)).evaluate()) {
        expect((e.widget as Transform).transform.getTranslation().y, 0);
      }
    });

    for (final (brightness, icons) in const [
      (Brightness.light, SystemUiOverlayStyle.dark),
      (Brightness.dark, SystemUiOverlayStyle.light),
    ]) {
      testWidgets('${brightness.name}: scrolled, a ground strip behind the status bar with icons that read on it', (
        tester,
      ) async {
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        _phone(tester);
        tester.view.padding = const FakeViewPadding(top: 24);
        await pumpSignedOut(tester, textScale: 2);
        SystemUiOverlayStyle? statusBar() => tester.layers.first.find<SystemUiOverlayStyle>(const Offset(180, 12));
        expect(statusBar(), SystemUiOverlayStyle.light, reason: 'on the gradient header');
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -400));
        await tester.pumpAndSettle();
        expect(statusBar(), icons, reason: 'on the ground');
        await tester.drag(find.byType(Scrollable).first, const Offset(0, 2000));
        await tester.pumpAndSettle();
        expect(statusBar(), SystemUiOverlayStyle.light, reason: 'back on the header');
      });
    }

    for (final locale in const [Locale('en'), Locale('bn')]) {
      testWidgets('dark, text scale 2.0 on 360 dp (${locale.languageCode}): no overflow, dark ground', (tester) async {
        _darkMode(tester);
        _phone(tester);
        await pumpSignedOut(tester, locale: locale, textScale: 2);
        expect(tester.takeException(), isNull);
        final scaffold = tester.element(find.byType(Scaffold).first);
        expect(Theme.of(scaffold).scaffoldBackgroundColor, AppPalette.groundDark);
        final material = tester.widget<Material>(
          find.descendant(of: find.byType(Scaffold).first, matching: find.byType(Material)).first,
        );
        expect(material.color, AppPalette.groundDark);
        expect(Theme.of(tester.element(find.byType(BrandHeader))).brightness, Brightness.dark);
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('launch', () {
    testWidgets('the brand gradient with the badge, the title and a white spinner', (tester) async {
      final me = Completer<Campus365User>();
      api.meByToken = {'test-token': () => me.future};
      tokens.token = 'test-token';
      await pumpAppNoSettle(tester, api: api, tokens: tokens);
      expect(find.bySemanticsLabel('Checking your sign-in'), findsOneWidget);
      expect(find.byType(BrandBadge), findsOneWidget);
      expect(_gradientAround(find.text('Admission Aid')), findsOneWidget);
      final spinner = tester.widget<CircularProgressIndicator>(find.byType(CircularProgressIndicator));
      expect(spinner.color, Colors.white);
      me.complete(testUser);
      await tester.pumpAndSettle();
    });
  });

  group('target picker', () {
    late MemoryTargetStore target;
    late FakePapersRepository papers;

    setUp(() {
      target = MemoryTargetStore();
      papers = FakePapersRepository();
    });

    int filledSteps(WidgetTester tester) => find
        .byWidgetPredicate((w) => w is AnimatedContainer && (w.decoration as BoxDecoration?)?.gradient != null)
        .evaluate()
        .length;

    Future<void> tapText(WidgetTester tester, String text) async {
      await tester.ensureVisible(find.text(text));
      await tester.pump();
      await tester.tap(find.text(text));
      await tester.pumpAndSettle();
    }

    testWidgets('each choice is a card with an icon; the step bar fills as you go', (tester) async {
      await pumpApp(tester, target: target, papers: papers);
      expect(find.ancestor(of: find.text('DU'), matching: find.byType(AppCard)), findsOneWidget);
      expect(find.byIcon(Icons.account_balance_rounded), findsWidgets);
      expect(filledSteps(tester), 1);
      await tapText(tester, 'DU');
      expect(find.byIcon(Icons.layers_rounded), findsWidgets);
      expect(filledSteps(tester), 2);
      await tapText(tester, 'Unit A');
      expect(find.byIcon(Icons.translate_rounded), findsWidgets);
      expect(filledSteps(tester), 3);
    });

    testWidgets('the current target is the highlighted card, with a labelled check', (tester) async {
      target.courseId = 'DU-A-bn';
      await pumpApp(tester, target: target, papers: papers);
      await tester.pumpAndSettle();
      // From Course home, the picker opened again (as Settings → Change target does).
      final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
      unawaited(container.read(routerProvider).push(Routes.target));
      await tester.pumpAndSettle();
      final du = tester.widget<AppCard>(find.ancestor(of: find.text('DU'), matching: find.byType(AppCard)));
      expect(du.highlighted, isTrue);
      expect(find.bySemanticsLabel(RegExp('Current target')), findsOneWidget);
    });

    for (final locale in const [Locale('en'), Locale('bn')]) {
      testWidgets('dark, text scale 2.0 on 360 dp (${locale.languageCode}): every step without overflow', (
        tester,
      ) async {
        _darkMode(tester);
        _phone(tester);
        await pumpApp(tester, locale: locale, textScale: 2, target: target, papers: papers);
        expect(tester.takeException(), isNull);
        await tapText(tester, 'DU');
        expect(tester.takeException(), isNull);
        await tapText(tester, locale.languageCode == 'bn' ? 'A ইউনিট' : 'Unit A');
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('sign-out dialog', () {
    for (final locale in const [Locale('en'), Locale('bn')]) {
      testWidgets('an icon and the danger-coloured Sign out (${locale.languageCode}, dark, text x2.0)', (tester) async {
        _darkMode(tester);
        _phone(tester);
        tokens.token = 'test-token';
        await pumpSignedOut(tester, locale: locale, textScale: 2);
        final label = locale.languageCode == 'bn' ? 'সাইন আউট' : 'Sign out';
        await tester.tap(find.byTooltip(label));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.descendant(of: find.byType(AlertDialog), matching: find.byIcon(Icons.logout_rounded)), findsOne);
        final button = tester.widget<FilledButton>(
          find.descendant(of: find.byType(AlertDialog), matching: find.byType(FilledButton)),
        );
        final scheme = Theme.of(tester.element(find.byType(AlertDialog))).colorScheme;
        expect(button.style?.backgroundColor?.resolve({}), scheme.error);
        expect(button.style?.foregroundColor?.resolve({}), scheme.onError);
      });
    }
  });

  group('Redesign 2.0 (F091)', () {
    double logoScale(WidgetTester tester) => tester
        .widget<Transform>(
          find.descendant(of: find.byKey(const ValueKey('launch-logo')), matching: find.byType(Transform)).first,
        )
        .transform
        .storage[0]; // the x scale (z stays 1)

    testWidgets('launch: the logo pops in with the spring and settles at full size', (tester) async {
      final me = Completer<Campus365User>();
      api.meByToken = {'test-token': () => me.future};
      tokens.token = 'test-token';
      await pumpAppNoSettle(tester, api: api, tokens: tokens);
      expect(logoScale(tester), lessThan(1));
      await tester.pump(AppDurations.lift);
      expect(logoScale(tester), closeTo(1, 0.001));
      me.complete(testUser);
      await tester.pumpAndSettle();
    });

    testWidgets('launch, Reduce Motion: the logo is at full size on the first frame', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = _ReducedMotion();
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      final me = Completer<Campus365User>();
      api.meByToken = {'test-token': () => me.future};
      tokens.token = 'test-token';
      await pumpAppNoSettle(tester, api: api, tokens: tokens);
      expect(logoScale(tester), closeTo(1, 0.001));
      me.complete(testUser);
      await tester.pumpAndSettle();
    });

    for (final (locale, note) in const [
      (Locale('en'), 'Your password goes only to Campus365. Admission Aid never stores it.'),
      (Locale('bn'), 'আপনার পাসওয়ার্ড শুধু Campus365-এ যায়। Admission Aid এটি কখনো সংরক্ষণ করে না।'),
    ]) {
      testWidgets('sign in (${locale.languageCode}): where the password goes, under the button', (tester) async {
        await pumpSignedOut(tester, locale: locale);
        expect(find.text(note), findsOneWidget);
        final button = tester.getRect(find.byType(PillButton).first);
        expect(tester.getRect(find.text(note)).top, greaterThan(button.bottom));
      });
    }

    for (final (locale, hint) in const [
      (Locale('en'), 'You can change it any time in Settings.'),
      (Locale('bn'), 'সেটিংস থেকে যেকোনো সময় বদলাতে পারবেন।'),
    ]) {
      testWidgets(
        'target (${locale.languageCode}): the hint on first run only; the current card has a gradient badge',
        (tester) async {
          final target = MemoryTargetStore();
          await pumpApp(tester, locale: locale, target: target, papers: FakePapersRepository());
          expect(find.text(hint), findsOneWidget); // first run
          await tester.tap(find.text('DU'));
          await tester.pumpAndSettle();
          expect(find.text(hint), findsOneWidget); // every step of it
          target.courseId = 'DU-A-bn';
          await tester.pumpWidget(const SizedBox());
          await pumpApp(tester, locale: locale, target: target, papers: FakePapersRepository());
          final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
          unawaited(container.read(routerProvider).push(Routes.target));
          await tester.pumpAndSettle();
          expect(find.text(hint), findsNothing); // opened again from Course home, as Settings does
          final badge = find.descendant(
            of: find.ancestor(of: find.text('DU'), matching: find.byType(AppCard)),
            matching: find.byWidgetPredicate(
              (w) => w is AnimatedContainer && (w.decoration as BoxDecoration?)?.gradient != null,
            ),
          );
          expect(badge, findsOneWidget);
          expect(tester.getSize(badge), const Size(48, 48));
        },
      );
    }
  });
}
