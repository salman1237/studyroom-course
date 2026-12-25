// F062 (FR-18, NFR-S3, Rule B2): a crash report carries the error's type and stack, the release and the OS version;
// never an email, name, phone number, token, a URL's query, the device's name or id, breadcrumbs or the user.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:studyroom_course/core/analytics/crash_scrub.dart';

/// A made-up JWT, built from parts so it doesn't read as a real one in the source.
const _jwt =
    'eyJ'
    'hbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjMifQ.c2lnbmF0dXJl';

/// Every private value planted in the test event below.
const _secrets = [
  'student@example.com',
  'Test Student',
  '01712345678',
  '০১৭১২৩৪৫৬৭৮',
  'test-token-abc',
  _jwt,
  'answer=B',
  'Rahim’s Galaxy',
  'device-uid-123',
  'opened_question_7',
  'secret-extra',
  'secret-tag',
  'source line with student@example.com',
  'a1b2c3d4e5f6a7b8c9d0e1f2a3b4',
  '/exam/attempt-1',
];

SentryEvent _plantedEvent() => SentryEvent(
  release: 'app.campus365.admissionaid@1.0.0+7',
  environment: 'production',
  platform: 'android',
  level: SentryLevel.fatal,
  transaction: '/exam/attempt-1',
  culprit: 'opened_question_7',
  message: SentryMessage('signed in as student@example.com'),
  user: SentryUser(id: 'device-uid-123', email: 'student@example.com', name: 'Test Student'),
  breadcrumbs: [
    Breadcrumb(message: 'opened_question_7', data: {'answer': 'B'}),
  ],
  tags: {'who': 'secret-tag'},
  // ignore: deprecated_member_use
  extra: {'x': 'secret-extra'},
  request: SentryRequest(url: 'https://c365.test/me?token=test-token-abc', headers: {'Authorization': 'Bearer x'}),
  exceptions: [
    SentryException(
      type: 'DioException',
      value:
          'GET https://course.test/api/v1/attempts?answer=B failed for student@example.com, phone 01712345678 '
          '(০১৭১২৩৪৫৬৭৮), Authorization: Bearer test-token-abc, '
          'jwt $_jwt, id a1b2c3d4e5f6a7b8c9d0e1f2a3b4',
      mechanism: Mechanism(type: 'FlutterError', handled: false, data: {'who': 'Test Student'}),
      stackTrace: SentryStackTrace(
        frames: [
          SentryStackFrame(
            function: 'AttemptSync.run',
            fileName: 'attempt_sync.dart',
            absPath: 'package:studyroom_course/features/result/data/attempt_sync.dart',
            lineNo: 42,
            colNo: 7,
            inApp: true,
            contextLine: 'source line with student@example.com',
            preContext: ['Test Student'],
            vars: {'email': 'student@example.com'},
          ),
        ],
      ),
    ),
  ],
  contexts: Contexts(
    device: SentryDevice(name: 'Rahim’s Galaxy', model: 'SM-X', deviceUniqueIdentifier: 'device-uid-123'),
    operatingSystem: SentryOperatingSystem(name: 'Android', version: '16', rawDescription: 'Test Student'),
    app: SentryApp(name: 'Admission Aid', version: '1.0.0', build: '7', deviceAppHash: 'device-uid-123'),
  ),
);

void main() {
  group('scrubEvent', () {
    final json = jsonEncode(scrubEvent(_plantedEvent()).toJson());

    test('keeps what a crash needs: type, stack, release, OS and app version', () {
      final event = scrubEvent(_plantedEvent());
      final e = event.exceptions!.single;
      expect(e.type, 'DioException');
      expect(e.stackTrace!.frames.single.function, 'AttemptSync.run');
      expect(e.stackTrace!.frames.single.lineNo, 42);
      expect(e.mechanism!.type, 'FlutterError');
      expect(e.mechanism!.handled, isFalse);
      expect(event.release, 'app.campus365.admissionaid@1.0.0+7');
      expect(event.environment, 'production');
      expect(event.level, SentryLevel.fatal);
      expect(event.contexts.operatingSystem!.version, '16');
      expect(event.contexts.app!.version, '1.0.0');
      expect(e.value, contains('GET https://course.test/api/v1/attempts?[query] failed'));
    });

    for (final secret in _secrets) {
      test('drops "$secret"', () => expect(json, isNot(contains(secret))));
    }

    test('drops the user, breadcrumbs, tags, extra, the request and the device', () {
      final event = scrubEvent(_plantedEvent());
      expect(event.user, isNull);
      expect(event.breadcrumbs, anyOf(isNull, isEmpty));
      expect(event.tags, anyOf(isNull, isEmpty));
      expect(event.request, isNull);
      expect(event.transaction, isNull);
      expect(event.culprit, isNull);
      expect(event.contexts.device, isNull);
      for (final key in ['user', 'breadcrumbs', 'tags', 'extra', 'request', 'transaction', 'culprit']) {
        expect(jsonDecode(json), isNot(contains(key)), reason: key);
      }
    });
  });

  group('scrubText', () {
    test('replaces emails, tokens, JWTs, URL queries, long ids and long numbers', () {
      expect(scrubText('mail student@example.com now'), 'mail [email] now');
      expect(scrubText('Authorization: Bearer abc.def'), isNot(contains('abc.def')));
      expect(scrubText('token=test-token-abc;'), 'token=[token];');
      expect(scrubText('x $_jwt y'), 'x [token] y');
      expect(scrubText('https://c365.test/me?uid=1#top'), 'https://c365.test/me?[query]');
      expect(scrubText('id a1b2c3d4e5f6a7b8c9d0e1f2a3b4'), 'id [id]');
      expect(scrubText('call 01712345678'), 'call [number]');
      expect(scrubText('call +880 1712-345678'), 'call [number]');
      expect(scrubText('ফোন ০১৭১২৩৪৫৬৭৮'), 'ফোন [number]');
      expect(scrubText('call 017.1234.5678'), 'call [number]');
      expect(scrubText('mail রহিম@example.com'), 'mail [email]');
      expect(scrubText('password=hunter2pass&x'), isNot(contains('hunter2pass')));
      expect(scrubText('{"password": "hunter2pass"}'), isNot(contains('hunter2pass')));
      expect(
        scrubText('api_key=abc123def; session=s3ss10n'),
        allOf(isNot(contains('abc123def')), isNot(contains('s3ss10n'))),
      );
      expect(scrubText('Cookie: sid=s3ss10n'), isNot(contains('s3ss10n')));
      expect(scrubText('refresh_token: r3fr3sh'), isNot(contains('r3fr3sh')));
      expect(scrubText('otp=123456'), 'otp=[token]');
      expect(scrubText('{"password": "two words here"}'), allOf(isNot(contains('two')), isNot(contains('words'))));
      expect(scrubText('Cookie: a=b; sid=xyz123'), isNot(contains('xyz123')));
      expect(scrubText('Authorization: Bearer abc.def'), 'Authorization: Bearer [token]');
      expect(scrubText('sent Bearer abc.def'), 'sent Bearer [token]');
    });

    test('keeps an ordinary error message as it is', () {
      const message = 'A RenderFlex overflowed by 42 pixels on the bottom. ConcurrentModificationError in 2026';
      expect(
        scrubText('Password is too short. A tokenizer error, session expired.'),
        'Password is too short. A tokenizer error, session expired.',
      );
      expect(scrubText(message), message);
    });

    test('cuts a long message', () {
      final text = scrubText('x ' * 1000);
      expect(text.length, maxScrubbedLength + 1);
      expect(text, endsWith('…'));
    });
  });
}
