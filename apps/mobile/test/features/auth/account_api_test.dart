// F116: sign-up and the account emails in the app's Campus365 client. Every response is faked by a dio adapter.
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/core/api/campus365_api.dart';

import '../../helpers/auth_fakes.dart';
import '../../helpers/fake_http.dart';

NewAccount account({
  String first = 'Test',
  String last = 'Learner',
  String username = 'test-student',
  String email = testEmail,
  String password = testPassword,
}) => NewAccount(firstName: first, lastName: last, username: username, email: email, password: password);

void main() {
  late FakeAdapter adapter;
  late Campus365Api api;

  void serve(Reply reply) {
    adapter = FakeAdapter(reply);
    api = Campus365Api(
      Dio(BaseOptions(baseUrl: 'https://c365.test', validateStatus: (_) => true, followRedirects: false))
        ..httpClientAdapter = adapter,
    );
  }

  group('sign-up', () {
    test("posts exactly UserCreateModel's required fields, without a token, and reads nothing back", () async {
      for (final body in <Object?>[
        {'message': 'created'},
        null,
        ['anything'],
      ]) {
        serve(json(201, body));
        await api.signUp(account());
        final request = adapter.requests.single;
        expect((request.method, request.path), ('POST', '/api/v1/auth/signup'));
        expect(request.data, {
          'first_name': 'Test',
          'last_name': 'Learner',
          'username': 'test-student',
          'email': testEmail,
          'password': testPassword,
        });
        expect(request.headers.containsKey('Authorization'), isFalse);
      }
    });

    test('a value outside the documented limits is refused unsent; the limits themselves are sent', () async {
      serve(json(201, {}));
      for (final bad in [
        account(first: ''),
        account(first: 'a' * 21),
        account(last: 'a' * 21),
        account(username: 'a' * 41),
        account(email: '${'a' * 30}@example.com'),
        account(password: '12345'),
        account(password: 'a' * 101),
      ]) {
        await expectLater(api.signUp(bad), throwsA(isA<Campus365Refused>()));
      }
      expect(adapter.requests, isEmpty);
      await api.signUp(account(first: 'ক' * 20, last: 'a' * 20, username: 'a' * 40, password: 'a' * 100));
      expect(adapter.requests, hasLength(1));
    });

    test('refusals, an unreachable or busy server and other answers are told apart; never retried', () async {
      for (final status in [400, 401, 403, 409, 422]) {
        serve(json(status, {'detail': testEmail}));
        await expectLater(
          api.signUp(account()),
          throwsA(isA<Campus365Refused>().having((e) => '$e', 'words', 'Campus365Refused(signup, $status)')),
        );
        expect(adapter.requests, hasLength(1));
      }
      for (final type in [DioExceptionType.receiveTimeout, DioExceptionType.sendTimeout, DioExceptionType.unknown]) {
        serve(dioFails(type)); // it may have arrived
        await expectLater(api.signUp(account()), throwsA(isA<Campus365NoReply>()));
        expect(adapter.requests, hasLength(1));
      }
      for (final type in [DioExceptionType.connectionError, DioExceptionType.connectionTimeout]) {
        serve(dioFails(type)); // it never left
        await expectLater(
          api.signUp(account()),
          throwsA(isA<Campus365Unavailable>().having((e) => e is Campus365NoReply, 'sent', isFalse)),
        );
      }
      serve(json(503, {}));
      await expectLater(api.signUp(account()), throwsA(isA<Campus365Unavailable>().having((e) => e.status, 's', 503)));
      for (final status in [302, 404]) {
        serve(json(status, {}));
        await expectLater(api.signUp(account()), throwsA(isA<Campus365RequestError>()));
      }
    });

    test('an account never prints what was typed', () {
      expect('${account()}', "Instance of 'NewAccount'");
    });
  });

  for (final (name, path, call) in <(String, String, Future<void> Function(Campus365Api, String))>[
    ('the confirmation email', '/api/v1/auth/resend-verification', (api, email) => api.resendVerification(email)),
    (
      'the password reset email',
      '/api/v1/auth/password-reset-request',
      (api, email) => api.requestPasswordReset(email),
    ),
  ]) {
    group(name, () {
      test('posts the email only, without a token', () async {
        serve(json(200, {'message': 'sent'}));
        await call(api, testEmail);
        final request = adapter.requests.single;
        expect((request.method, request.path), ('POST', path));
        expect(request.data, {'email': testEmail});
        expect(request.headers.containsKey('Authorization'), isFalse);
      });

      test('no such account, or nothing to do for it, ends like a sent one: the app never tells them apart', () async {
        for (final status in [400, 404, 409]) {
          serve(json(status, {'detail': 'User not found'}));
          await call(api, testEmail);
          expect(adapter.requests, hasLength(1));
        }
      });

      test('refused, unavailable, other', () async {
        serve(json(422, {}));
        await expectLater(call(api, testEmail), throwsA(isA<Campus365Refused>()));
        serve(json(429, {}));
        await expectLater(call(api, testEmail), throwsA(isA<Campus365Unavailable>()));
        for (final status in [302, 401, 403]) {
          serve(json(status, {}));
          await expectLater(call(api, testEmail), throwsA(isA<Campus365RequestError>()));
        }
        serve(json(200, {}));
        await expectLater(call(api, '${'a' * 40}@example.com'), throwsA(isA<Campus365Refused>()));
        expect(adapter.requests, isEmpty);
      });
    });
  }
}
