// F116: create an account, the confirmation email again and "Forgot password?", through the real router with a fake
// Campus365 API, in EN and BN.
import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/routes.dart';
import 'package:studyroom_course/core/api/campus365_api.dart';
import 'package:studyroom_course/features/auth/presentation/email_link_screen.dart';
import 'package:studyroom_course/features/auth/presentation/sign_in_screen.dart';
import 'package:studyroom_course/features/auth/presentation/sign_up_screen.dart';
import 'package:studyroom_course/features/course_home/presentation/course_home_screen.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/auth_fakes.dart';

Finder field(String label) => find.widgetWithText(TextFormField, label);

void main() {
  late FakeCampus365Api api;
  late MemoryTokenStore tokens;

  setUp(() {
    api = FakeCampus365Api();
    tokens = MemoryTokenStore();
  });

  Future<void> open(WidgetTester tester, Key link, {Locale locale = const Locale('en'), double textScale = 1}) async {
    await pumpApp(tester, locale: locale, api: api, tokens: tokens, textScale: textScale);
    await tester.ensureVisible(find.byKey(link));
    await tester.tap(find.byKey(link));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String label) async {
    final button = find.ancestor(of: find.text(label), matching: find.bySubtype<ButtonStyleButton>());
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  Future<void> fill(WidgetTester tester, {String password = testPassword, String again = testPassword}) async {
    await tester.enterText(field('First name'), ' Test ');
    await tester.enterText(field('Last name'), 'Learner');
    await tester.enterText(field('Username'), ' test-student ');
    await tester.enterText(field('Email'), ' $testEmail ');
    await tester.enterText(field('Password'), password);
    await tester.enterText(field('Password again'), again);
  }

  const create = Key('create-account');
  const forgot = Key('forgot-password');

  group('create an account', () {
    testWidgets('sends what was typed once, then says to confirm the email; still signed out, nothing stored', (
      tester,
    ) async {
      await open(tester, create);
      expect(find.byType(SignUpScreen), findsOneWidget);
      await fill(tester);
      await tap(tester, 'Create account');
      final sent = api.signUps.single;
      expect(
        (sent.firstName, sent.lastName, sent.username, sent.email, sent.password),
        ('Test', 'Learner', 'test-student', testEmail, testPassword),
      );
      expect(api.calls, ['signup']);
      expect(tokens.token, isNull);
      expect(find.text('Check your email'), findsOneWidget);
      expect(find.textContaining(testEmail), findsOneWidget);
      await tap(tester, 'Go to sign in');
      expect(find.byType(SignInScreen), findsOneWidget);
    });

    testWidgets('empty, too long or different values are explained and nothing is sent', (tester) async {
      await open(tester, create);
      await tap(tester, 'Create account');
      expect(find.text('Fill this in.'), findsNWidgets(3));
      expect(find.text('Type your email.'), findsOneWidget);
      expect(find.text('Type your password.'), findsNWidgets(2));
      await fill(tester, password: '12345', again: '123456');
      await tester.enterText(field('First name'), 'a' * 21);
      await tester.enterText(field('Username'), 'a' * 41);
      await tap(tester, 'Create account');
      expect(find.text('At most 20 characters.'), findsOneWidget);
      expect(find.text('At most 40 characters.'), findsOneWidget);
      expect(find.text('Password must be 6 to 100 characters.'), findsOneWidget);
      expect(find.text('The two passwords are not the same.'), findsOneWidget);
      expect(api.calls, isEmpty);
    });

    testWidgets('a double tap sends one request; the fields are locked meanwhile', (tester) async {
      final answer = Completer<void>();
      api.onSignUp = () => answer.future;
      await open(tester, create);
      await fill(tester);
      final button = find.widgetWithText(FilledButton, 'Create account');
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pump();
      expect(find.text('Creating your account'), findsOneWidget);
      expect(tester.widget<TextFormField>(field('Email')).enabled, isFalse);
      await tester.tap(find.byType(FilledButton));
      // back waits for the outcome: the account may be made already
      await tester.tap(find.byTooltip('Back'));
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.byType(SignUpScreen), findsOneWidget);
      answer.complete();
      await tester.pumpAndSettle();
      expect(api.calls, ['signup']);
      expect(find.text('Check your email'), findsOneWidget);
    });

    testWidgets("the keyboard's next goes from field to field, past the eye", (tester) async {
      await open(tester, create);
      bool focused(int i) => tester
          .widget<EditableText>(
            find.descendant(of: find.byType(TextFormField).at(i), matching: find.byType(EditableText)),
          )
          .focusNode
          .hasFocus;
      await tester.showKeyboard(find.byType(TextFormField).first);
      for (var i = 0; i < 5; i++) {
        expect(focused(i), isTrue, reason: 'field $i');
        await tester.testTextInput.receiveAction(TextInputAction.next);
        await tester.pump();
      }
      expect(focused(5), isTrue);
    });

    testWidgets('the email goes from sign-in to the page and back', (tester) async {
      await pumpApp(tester, api: api, tokens: tokens);
      await tester.enterText(field('Email'), testEmail);
      await tester.ensureVisible(find.byKey(create));
      await tester.tap(find.byKey(create));
      await tester.pumpAndSettle();
      expect(tester.widget<TextFormField>(field('Email')).controller!.text, testEmail);
      await fill(tester);
      await tester.enterText(field('Email'), 'other@example.com');
      await tap(tester, 'Create account');
      await tap(tester, 'Go to sign in');
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(tester.widget<TextFormField>(field('Email')).controller!.text, 'other@example.com');
      expect(tester.widget<TextFormField>(field('Password')).controller!.text, isEmpty);
    });

    for (final (error, words) in const [
      (Campus365Refused('signup', 409), 'The email or username may already be in use.'),
      (Campus365Refused('signup', 403), 'The email or username may already be in use.'),
      (Campus365Refused('signup', 422), "Campus365 didn't accept something you typed."),
      (Campus365Unavailable('signup'), "Campus365 can't be reached."),
      (Campus365NoReply('signup'), 'The account may have been made all the same'),
      (Campus365Unavailable('signup', 504), 'The account may have been made all the same'),
      (Campus365Unavailable('signup', 429), "Campus365 isn't answering right now."),
      (Campus365RequestError('signup', 404), "The account couldn't be created."),
    ]) {
      testWidgets('$error is explained and what was typed stays', (tester) async {
        api.onSignUp = () async => throw error;
        await open(tester, create);
        await fill(tester);
        await tap(tester, 'Create account');
        expect(find.textContaining(words), findsOneWidget);
        expect(find.text('Check your email'), findsNothing);
        expect(tester.widget<TextFormField>(field('Username')).controller!.text, ' test-student ');
        expect(tester.widget<TextFormField>(field('Password')).controller!.text, testPassword);
      });
    }

    testWidgets('the confirmation email again, for the same address', (tester) async {
      await open(tester, create);
      await fill(tester);
      await tap(tester, 'Create account');
      await tap(tester, 'Send it again');
      expect(api.emails, [('confirm', testEmail)]);
      expect(find.textContaining("isn't confirmed yet"), findsOneWidget);
      // two taps before the next frame: one email
      final again = tester.widget<OutlinedButton>(find.byType(OutlinedButton));
      again.onPressed!();
      again.onPressed!();
      await tester.pumpAndSettle();
      expect(api.emails, hasLength(2));
      api.onEmail = () async => throw const Campus365Unavailable('resend_verification');
      await tap(tester, 'Send it again');
      expect(find.textContaining("Campus365 can't be reached."), findsOneWidget);
    });
  });

  group('forgot password', () {
    testWidgets('asks for the email and never says whether it has an account', (tester) async {
      await open(tester, forgot);
      expect(find.byType(EmailLinkScreen), findsOneWidget);
      await tap(tester, 'Send the link');
      expect(find.text('Type your email.'), findsOneWidget);
      expect(api.calls, isEmpty);
      await tester.enterText(field('Email'), ' $testEmail ');
      await tap(tester, 'Send the link');
      expect(api.emails, [('reset', testEmail)]);
      expect(find.textContaining('If $testEmail has a Campus365 account'), findsOneWidget);
      await tap(tester, 'Send it again');
      expect(tester.widget<TextFormField>(field('Email')).controller!.text.trim(), testEmail);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(SignInScreen), findsOneWidget);
    });

    for (final (error, words) in const [
      (Campus365Refused('r', 422), "Campus365 didn't accept this address."),
      (Campus365Unavailable('r'), "Campus365 can't be reached."),
      (Campus365Unavailable('r', 500), "Campus365 isn't answering right now."),
      (Campus365RequestError('r', 302), "That didn't work."),
    ]) {
      testWidgets('$error is explained', (tester) async {
        api.onEmail = () async => throw error;
        await open(tester, forgot);
        await tester.enterText(field('Email'), testEmail);
        await tap(tester, 'Send the link');
        expect(find.textContaining(words), findsOneWidget);
        expect(find.text('Check your email'), findsNothing);
      });
    }
  });

  testWidgets('a refused sign-in offers the confirmation email again', (tester) async {
    api.onLogin = () async => throw const Campus365InvalidCredentials('login', 403);
    await pumpApp(tester, api: api, tokens: tokens);
    expect(find.byKey(const Key('confirm-email')), findsNothing);
    await tester.enterText(field('Email'), testEmail);
    await tester.enterText(field('Password'), testPassword);
    await tap(tester, 'Sign in');
    await tester.tap(find.byKey(const Key('confirm-email')));
    await tester.pumpAndSettle();
    expect(find.text('Confirm your email'), findsOneWidget);
    await tester.enterText(field('Email'), testEmail);
    await tap(tester, 'Send the link');
    expect(api.emails, [('confirm', testEmail)]);
  });

  testWidgets('a signed-in student has no account pages: they lead Home', (tester) async {
    await pumpApp(tester, api: api);
    for (final page in [Routes.createAccount, Routes.forgot, Routes.confirmEmail]) {
      GoRouter.of(tester.element(find.byType(CourseHomeScreen))).go(page);
      await tester.pumpAndSettle();
      expect(find.byType(CourseHomeScreen), findsOneWidget, reason: page);
    }
  });

  for (final locale in const [Locale('en'), Locale('bn')]) {
    testWidgets('${locale.languageCode} at text 2.0 on a small phone: nothing overflows, every page is reached', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await open(tester, create, locale: locale, textScale: 2);
      final bn = locale.languageCode == 'bn';
      expect(find.text(bn ? 'Create an account' : 'অ্যাকাউন্ট খোলো'), findsNothing);
      await tap(tester, bn ? 'অ্যাকাউন্ট খোলো' : 'Create account'); // every field's error shown too
      expect(tester.takeException(), isNull);
      for (final words
          in bn
              ? ['এটা লেখো।', 'তোমার ইমেইল লেখো।', 'তোমার পাসওয়ার্ড লেখো।']
              : ['Fill this in.', 'Type your email.', 'Type your password.']) {
        for (final error in tester.renderObjectList<RenderParagraph>(find.text(words))) {
          expect(error.didExceedMaxLines, isFalse, reason: words);
        }
      }
      final fields = find.byType(TextFormField);
      Future<void> type(String again) async {
        for (final (i, text) in ['Test', 'Learner', 'test-student', testEmail, '12345', again].indexed) {
          await tester.ensureVisible(fields.at(i));
          await tester.enterText(fields.at(i), i == 4 && again == testPassword ? testPassword : text);
        }
      }

      await type('123456');
      await tap(tester, bn ? 'অ্যাকাউন্ট খোলো' : 'Create account');
      for (final words
          in bn
              ? ['পাসওয়ার্ড ৬ থেকে ১০০ অক্ষরের হতে হবে।', 'দুই জায়গার পাসওয়ার্ড এক নয়।']
              : ['Password must be 6 to 100 characters.', 'The two passwords are not the same.']) {
        expect(tester.renderObject<RenderParagraph>(find.text(words)).didExceedMaxLines, isFalse, reason: words);
      }
      await type(testPassword);
      await tap(tester, bn ? 'অ্যাকাউন্ট খোলো' : 'Create account');
      final done = tester.getRect(find.text(bn ? 'ইমেইল দেখো' : 'Check your email'));
      expect(done.top, greaterThan(0)); // the page starts at its top, not where the form was scrolled to
      expect(done.bottom, lessThan(640));
      await tap(tester, bn ? 'সাইন ইনে যাও' : 'Go to sign in');
      await tester.ensureVisible(find.byKey(forgot));
      await tester.tap(find.byKey(forgot));
      await tester.pumpAndSettle();
      expect(find.text(bn ? 'পাসওয়ার্ড রিসেট করো' : 'Reset your password'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
