// F030: the app's Campus365 client. Every response is faked by a dio adapter; nothing calls the real API.
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/core/api/campus365_api.dart';

import '../../helpers/auth_fakes.dart';

typedef Reply = ResponseBody Function(RequestOptions request);

class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.reply);

  Reply reply;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return reply(options);
  }

  @override
  void close({bool force = false}) {}
}

Reply json(int status, Object? body) =>
    (_) => ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

Reply text(int status, String body) =>
    (_) => ResponseBody.fromString(body, status);

Reply dioFails(DioExceptionType type) =>
    (request) => throw DioException(requestOptions: request, type: type);

const me = {
  'uid': testUid,
  'username': 'test-student',
  'first_name': 'Test',
  'last_name': 'Student',
  'email': testEmail,
  'role': 'student',
  'is_verified': true,
};

void main() {
  late FakeAdapter adapter;
  late Campus365Api api;

  void serve(Reply reply) {
    adapter = FakeAdapter(reply);
    final dio = Dio(BaseOptions(baseUrl: 'https://c365.test', validateStatus: (_) => true, followRedirects: false))
      ..httpClientAdapter = adapter;
    api = Campus365Api(dio);
  }

  group('login', () {
    test('posts email and password to /api/v1/auth/login and reads access_token', () async {
      serve(json(200, {'access_token': 'test-token', 'token_type': 'bearer'}));
      expect(await api.login(email: testEmail, password: testPassword), 'test-token');
      final request = adapter.requests.single;
      expect((request.method, request.path), ('POST', '/api/v1/auth/login'));
      expect(request.data, {'email': testEmail, 'password': testPassword});
      expect(request.headers.containsKey('Authorization'), isFalse);
    });

    test('falls back to token, then data.access_token (Q-01a)', () async {
      serve(json(200, {'token': 'test-token-2'}));
      expect(await api.login(email: testEmail, password: testPassword), 'test-token-2');
      serve(
        json(200, {
          'data': {'access_token': 'test-token-3'},
        }),
      );
      expect(await api.login(email: testEmail, password: testPassword), 'test-token-3');
      serve(text(200, '{"access_token": "test-token-4"}')); // JSON without a JSON content type
      expect(await api.login(email: testEmail, password: testPassword), 'test-token-4');
    });

    test('a 2xx without a usable token is a shape error', () async {
      for (final body in <Object?>[
        {},
        {'access_token': ''},
        {'access_token': 42},
        {'access_token': 'has space'},
        ['test-token'],
        null,
      ]) {
        serve(json(200, body));
        await expectLater(
          api.login(email: testEmail, password: testPassword),
          throwsA(isA<Campus365ShapeError>()),
          reason: '$body',
        );
      }
      serve(text(200, 'not json'));
      await expectLater(api.login(email: testEmail, password: testPassword), throwsA(isA<Campus365ShapeError>()));
    });

    test('400, 401, 403 and 422 are wrong credentials', () async {
      for (final status in [400, 401, 403, 422]) {
        serve(json(status, {'detail': 'Invalid credentials'}));
        await expectLater(
          api.login(email: testEmail, password: testPassword),
          throwsA(isA<Campus365InvalidCredentials>().having((e) => e.status, 'status', status)),
        );
      }
    });

    test('email or password outside UserLoginModel limits is refused without a request', () async {
      serve(json(200, {'access_token': 'test-token'}));
      for (final (email, password) in [
        ('', testPassword),
        ('${'a' * 31}@example.com', testPassword),
        (testEmail, '12345'),
        (testEmail, 'p' * 101),
      ]) {
        await expectLater(api.login(email: email, password: password), throwsA(isA<Campus365InvalidCredentials>()));
      }
      expect(adapter.requests, isEmpty);
    });

    test('timeouts, no connection, 408, 429 and 5xx are unavailable; other statuses a request error', () async {
      for (final type in [
        DioExceptionType.connectionTimeout,
        DioExceptionType.receiveTimeout,
        DioExceptionType.connectionError,
        DioExceptionType.unknown,
      ]) {
        serve(dioFails(type));
        await expectLater(api.login(email: testEmail, password: testPassword), throwsA(isA<Campus365Unavailable>()));
      }
      for (final status in [408, 429, 500, 502, 503]) {
        serve(json(status, {}));
        await expectLater(api.login(email: testEmail, password: testPassword), throwsA(isA<Campus365Unavailable>()));
      }
      for (final status in [302, 404, 405]) {
        serve(json(status, {}));
        await expectLater(api.login(email: testEmail, password: testPassword), throwsA(isA<Campus365RequestError>()));
      }
    });

    test('an error never carries the password, the token or the body', () async {
      serve(json(401, {'detail': testPassword}));
      try {
        await api.login(email: testEmail, password: testPassword);
        fail('expected an error');
      } on Campus365Exception catch (error) {
        expect(error.toString(), 'Campus365InvalidCredentials(login, 401)');
      }
      serve(dioFails(DioExceptionType.connectionError));
      try {
        await api.login(email: testEmail, password: testPassword);
      } on Campus365Exception catch (error) {
        expect(error.toString(), 'Campus365Unavailable(login)');
        expect(error.toString(), isNot(contains(testPassword)));
      }
    });
  });

  group('me', () {
    test('sends the bearer token and keeps uid and username', () async {
      serve(json(200, me));
      final user = await api.me('test-token');
      expect((user.uid, user.username), (testUid, 'test-student'));
      final request = adapter.requests.single;
      expect((request.method, request.path), ('GET', '/api/v1/auth/me'));
      serve(json(200, {...me, 'uid': 'ABCDEF00-0000-4000-8000-00000000000A'}));
      expect((await api.me('test-token')).uid, 'abcdef00-0000-4000-8000-00000000000a');
      expect(request.headers['Authorization'], 'Bearer test-token');
    });

    test('401 and 403 are unauthorized; a token that cannot be a header is refused unsent', () async {
      for (final status in [401, 403]) {
        serve(json(status, {}));
        await expectLater(api.me('test-token'), throwsA(isA<Campus365Unauthorized>()));
      }
      serve(json(200, me));
      await expectLater(api.me('bad\ntoken'), throwsA(isA<Campus365Unauthorized>()));
      expect(adapter.requests, isEmpty);
    });

    test('a missing or malformed uid or username is a shape error', () async {
      for (final body in [
        {...me, 'uid': 'not-a-uuid'},
        {...me, 'uid': '${testUid}0'},
        {...me, 'username': ''},
        {'uid': testUid},
        {'username': 'test-student'},
      ]) {
        serve(json(200, body));
        await expectLater(api.me('test-token'), throwsA(isA<Campus365ShapeError>()), reason: '$body');
      }
    });

    test('timeouts and 5xx are unavailable', () async {
      serve(dioFails(DioExceptionType.receiveTimeout));
      await expectLater(api.me('test-token'), throwsA(isA<Campus365Unavailable>()));
      serve(json(503, {}));
      await expectLater(api.me('test-token'), throwsA(isA<Campus365Unavailable>()));
    });
  });

  group('refresh and logout', () {
    test('refresh posts with the bearer token and reads the new token like login', () async {
      serve(
        json(200, {
          'data': {'access_token': 'test-token-new'},
        }),
      );
      expect(await api.refresh('test-token'), 'test-token-new');
      final request = adapter.requests.single;
      expect((request.method, request.path), ('POST', '/api/v1/auth/refresh'));
      expect(request.headers['Authorization'], 'Bearer test-token');
      serve(json(401, {}));
      await expectLater(api.refresh('test-token'), throwsA(isA<Campus365Unauthorized>()));
      serve(json(200, {}));
      await expectLater(api.refresh('test-token'), throwsA(isA<Campus365ShapeError>()));
    });

    test('logout posts with the bearer token; 401/403 count as done', () async {
      serve(json(200, null));
      await api.logout('test-token');
      final request = adapter.requests.single;
      expect((request.method, request.path), ('POST', '/api/v1/auth/logout'));
      expect(request.headers['Authorization'], 'Bearer test-token');
      for (final status in [401, 403]) {
        serve(json(status, {}));
        await api.logout('test-token');
      }
      serve(json(503, {}));
      await expectLater(api.logout('test-token'), throwsA(isA<Campus365Unavailable>()));
      serve(json(200, null));
      await api.logout('bad token'); // cannot be sent: nothing to end
      expect(adapter.requests, isEmpty);
    });
  });

  test('the production client has a base URL from config, timeouts and no redirects', () {
    final options = Campus365Api.forBase('https://c365.test').dio.options;
    expect(options.baseUrl, 'https://c365.test');
    expect(options.followRedirects, isFalse);
    for (final timeout in [options.connectTimeout, options.sendTimeout, options.receiveTimeout]) {
      expect(timeout, const Duration(seconds: 15));
    }
    expect(options.validateStatus(500), isTrue); // statuses are mapped by the client, not thrown by dio
  });

  test('the production client has no logging interceptor (it would log the password and token, Rule B2)', () {
    final interceptors = Campus365Api.forBase('https://c365.test').dio.interceptors;
    // only dio's own defaults (a content-type helper), nothing added
    expect(interceptors.map((i) => i.runtimeType), Dio().interceptors.map((i) => i.runtimeType));
    expect(interceptors.whereType<LogInterceptor>(), isEmpty);
  });

  test('a 40-character email is sent; 41 is refused unsent', () async {
    serve(json(200, {'access_token': 'test-token'}));
    final forty = '${'a' * 28}@example.com';
    expect(forty.length, 40);
    expect(await api.login(email: forty, password: testPassword), 'test-token');
    await expectLater(api.login(email: 'a$forty', password: testPassword), throwsA(isA<Campus365InvalidCredentials>()));
    expect(adapter.requests, hasLength(1));
  });
}
