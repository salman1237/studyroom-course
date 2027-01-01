// F117: change the Campus365 password from Settings: the client call, telling a wrong current password from an ended
// sign-in, and the page, in EN and BN. Every response is faked.
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/routes.dart';
import 'package:studyroom_course/core/api/campus365_api.dart';
import 'package:studyroom_course/features/auth/presentation/change_password_screen.dart';
import 'package:studyroom_course/features/auth/presentation/sign_in_screen.dart';
import 'package:studyroom_course/features/settings/presentation/settings_screen.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/auth_fakes.dart';
import '../../helpers/fake_http.dart';

const newPassword = 'new-test-password';

Finder field(String label) => find.widgetWithText(TextFormField, label);

void main() {
  group('the call', () {
    late FakeAdapter adapter;
    late Campus365Api api;

    void serve(Reply reply) {
      adapter = FakeAdapter(reply);
      api = Campus365Api(
        Dio(BaseOptions(baseUrl: 'https://c365.test', validateStatus: (_) => true, followRedirects: false))
          ..httpClientAdapter = adapter,
      );
    }

    Future<void> change() => api.changePassword('test-token', current: testPassword, next: newPassword);

    test('puts the current and the new password twice, with the bearer token', () async {
      serve(json(200, {'message': 'ok'}));
      await change();
      final request = adapter.requests.single;
      expect((request.method, request.path), ('PUT', '/api/v1/auth/change-password'));
      expect(request.data, {
        'current_password': testPassword,
        'new_password': newPassword,
        'confirm_new_password': newPassword,
      });
      expect(request.headers['Authorization'], 'Bearer test-token');
    });

    test('each refusal has its own kind, and no error carries a password', () async {
      for (final status in [401, 403]) {
        serve(json(status, {'detail': testPassword}));
        await expectLater(
          change(),
          throwsA(isA<Campus365Unauthorized>().having((e) => '$e', 'words', isNot(contains(testPassword)))),
        );
      }
      for (final status in [400, 409, 422]) {
        serve(json(status, {}));
        await expectLater(change(), throwsA(isA<Campus365Refused>()));
      }
      serve(json(500, {}));
      await expectLater(change(), throwsA(isA<Campus365Unavailable>()));
      serve(dioFails(DioExceptionType.receiveTimeout));
      await expectLater(change(), throwsA(isA<Campus365NoReply>()));
      expect(adapter.requests, hasLength(1));
    });
  });

  group('the page', () {
    late FakeCampus365Api api;
    late MemoryTokenStore tokens;

    setUp(() {
      api = FakeCampus365Api();
      tokens = MemoryTokenStore('test-token');
    });

    Future<void> open(WidgetTester tester, {Locale locale = const Locale('en'), double textScale = 1}) async {
      await pumpApp(tester, api: api, tokens: tokens, locale: locale, textScale: textScale);
      GoRouter.of(tester.element(find.byType(Scaffold).first)).go(Routes.settings);
      await tester.pumpAndSettle();
      final row = find.byKey(const Key('change-password'));
      await tester.scrollUntilVisible(row, 200, scrollable: find.byType(Scrollable).last);
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(find.byType(ChangePasswordScreen), findsOneWidget);
      api.calls.clear();
    }

    Future<void> submit(WidgetTester tester) async {
      await tester.ensureVisible(find.byType(FilledButton));
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
    }

    Future<void> fill(
      WidgetTester tester, {
      String current = testPassword,
      String next = newPassword,
      String? again,
    }) async {
      final fields = find.byType(TextFormField);
      for (final (i, text) in [current, next, again ?? next].indexed) {
        await tester.ensureVisible(fields.at(i));
        await tester.enterText(fields.at(i), text);
      }
    }

    testWidgets('changed: sent once as typed, back in Settings, still signed in', (tester) async {
      await open(tester);
      await fill(tester, current: ' spaced pass ');
      await submit(tester);
      expect(api.passwordChanges, [('test-token', ' spaced pass ', newPassword)]);
      expect(find.text('Your password is changed.'), findsOneWidget);
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.byType(ChangePasswordScreen), findsNothing);
      expect(tokens.token, 'test-token');
    });

    testWidgets('empty, short, repeated wrongly or the same as now: explained, nothing sent', (tester) async {
      await open(tester);
      await submit(tester);
      expect(find.text('Type your password.'), findsNWidgets(3));
      await fill(tester, next: '12345', again: '123456');
      await submit(tester);
      expect(find.text('Password must be 6 to 100 characters.'), findsOneWidget);
      expect(find.text('The two passwords are not the same.'), findsOneWidget);
      await fill(tester, next: testPassword);
      await submit(tester);
      expect(find.text("Choose one that's different from the current password."), findsOneWidget);
      expect(api.calls, isEmpty);
    });

    testWidgets('401 with a sign-in that is still good is a wrong current password: no refresh, still signed in', (
      tester,
    ) async {
      api.onChangePassword = (_) =>
          () async => throw const Campus365Unauthorized('change_password', 401);
      await open(tester);
      await fill(tester);
      await submit(tester);
      expect(api.calls, ['change_password test-token', 'me test-token']);
      expect(find.text("The current password isn't right."), findsOneWidget);
      expect(tester.widget<TextFormField>(field('Current password')).controller!.text, isEmpty);
      expect(tester.widget<TextFormField>(field('New password')).controller!.text, newPassword);
      expect(tokens.token, 'test-token');
    });

    testWidgets('401 with a sign-in that ran out: refreshed once, sent once more', (tester) async {
      await open(tester);
      api
        ..meByToken = {'fresh-token': () async => testUser}
        ..onRefresh = (() async => 'fresh-token')
        ..onChangePassword = (token) =>
            () async => token == 'test-token' ? throw const Campus365Unauthorized('change_password', 401) : null;
      await fill(tester);
      await submit(tester);
      expect(api.calls, [
        'change_password test-token',
        'me test-token',
        'refresh test-token',
        'change_password fresh-token',
      ]);
      expect(find.text('Your password is changed.'), findsOneWidget);
      expect(tokens.token, 'fresh-token');
    });

    testWidgets('after the refresh the current password can still be the wrong one', (tester) async {
      await open(tester);
      api
        ..meByToken = {'fresh-token': () async => testUser}
        ..onRefresh = (() async => 'fresh-token')
        ..onChangePassword = (_) =>
            () async => throw const Campus365Unauthorized('change_password', 401);
      await fill(tester);
      await submit(tester);
      expect(find.text("The current password isn't right."), findsOneWidget);
      expect(tokens.token, 'fresh-token');
    });

    for (final (name, me, refresh) in <(String, Future<Campus365User> Function(), Future<String> Function())>[
      ('the check times out', () async => throw const Campus365NoReply('me'), () async => 'unused'),
      ('the check gets a 503', () async => throw const Campus365Unavailable('me', 503), () async => 'unused'),
      (
        'the refresh times out',
        () async => throw const Campus365Unauthorized('me', 401),
        () async => throw const Campus365NoReply('refresh'),
      ),
    ]) {
      testWidgets('refused, then $name: it has not changed, and it never says it may have', (tester) async {
        await open(tester);
        api
          ..meByToken = {'test-token': me}
          ..onRefresh = refresh
          ..onChangePassword = (_) =>
              () async => throw const Campus365Unauthorized('change_password', 401);
        await fill(tester);
        await submit(tester);
        expect(find.textContaining('Your password has not changed'), findsOneWidget);
        expect(find.textContaining('may have changed'), findsNothing);
        expect(api.passwordChanges, hasLength(1));
        expect(tokens.token, 'test-token');
      });
    }

    testWidgets('the sign-in has ended for good: back at sign-in, which says so', (tester) async {
      await open(tester);
      api
        ..meByToken = {}
        ..onChangePassword = (_) =>
            () async => throw const Campus365Unauthorized('change_password', 401);
      await fill(tester);
      await submit(tester);
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(find.text('Please sign in again.'), findsOneWidget);
      expect(tokens.token, isNull);
    });

    for (final (error, words) in const [
      (Campus365Refused('p', 400), "Campus365 didn't change the password."),
      (Campus365Unavailable('p'), "Campus365 can't be reached."),
      (Campus365NoReply('p'), 'The password may have changed all the same'),
      (Campus365Unavailable('p', 502), 'The password may have changed all the same'),
      (Campus365Unavailable('p', 429), "Campus365 isn't answering right now."),
      (Campus365RequestError('p', 404), "The password couldn't be changed."),
    ]) {
      testWidgets('$error is explained', (tester) async {
        api.onChangePassword = (_) =>
            () async => throw error;
        await open(tester);
        await fill(tester);
        await submit(tester);
        expect(find.textContaining(words), findsOneWidget);
        expect(find.byType(ChangePasswordScreen), findsOneWidget);
      });
    }

    testWidgets('back waits while it is sent, and a second tap sends nothing', (tester) async {
      final answer = Completer<void>();
      api.onChangePassword = (_) =>
          () => answer.future;
      await open(tester);
      await fill(tester);
      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      button.onPressed!();
      button.onPressed!();
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.byType(ChangePasswordScreen), findsOneWidget);
      answer.complete();
      await tester.pumpAndSettle();
      expect(api.passwordChanges, hasLength(1));
      expect(find.byType(SettingsScreen), findsOneWidget);
    });

    testWidgets('the demo has no account: no row, and the address leads to Settings', (tester) async {
      await pumpApp(tester, api: api, token: null);
      await tester.ensureVisible(find.text('Look around first'));
      await tester.tap(find.text('Look around first'));
      await tester.pumpAndSettle();
      GoRouter.of(tester.element(find.byType(Scaffold).first)).go(Routes.newPasswordPage);
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.byKey(const Key('change-password')), findsNothing);
    });

    testWidgets('Bangla at text 2.0 on a small phone: whole messages, nothing overflows', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await open(tester, locale: const Locale('bn'), textScale: 2);
      await fill(tester, next: testPassword, again: 'something');
      await submit(tester);
      for (final words in ['এখনকার পাসওয়ার্ড থেকে আলাদা একটা দাও।', 'দুই জায়গার পাসওয়ার্ড এক নয়।']) {
        expect(tester.renderObject<RenderParagraph>(find.text(words)).didExceedMaxLines, isFalse, reason: words);
      }
      await fill(tester);
      await submit(tester);
      expect(find.text('তোমার পাসওয়ার্ড বদলে গেছে।'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
