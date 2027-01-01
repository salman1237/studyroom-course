// F064: "Continue with Google": the two calls, the browser and back, which answers count, and the first password of an
// account made with Google. Every answer is faked; no browser and no Google.

import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/routes.dart';
import 'package:studyroom_course/core/api/campus365_api.dart';
import 'package:studyroom_course/core/config/app_config.dart';
import 'package:studyroom_course/core/platform/auth_return.dart';
import 'package:studyroom_course/core/platform/links.dart';
import 'package:studyroom_course/features/auth/data/google_sign_in.dart';
import 'package:studyroom_course/features/auth/presentation/change_password_screen.dart';
import 'package:studyroom_course/features/auth/presentation/sign_in_screen.dart';
import 'package:studyroom_course/features/onboarding/presentation/target_screen.dart';

import '../../../helpers/app_harness.dart';
import '../../../helpers/auth_fakes.dart';
import '../../../helpers/fake_http.dart';

const config = AppConfig(courseApiBase: 'https://course.test', c365ApiBase: 'https://c365.test', demoMode: true);
const back = 'https://course.test/auth/google/callback';
const button = Key('google-sign-in');

class FakeBrowser implements LinkOpener {
  final opened = <Uri>[];
  bool works = true;

  @override
  Future<bool> open(Uri uri) async {
    opened.add(uri);
    return works;
  }
}

class FakeReturns implements AuthReturns {
  Uri? waiting;
  void Function()? _listener;

  @override
  set onReturned(void Function()? listener) => _listener = listener;

  @override
  Future<Uri?> take() async {
    final uri = waiting;
    waiting = null;
    return uri;
  }

  void ring() => _listener?.call();

  /// The browser opens the app with [query].
  void arrive(Map<String, String> query) {
    waiting = Uri(scheme: 'admissionaid', host: 'auth', path: '/google', queryParameters: query);
    _listener?.call();
  }
}

