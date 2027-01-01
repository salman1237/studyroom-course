// F048, F109: the look of launch, sign in, the target picker and the sign-out question: the sheet with its bubbles, the
// pen's button, 365 filling in once (at once under Reduce Motion), covers, letters and pictures to choose from, the
// danger-coloured Sign out; EN and BN, light and dark, text scale 2.0 on a 360 dp phone.
import 'dart:async';
import 'dart:ui' show AccessibilityFeatures;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/router.dart';
import 'package:studyroom_course/app/routes.dart';
import 'package:studyroom_course/app/theme/tokens.dart';
import 'package:studyroom_course/core/api/campus365_api.dart';
import 'package:studyroom_course/core/widgets/brand_badge.dart';
import 'package:studyroom_course/core/widgets/pill_button.dart';
import 'package:studyroom_course/core/widgets/option_bubble.dart';
import 'package:studyroom_course/core/widgets/sheet_hero.dart';
import 'package:studyroom_course/core/bubbles/bubble_field.dart';
import 'package:studyroom_course/core/bubbles/bubble_wall.dart';
import 'package:studyroom_course/app/theme/sheet.dart';
import 'package:flutter/foundation.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/auth_fakes.dart';
import '../../helpers/papers_fakes.dart';

class _ReducedMotion implements AccessibilityFeatures {
  @override
  bool get disableAnimations => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => false;
}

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

  /// How far the 365 on the sheet has filled in, 0..1.
  double progress(WidgetTester tester) => tester
      .widgetList<CustomPaint>(find.descendant(of: find.byType(BubbleField), matching: find.byType(CustomPaint)))
      .map((p) => p.painter)
      .whereType<BubblePainter>()
      .first
      .progress;

  Future<void> pumpSignedOut(WidgetTester tester, {Locale locale = const Locale('en'), double textScale = 1}) =>
      pumpApp(tester, locale: locale, api: api, tokens: tokens, textScale: textScale);

  group('sign in', () {
    for (final (locale, title, line) in const [
      (Locale('en'), 'Come on in', 'With your Campus365 account'),
      (Locale('bn'), 'ঢুকে পড়ো', 'তোমার Campus365 অ্যাকাউন্ট দিয়ে'),
    ]) {
      testWidgets('the sheet (${locale.languageCode}): 365 in bubbles, a heading and whose account it is', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        await pumpSignedOut(tester, locale: locale);
        final sheet = find.byType(SheetHero);
        expect(find.descendant(of: sheet, matching: find.byType(BubbleField)), findsOneWidget);
        expect(find.descendant(of: sheet, matching: find.text(line)), findsOneWidget);
        expect(tester.getSemantics(find.text(title)), matchesSemantics(label: title, isHeader: true));
        semantics.dispose();
      });
    }

    testWidgets('Sign in is filled with the pen; looking around first is outlined', (tester) async {
      await pumpSignedOut(tester);
      final pen = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Sign in')).style;
      expect(pen?.backgroundColor?.resolve({}), PenColors.body);
      expect(find.widgetWithText(OutlinedButton, 'Look around first'), findsOneWidget);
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
      final busy = tester.widget<FilledButton>(find.byType(FilledButton)).style;
      expect(busy?.backgroundColor?.resolve({WidgetState.disabled}), PenColors.body);
      await tester.tap(find.byType(FilledButton));
      login.complete('test-token');
      await tester.pumpAndSettle();
      expect(api.calls.where((c) => c == 'login'), hasLength(1));
    });

    testWidgets('365 fills in once; meanwhile the fields take input and TalkBack reads the buttons', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpApp(tester, api: api, tokens: tokens, settle: false);
      for (var i = 0; i < 20 && find.byType(TextFormField).evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      await tester.pump(const Duration(milliseconds: 100));
      expect(progress(tester), lessThan(1), reason: 'still filling');
      await tester.enterText(find.widgetWithText(TextFormField, 'Email'), testEmail);
      await tester.pump();
      expect(find.text(testEmail), findsOneWidget);
      expect(find.bySemanticsLabel('Look around first'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(progress(tester), 1);
      semantics.dispose();
    });

    testWidgets('Reduce Motion: 365 is written on the first frame', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = _ReducedMotion();
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await pumpApp(tester, api: api, tokens: tokens, settle: false);
      for (var i = 0; i < 20 && find.byType(TextFormField).evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      expect(progress(tester), 1);
    });

    for (final (brightness, icons) in const [
      (Brightness.light, Brightness.dark),
      (Brightness.dark, Brightness.light),
    ]) {
      testWidgets(
        '${brightness.name}: the status bar icons read on the sheet, and on the strip that stays when scrolled',
        (tester) async {
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
          _phone(tester);
          tester.view.padding = const FakeViewPadding(top: 24);
          await pumpSignedOut(tester, textScale: 2);
          Brightness? statusBar() =>
              tester.layers.first.find<SystemUiOverlayStyle>(const Offset(180, 12))?.statusBarIconBrightness;
          expect(statusBar(), icons, reason: 'on the sheet');
          await tester.drag(find.byType(Scrollable).first, const Offset(0, -400));
          await tester.pumpAndSettle();
          expect(statusBar(), icons, reason: 'scrolled');
          await tester.drag(find.byType(Scrollable).first, const Offset(0, 2000));
          await tester.pumpAndSettle();
          expect(statusBar(), icons, reason: 'back on the sheet');
        },
      );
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
        expect(Theme.of(tester.element(find.byType(SheetHero))).brightness, Brightness.dark);
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('launch', () {
    testWidgets("the student's sheet covered in bubbles, with the logo and the app's name", (tester) async {
      final me = Completer<Campus365User>();
      api.meByToken = {'test-token': () => me.future};
      tokens.token = 'test-token';
      await pumpAppNoSettle(tester, api: api, tokens: tokens);
      expect(find.bySemanticsLabel('Checking your sign-in'), findsOneWidget);
      expect(find.byType(BrandBadge), findsOneWidget);
      expect(find.byType(BubbleWall), findsOneWidget);
      expect(find.descendant(of: find.byType(SheetHero), matching: find.text('Admission Aid')), findsOneWidget);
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

    Future<void> tapText(WidgetTester tester, String text) async {
      await tester.ensureVisible(find.text(text));
      await tester.pump();
      await tester.tap(find.text(text));
      await tester.pumpAndSettle();
    }

    testWidgets('a university is a cover with its name in bubbles, a unit its letter, a version its picture', (
      tester,
    ) async {
      await pumpApp(tester, target: target, papers: papers);
      final cover = find.byKey(const ValueKey('target-DU'));
      expect(
        find.descendant(
          of: cover,
          matching: find.byWidgetPredicate(
            (w) => w is BubbleField && listEquals(w.rows, writeBubbles('DU', width: 24)),
          ),
        ),
        findsOneWidget,
      );
      await tapText(tester, 'DU');
      final unit = find.byKey(const ValueKey('target-unit-A'));
      expect(tester.widget<OptionBubble>(find.descendant(of: unit, matching: find.byType(OptionBubble))).label, 'A');
      await tapText(tester, 'Unit A');
      expect(find.byType(BubbleField), findsNWidgets(2), reason: 'one picture for each version');
    });

    testWidgets("the student's own target: said in words on the cover, the unit's bubble filled, the version marked", (
      tester,
    ) async {
      target.courseId = 'DU-A-bn';
      await pumpApp(tester, target: target, papers: papers);
      // From Course home, the picker opened again (as Profile's Change target does).
      final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
      unawaited(container.read(routerProvider).push(Routes.target));
      await tester.pumpAndSettle();
      final cover = find.byKey(const ValueKey('target-DU'));
      expect(find.descendant(of: cover, matching: find.text('Current')), findsOneWidget);
      await tester.tap(cover);
      await tester.pumpAndSettle();
      bool filled(String unit) => tester
          .widget<OptionBubble>(
            find.descendant(of: find.byKey(ValueKey('target-unit-$unit')), matching: find.byType(OptionBubble)),
          )
          .filled;
      expect((filled('A'), filled('B')), (true, false));
      expect(find.text('Current'), findsOneWidget);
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

  group('sign-out question', () {
    for (final locale in const [Locale('en'), Locale('bn')]) {
      testWidgets('a sheet with a danger-coloured Sign out (${locale.languageCode}, dark, text x2.0)', (tester) async {
        _darkMode(tester);
        _phone(tester);
        tokens.token = 'test-token';
        await pumpSignedOut(tester, locale: locale, textScale: 2);
        final bn = locale.languageCode == 'bn';
        await tapSignOut(tester, bn: bn);
        expect(tester.takeException(), isNull);
        final yes = find.byKey(const ValueKey('ask-yes'));
        final button = tester.widget<FilledButton>(find.descendant(of: yes, matching: find.byType(FilledButton)));
        expect(button.style?.backgroundColor?.resolve({}), AnswerColors.dark.wrongFill);
        expect(button.style?.foregroundColor?.resolve({}), AnswerColors.dark.onFill);
        expect(find.descendant(of: yes, matching: find.text(bn ? 'সাইন আউট' : 'Sign out')), findsOneWidget);
        for (final answer in [yes, find.byKey(const ValueKey('ask-no'))]) {
          expect(answer.hitTestable(), findsOneWidget, reason: 'in reach without scrolling');
          expect(tester.getSize(answer).height, greaterThanOrEqualTo(48));
        }
      });
    }
  });

  group('words that help', () {
    for (final (locale, note) in const [
      (Locale('en'), 'Your password goes only to Campus365. It is not kept here.'),
      (Locale('bn'), 'পাসওয়ার্ড শুধু Campus365-এ যায়, এখানে রাখা হয় না।'),
    ]) {
      testWidgets('sign in (${locale.languageCode}): where the password goes, under the button', (tester) async {
        await pumpSignedOut(tester, locale: locale);
        expect(find.text(note), findsOneWidget);
        final button = tester.getRect(find.byType(PillButton).first);
        expect(tester.getRect(find.text(note)).top, greaterThan(button.bottom));
      });
    }

    for (final (locale, hint) in const [
      (Locale('en'), 'You can change it at any time'),
      (Locale('bn'), 'পরে যেকোনো সময় বদলাতে পারবে'),
    ]) {
      testWidgets('target (${locale.languageCode}): the hint on first run only', (tester) async {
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
      });
    }
  });
}
