// F030: sign-in screen, Try the demo with the Demo badge, launch routing and sign out, in EN and BN, through the real
// router and session with a fake Campus365 API (no real server is called).
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/nav_bar.dart';
import 'package:studyroom_course/app/theme/icons.dart';
import 'package:studyroom_course/core/api/campus365_api.dart';
import 'package:studyroom_course/core/config/app_config.dart';
import 'package:studyroom_course/core/widgets/demo_badge.dart';
import 'package:studyroom_course/core/widgets/nav_row.dart';
import 'package:studyroom_course/features/course_home/presentation/course_home_screen.dart';
import 'package:studyroom_course/features/onboarding/presentation/target_screen.dart';
import 'package:studyroom_course/features/profile/presentation/profile_screen.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/auth_fakes.dart';

Finder field(String label) => find.widgetWithText(TextFormField, label);
Finder navLabel(String label) => find.descendant(of: find.byType(AppNavBar), matching: find.text(label));

Future<void> fillIn(WidgetTester tester, {String email = testEmail, String password = testPassword}) async {
  await tester.enterText(field('Email'), email);
  await tester.enterText(field('Password'), password);
}

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text));
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

void main() {
  late FakeCampus365Api api;
  late MemoryTokenStore tokens;

  setUp(() {
    api = FakeCampus365Api();
    tokens = MemoryTokenStore();
  });

  Future<void> pumpSignedOut(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    AppConfig config = testConfig,
  }) => pumpApp(tester, locale: locale, api: api, tokens: tokens, config: config);

  group('sign-in screen', () {
    testWidgets('English: fields, Sign in and Try the demo; no tabs before signing in', (tester) async {
      await pumpSignedOut(tester);
      expect(find.text('With your Campus365 account'), findsOneWidget);
      expect(field('Email'), findsOneWidget);
      expect(field('Password'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'Look around first'), findsOneWidget);
      expect(find.byType(AppNavBar), findsNothing);
      expect(api.calls, isEmpty);
    });

    testWidgets('Bangla: the same screen in Bangla', (tester) async {
      await pumpSignedOut(tester, locale: const Locale('bn'));
      expect(find.text('তোমার Campus365 অ্যাকাউন্ট দিয়ে'), findsOneWidget);
      expect(field('ইমেইল'), findsOneWidget);
      expect(field('পাসওয়ার্ড'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'সাইন ইন'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'আগে একটু ঘুরে দেখি'), findsOneWidget);
      expect(find.text('Sign in'), findsNothing);
    });

    testWidgets('the password is hidden until shown', (tester) async {
      await pumpSignedOut(tester);
      EditableText password() =>
          tester.widget(find.descendant(of: field('Password'), matching: find.byType(EditableText)));
      expect(password().obscureText, isTrue);
      await tester.tap(find.byTooltip('Show password'));
      await tester.pump();
      expect(password().obscureText, isFalse);
    });

    testWidgets('empty or invalid fields are explained and nothing is sent', (tester) async {
      await pumpSignedOut(tester);
      await tapText(tester, 'Sign in');
      expect(find.text('Type your email.'), findsOneWidget);
      expect(find.text('Type your password.'), findsOneWidget);
      await fillIn(tester, email: 'not-an-email', password: '12345');
      await tapText(tester, 'Sign in');
      expect(find.text('Type a valid email address.'), findsOneWidget);
      expect(find.text('Password must be 6 to 100 characters.'), findsOneWidget);
      expect(api.calls, isEmpty);
    });

    testWidgets('Bangla validation messages', (tester) async {
      await pumpSignedOut(tester, locale: const Locale('bn'));
      await tapText(tester, 'সাইন ইন');
      expect(find.text('তোমার ইমেইল লেখো।'), findsOneWidget);
      expect(find.text('তোমার পাসওয়ার্ড লেখো।'), findsOneWidget);
    });

    testWidgets('signing in stores the token and asks for the target (a fresh sign-in chooses); no Demo badge', (
      tester,
    ) async {
      await pumpSignedOut(tester);
      await fillIn(tester, email: '  $testEmail ');
      await tapText(tester, 'Sign in');
      expect(find.byType(TargetScreen), findsOneWidget);
      expect(tokens.token, 'test-token');
      expect(api.calls, ['login', 'me test-token']);
      expect(api.logins, [(testEmail, testPassword)]); // the email is trimmed; the password is sent as typed
      expect(find.byType(DemoBadge), findsNothing);
    });

    testWidgets('while signing in the button shows progress and the fields are locked', (tester) async {
      final login = Completer<String>();
      api.onLogin = () => login.future;
      await pumpSignedOut(tester);
      await fillIn(tester);
      await tester.tap(find.text('Sign in'));
      await tester.pump();
      expect(find.bySemanticsLabel('Signing in'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
      expect(tester.widget<TextFormField>(field('Email')).enabled, isFalse);
      await tester.tap(find.byType(FilledButton));
      login.complete('test-token');
      await tester.pumpAndSettle();
      expect(api.calls.where((c) => c == 'login'), hasLength(1));
      expect(find.byType(TargetScreen), findsOneWidget);
    });

    for (final (error, en, bn) in const [
      (Campus365InvalidCredentials('login', 401), "Email or password doesn't match.", 'ইমেইল বা পাসওয়ার্ড মিলছে না।'),
      (
        Campus365Unavailable('login'),
        "Campus365 can't be reached. Check your internet and try again.",
        'Campus365-এ সংযোগ হচ্ছে না। ইন্টারনেট দেখে আবার চেষ্টা করো।',
      ),
      (
        Campus365Unavailable('login', 503),
        "Campus365 isn't answering right now. Try again in a few minutes.",
        'Campus365 এখন সাড়া দিচ্ছে না। কয়েক মিনিট পরে আবার চেষ্টা করো।',
      ),
      (
        Campus365ShapeError('login', 200),
        "Sign-in didn't work. Try again later.",
        'সাইন ইন হলো না। একটু পরে আবার চেষ্টা করো।',
      ),
    ]) {
      for (final (locale, message) in [(const Locale('en'), en), (const Locale('bn'), bn)]) {
        testWidgets('${error.runtimeType}: a clear message (${locale.languageCode}), still signed out', (tester) async {
          api.onLogin = () async => throw error;
          await pumpSignedOut(tester, locale: locale);
          await tester.enterText(find.byType(TextFormField).first, testEmail);
          await tester.enterText(find.byType(TextFormField).last, testPassword);
          await tester.tap(find.byType(FilledButton));
          await tester.pumpAndSettle();
          expect(find.text(message), findsOneWidget);
          expect(find.byIcon(AppIcons.error), findsOneWidget); // icon + words, not colour alone
          expect(find.byType(AppNavBar), findsNothing);
          expect(tokens.token, isNull);
        });
      }
    }

    testWidgets('only a successful sign-in offers to save the password (autofill)', (tester) async {
      final commits = <Object?>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.textInput, (call) async {
        if (call.method == 'TextInput.finishAutofillContext') commits.add(call.arguments);
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.textInput, null));

      api.onLogin = () async => throw const Campus365InvalidCredentials('login', 401);
      await pumpSignedOut(tester);
      await fillIn(tester);
      await tapText(tester, 'Sign in'); // refused: nothing to save
      await fillIn(tester);
      await tapText(tester, 'Look around first'); // leaving the screen: nothing to save either
      expect(commits, isNot(contains(true)));
      await tapSignOut(tester);

      commits.clear();
      api.onLogin = () async => 'test-token';
      await fillIn(tester);
      await tapText(tester, 'Sign in');
      expect(commits.first, true);
    });

    testWidgets('wrong credentials clear the password but keep the email', (tester) async {
      api.onLogin = () async => throw const Campus365InvalidCredentials('login', 401);
      await pumpSignedOut(tester);
      await fillIn(tester);
      await tapText(tester, 'Sign in');
      expect(find.text(testEmail), findsOneWidget);
      expect(find.text(testPassword), findsNothing);
    });

    for (final locale in const [Locale('en'), Locale('bn')]) {
      testWidgets('no overflow at text scale 2.0 on 360x690 (${locale.languageCode})', (tester) async {
        tester.view.physicalSize = const Size(360, 690);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        api.onLogin = () async => throw const Campus365Unavailable('login');
        await pumpApp(tester, locale: locale, textScale: 2, api: api, tokens: tokens);
        await tester.enterText(find.byType(TextFormField).first, testEmail);
        await tester.enterText(find.byType(TextFormField).last, testPassword);
        await tester.ensureVisible(find.byType(FilledButton));
        await tester.tap(find.byType(FilledButton));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('Try the demo (FR-1.2)', () {
    testWidgets('opens Course home with the Demo badge on every tab, without Campus365', (tester) async {
      await pumpSignedOut(tester);
      await tapText(tester, 'Look around first');
      expect(find.byType(CourseHomeScreen), findsOneWidget);
      for (final tab in ['Papers', 'Practice', 'Progress', 'Home']) {
        await tester.tap(navLabel(tab));
        await tester.pumpAndSettle();
        expect(find.byType(DemoBadge), findsOneWidget, reason: tab);
        expect(find.text('Demo'), findsOneWidget, reason: tab);
      }
      expect(find.bySemanticsLabel('Demo mode'), findsWidgets);
      expect(api.calls, isEmpty);
    });

    testWidgets('the badge is in Bangla in Bangla', (tester) async {
      await pumpSignedOut(tester, locale: const Locale('bn'));
      await tapText(tester, 'আগে একটু ঘুরে দেখি');
      expect(find.text('ডেমো'), findsOneWidget);
    });

    testWidgets('no Try the demo without DEMO_MODE', (tester) async {
      await pumpSignedOut(
        tester,
        config: const AppConfig(courseApiBase: 'x', c365ApiBase: 'y', demoMode: false),
      );
      expect(find.text('Look around first'), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
    });

    testWidgets('Leave the demo returns to sign-in without asking', (tester) async {
      await pumpSignedOut(tester);
      await tapText(tester, 'Look around first');
      await tapSignOut(tester);
      expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
      expect(find.byType(DemoBadge), findsNothing);
    });
  });

  group('launch (FR-1.3)', () {
    testWidgets('a valid stored token opens Course home', (tester) async {
      tokens.token = 'test-token';
      await pumpSignedOut(tester);
      expect(find.byType(CourseHomeScreen), findsOneWidget);
      expect(api.calls, ['me test-token']);
    });

    testWidgets('while the token is checked the launch screen shows; then Course home', (tester) async {
      final me = Completer<Campus365User>();
      api.meByToken = {'test-token': () => me.future};
      tokens.token = 'test-token';
      await pumpAppNoSettle(tester, api: api, tokens: tokens);
      expect(find.bySemanticsLabel('Checking your sign-in'), findsOneWidget);
      expect(find.byType(AppNavBar), findsNothing);
      me.complete(testUser);
      await tester.pumpAndSettle();
      expect(find.byType(CourseHomeScreen), findsOneWidget);
    });

    for (final (locale, message) in const [
      (Locale('en'), 'Please sign in again.'),
      (Locale('bn'), 'আবার সাইন ইন করো।'),
    ]) {
      testWidgets('an expired token that cannot be refreshed: "sign in again" (${locale.languageCode})', (
        tester,
      ) async {
        tokens.token = 'old-token';
        await pumpSignedOut(tester, locale: locale);
        expect(find.text(message), findsOneWidget);
        expect(find.byIcon(AppIcons.info), findsOneWidget);
        expect(api.calls, ['me old-token', 'refresh old-token']);
        expect(tokens.token, isNull);
      });
    }
  });

  group('sign out (FR-1.4)', () {
    testWidgets('asks first; Stay keeps the session', (tester) async {
      tokens.token = 'test-token';
      await pumpSignedOut(tester);
      await tapSignOut(tester);
      expect(
        find.text(
          'The answers and progress kept on this phone are removed.', // no promise that they come back: they don't
        ),
        findsOneWidget,
      );
      await tapText(tester, 'Stay');
      expect(find.byType(ProfileScreen), findsOneWidget);
      expect(tokens.token, 'test-token');
    });

    testWidgets('Sign out calls logout, wipes the token and returns to sign-in', (tester) async {
      tokens.token = 'test-token';
      await pumpSignedOut(tester);
      await tapSignOut(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
      expect(find.text('Please sign in again.'), findsNothing);
      // Profile reads the weekly place for its leaderboard row
      expect(api.calls, ['me test-token', 'leaderboard weekly test-token', 'logout test-token']);
      expect(tokens.token, isNull);
    });

    testWidgets('while signing out the button is disabled: one logout even on a second tap', (tester) async {
      final logout = Completer<void>();
      api.onLogout = () => logout.future;
      tokens.token = 'test-token';
      await pumpSignedOut(tester);
      await tapSignOut(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1)); // the sheet has gone
      expect(tester.widget<NavRow>(find.byKey(const Key('sign-out'))).onTap, isNull);
      logout.complete();
      await tester.pumpAndSettle();
      expect(api.calls.where((c) => c.startsWith('logout')), hasLength(1));
      expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
    });

    testWidgets('a failing wipe still signs out and says so', (tester) async {
      tokens.token = 'test-token';
      final spy = SpyPrivateData(tokens)..fail = true;
      await pumpApp(tester, api: api, tokens: tokens, privateData: spy);
      await tapSignOut(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
      expect(
        find.text("You're signed out, but some data couldn't be removed from this phone. Sign in and sign out again."),
        findsOneWidget,
      );
      expect(spy.wipes, 1);
    });

    testWidgets('the Bangla confirmation', (tester) async {
      tokens.token = 'test-token';
      await pumpSignedOut(tester, locale: const Locale('bn'));
      await tapSignOut(tester, bn: true);
      expect(find.text('সাইন আউট করবে?'), findsOneWidget);
      expect(find.text('এই ফোনে রাখা উত্তর আর অগ্রগতি মুছে যাবে।'), findsOneWidget);
    });
  });
}