void main() {
  group('the calls', () {
    late FakeAdapter adapter;
    late Campus365Api api;

    void serve(Reply reply) {
      adapter = FakeAdapter(reply);
      api = Campus365Api(
        Dio(BaseOptions(baseUrl: 'https://c365.test', validateStatus: (_) => true, followRedirects: false))
          ..httpClientAdapter = adapter,
      );
    }

    String google([Map<String, String> changes = const {}, String host = 'accounts.google.com']) =>
        Uri.https(host, '/o/oauth2/v2/auth', {'redirect_uri': back, 'state': 's-1', ...changes}).toString();

    test("asks for Google's page with our return address", () async {
      serve(json(200, {'authorization_url': google()}));
      expect((await api.googleSignInPage(returnUrl: back)).toString(), google());
      final request = adapter.requests.single;
      expect((request.method, request.path), ('GET', '/api/v1/auth/social/login/google'));
      expect(request.queryParameters, {'redirect_uri': back});
      expect(request.headers.containsKey('Authorization'), isFalse);
    });

    test('a page that is not Google, comes back elsewhere or has no state is refused', () async {
      for (final body in <Object?>[
        {'authorization_url': google(const {}, 'accounts.google.com.evil.test')},
        {
          'authorization_url': google(const {'redirect_uri': 'https://c365.test/callback'}),
        },
        {
          'authorization_url': google(const {'state': ''}),
        },
        {'authorization_url': google().replaceFirst('https:', 'http:')},
        {'authorization_url': 7},
        {'url': google()},
        [],
      ]) {
        serve(json(200, body));
        await expectLater(api.googleSignInPage(returnUrl: back), throwsA(isA<Campus365ShapeError>()), reason: '$body');
      }
      serve(json(404, {}));
      await expectLater(api.googleSignInPage(returnUrl: back), throwsA(isA<Campus365RequestError>()));
      serve(json(503, {}));
      await expectLater(api.googleSignInPage(returnUrl: back), throwsA(isA<Campus365Unavailable>()));
    });

    test('hands the code in once and reads the token as from a login', () async {
      for (final body in [
        {'access_token': 'test-token'},
        {
          'data': {'access_token': 'test-token'},
        },
      ]) {
        serve(json(200, body));
        expect(await api.googleCallback(code: 'c/1+ 2', state: 's-1'), 'test-token');
        final request = adapter.requests.single;
        expect((request.method, request.path), ('GET', '/api/v1/auth/social/callback/google'));
        expect(request.queryParameters, {'code': 'c/1+ 2', 'state': 's-1'});
      }
      serve(json(200, {'message': 'ok'}));
      await expectLater(api.googleCallback(code: 'c', state: 's'), throwsA(isA<Campus365ShapeError>()));
      serve(json(302, {}));
      await expectLater(api.googleCallback(code: 'c', state: 's'), throwsA(isA<Campus365RequestError>()));
      serve(json(400, {'detail': 'c-secret'}));
      await expectLater(
        api.googleCallback(code: 'c-secret', state: 's'),
        throwsA(isA<Campus365Refused>().having((e) => '$e', 'words', isNot(contains('c-secret')))),
      );
    });

    test('a first password is posted twice with the token; has_password says who needs one', () async {
      serve(json(200, {}));
      await api.setPassword('test-token', testPassword);
      final request = adapter.requests.single;
      expect((request.method, request.path), ('POST', '/api/v1/auth/social/set-password'));
      expect(request.data, {'new_password': testPassword, 'confirm_password': testPassword});
      expect(request.headers['Authorization'], 'Bearer test-token');
      for (final (value, has) in [(false, false), (true, true), (null, true)]) {
        serve(json(200, {'uid': testUid, 'username': 'test-student', 'has_password': value}));
        expect((await api.me('test-token')).hasPassword, has);
      }
    });
  });

  group('the sign-in page', () {
    late FakeCampus365Api api;
    late MemoryTokenStore tokens;
    late MemoryTokenStore pending;
    late FakeBrowser browser;
    late FakeReturns returns;
    late DateTime now;

    setUp(() {
      api = FakeCampus365Api();
      tokens = MemoryTokenStore();
      pending = MemoryTokenStore();
      browser = FakeBrowser();
      returns = FakeReturns();
      now = DateTime.utc(2027, 1, 1, 12);
    });

    List<Override> overrides() => [
      linkOpenerProvider.overrideWithValue(browser),
      authReturnsProvider.overrideWithValue(returns),
      googlePendingProvider.overrideWithValue(pending),
      googleClockProvider.overrideWithValue(() => now),
    ];

    Future<void> open(
      WidgetTester tester, {
      AppConfig config = config,
      Locale locale = const Locale('en'),
      double textScale = 1,
    }) => pumpApp(
      tester,
      api: api,
      tokens: tokens,
      config: config,
      locale: locale,
      textScale: textScale,
      overrides: overrides(),
    );

    Future<void> tapGoogle(WidgetTester tester) async {
      await tester.ensureVisible(find.byKey(button));
      await tester.tap(find.byKey(button));
      await tester.pumpAndSettle();
    }

    testWidgets("the browser opens Google's page; the answer signs in, and its state is used once", (tester) async {
      await open(tester);
      await tapGoogle(tester);
      expect(api.googlePages, [back]);
      expect(browser.opened.single.host, 'accounts.google.com');
      expect(tokens.token, isNull);
      returns.arrive({'code': 'test-code', 'state': 'test-state'});
      await tester.pumpAndSettle();
      expect(api.googleCodes, [('test-code', 'test-state')]);
      expect(tokens.token, 'test-token');
      expect(pending.token, isNull);
      expect(find.byType(TargetScreen), findsOneWidget);
    });

    testWidgets('the app was ended meanwhile: the answer that starts it again still signs in', (tester) async {
      pending.token = '{"state":"test-state","at":"2027-01-01T11:50:00.000Z"}';
      returns.waiting = Uri.parse('admissionaid://auth/google?code=test-code&state=test-state');
      await open(tester);
      expect(api.googleCodes, [('test-code', 'test-state')]);
      expect(tokens.token, 'test-token');
    });

    for (final (name, saved, query) in const [
      ('none was started here', null, {'code': 'stranger', 'state': 'test-state'}),
      (
        'another state',
        '{"state":"test-state","at":"2027-01-01T11:50:00.000Z"}',
        {'code': 'stranger', 'state': 'other'},
      ),
      ('no state', '{"state":"test-state","at":"2027-01-01T11:50:00.000Z"}', {'code': 'stranger'}),
      ('too old', '{"state":"test-state","at":"2027-01-01T11:40:00.000Z"}', {'code': 'c', 'state': 'test-state'}),
      ('unreadable', 'not json', {'code': 'c', 'state': 'test-state'}),
    ]) {
      testWidgets('an answer that is not ours is never handed in ($name)', (tester) async {
        pending.token = saved;
        await open(tester);
        returns.arrive(query);
        await tester.pumpAndSettle();
        expect(api.googleCodes, isEmpty);
        expect(tokens.token, isNull);
        expect(find.textContaining('That Google sign-in is too old.'), findsOneWidget);
      });
    }

    testWidgets("a stranger's link doesn't end the sign-in under way; a broken one is no answer", (tester) async {
      await open(tester);
      await tapGoogle(tester);
      returns.arrive({'code': 'stranger', 'state': 'x'});
      await tester.pumpAndSettle();
      returns
        ..waiting = Uri.parse('admissionaid://auth/google?state=%FF&code=c')
        ..ring();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      returns.arrive({'code': 'test-code', 'state': 'test-state'});
      await tester.pumpAndSettle();
      expect(api.googleCodes, [('test-code', 'test-state')]);
      expect(tokens.token, 'test-token');
    });

    testWidgets('while the answer is handed in no other way in can be taken, and the spinner is in view', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final answer = Completer<String>();
      api.onGoogleCallback = () => answer.future;
      pending.token = '{"state":"test-state","at":"2027-01-01T11:59:00.000Z"}';
      await open(tester);
      returns.arrive({'code': 'test-code', 'state': 'test-state'});
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(tester.getRect(find.text('Signing you in')).center.dy, inInclusiveRange(0, 500));
      expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
      expect(tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Look around first')).onPressed, isNull);
      expect(tester.widget<TextButton>(find.byKey(const Key('create-account'))).onPressed, isNull);
      answer.complete('test-token');
      await tester.pumpAndSettle();
      expect(tokens.token, 'test-token');
    });

    testWidgets('an old failure is gone after another way in', (tester) async {
      api.onGooglePage = () async => throw const Campus365RequestError('google_login', 404);
      await open(tester);
      await tapGoogle(tester);
      expect(find.textContaining('(Code: start-404)'), findsOneWidget);
      await tester.ensureVisible(find.text('Look around first'));
      await tester.tap(find.text('Look around first'));
      await tester.pumpAndSettle();
      await tapSignOut(tester);
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(find.textContaining('start-404'), findsNothing);
    });

    testWidgets("the student says no on Google's page", (tester) async {
      await open(tester);
      await tapGoogle(tester);
      returns.arrive({'error': 'access_denied', 'state': 'test-state'});
      await tester.pumpAndSettle();
      expect(find.text('Google sign-in was cancelled.'), findsOneWidget);
      expect(api.googleCodes, isEmpty);
    });

    testWidgets('coming back without an answer leaves the button ready', (tester) async {
      await open(tester);
      await tapGoogle(tester);
      await tapGoogle(tester);
      expect(browser.opened, hasLength(2));
    });

    for (final (error, words) in const [
      (Campus365ShapeError('google_login', 200), '(Code: start-answer)'),
      (Campus365RequestError('google_login', 404), '(Code: start-404)'),
      (Campus365Unavailable('google_login'), "Campus365 can't be reached."),
      (Campus365Unavailable('google_login', 503), "Campus365 isn't answering right now."),
    ]) {
      testWidgets('starting fails with $error: explained, no browser', (tester) async {
        api.onGooglePage = () async => throw error;
        await open(tester);
        await tapGoogle(tester);
        expect(find.textContaining(words), findsOneWidget);
        expect(browser.opened, isEmpty);
      });
    }

    for (final (error, words) in const [
      (Campus365Refused('google_callback', 400), '(Code: finish-400)'),
      (Campus365RequestError('google_callback', 302), '(Code: finish-302)'),
      (Campus365ShapeError('google_callback', 200), '(Code: finish-answer)'),
    ]) {
      testWidgets('finishing fails with $error: explained, still signed out', (tester) async {
        api.onGoogleCallback = () async => throw error;
        await open(tester);
        await tapGoogle(tester);
        returns.arrive({'code': 'test-code', 'state': 'test-state'});
        await tester.pumpAndSettle();
        expect(find.textContaining(words), findsOneWidget);
        expect(find.byType(SignInScreen), findsOneWidget);
        expect(tokens.token, isNull);
      });
    }

    testWidgets('no browser on the phone', (tester) async {
      browser.works = false;
      await open(tester);
      await tapGoogle(tester);
      expect(find.textContaining('No browser could be opened.'), findsOneWidget);
    });

    testWidgets('a link that arrives while signed in changes nothing', (tester) async {
      await open(tester);
      await tapGoogle(tester);
      returns.arrive({'code': 'test-code', 'state': 'test-state'});
      await tester.pumpAndSettle();
      returns.arrive({'code': 'stranger', 'state': 'test-state'});
      await tester.pumpAndSettle();
      expect(api.googleCodes, hasLength(1));
      expect(find.byType(TargetScreen), findsOneWidget);
    });

    testWidgets('not offered without an https course-service (the address Google knows), nor on iOS', (tester) async {
      await open(tester, config: testConfig);
      expect(find.byKey(button), findsNothing);
    });

    testWidgets('not offered on iOS, where the way back is not built', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await open(tester);
      expect(find.byKey(button), findsNothing);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('Bangla at text 2.0 on a small phone', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      api.onGooglePage = () async => throw const Campus365RequestError('google_login', 404);
      await open(tester, locale: const Locale('bn'), textScale: 2);
      expect(find.text('Google দিয়ে এগোও'), findsOneWidget);
      await tapGoogle(tester);
      expect(find.textContaining('(কোড: start-404)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    for (final (name, error, has, words) in <(String, Campus365Exception, bool, String)>[
      ('no answer, but it was set', const Campus365NoReply('s'), true, 'Your password is set.'),
      ('no answer, and not known', const Campus365NoReply('s'), false, 'may have been set all the same'),
      ('refused: an earlier try had set one', const Campus365Refused('s', 400), true, 'has a password now'),
      ('refused', const Campus365Refused('s', 422), false, "Campus365 didn't set the password."),
    ]) {
      testWidgets('a first password: $name', (tester) async {
        var now = false;
        api.meByToken = {
          'test-token': () async => Campus365User(uid: testUid, username: 'test-student', hasPassword: now),
        };
        api.onSetPassword = () async {
          now = has;
          throw error;
        };
        tokens.token = 'test-token';
        await open(tester);
        GoRouter.of(tester.element(find.byType(Scaffold).first)).go(Routes.newPasswordPage);
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextFormField).at(0), testPassword);
        await tester.enterText(find.byType(TextFormField).at(1), testPassword);
        await tester.tap(find.widgetWithText(FilledButton, 'Set password'));
        await tester.pumpAndSettle();
        expect(find.textContaining(words), findsOneWidget);
        expect(api.firstPasswords, hasLength(1));
      });
    }

    testWidgets('an account without a password sets its first one in Settings; then it can be changed', (tester) async {
      api.meByToken = {
        'test-token': () async => const Campus365User(uid: testUid, username: 'test-student', hasPassword: false),
      };
      tokens.token = 'test-token';
      await open(tester);
      GoRouter.of(tester.element(find.byType(Scaffold).first)).go(Routes.settings);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Set a password'), 200, scrollable: find.byType(Scrollable).last);
      await tester.tap(find.text('Set a password'));
      await tester.pumpAndSettle();
      expect(find.byType(ChangePasswordScreen), findsOneWidget);
      expect(find.byType(TextFormField), findsNWidgets(2)); // no current one is asked for
      await tester.enterText(find.byType(TextFormField).at(0), testPassword);
      await tester.enterText(find.byType(TextFormField).at(1), testPassword);
      await tester.tap(find.widgetWithText(FilledButton, 'Set password'));
      await tester.pumpAndSettle();
      expect(api.firstPasswords, [('test-token', testPassword)]);
      expect(find.text('Your password is set.'), findsOneWidget);
      expect(find.text('Change password'), findsOneWidget);
    });
  });

  test('the channel: one answer, taken once, and a call when one arrives', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('admissionaid/auth_return');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    String? kept = 'admissionaid://auth/google?code=c&state=s';
    messenger.setMockMethodCallHandler(channel, (call) async {
      final given = kept;
      kept = null;
      return call.method == 'take' ? given : null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final returns = PlatformAuthReturns();
    expect((await returns.take())!.queryParameters, {'code': 'c', 'state': 's'});
    expect(await returns.take(), isNull);
    var calls = 0;
    returns.onReturned = () => calls++;
    await messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(const MethodCall('returned')),
      (_) {},
    );
    expect(calls, 1);
  });
}
