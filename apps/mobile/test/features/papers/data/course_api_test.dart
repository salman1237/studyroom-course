// F032: the app's course-service client. Every response is faked by a dio adapter; nothing calls a real server.
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/core/api/course_api.dart';

import '../../../helpers/auth_fakes.dart';
import '../../../helpers/catalog_fixtures.dart';
import '../../../helpers/fake_http.dart';

void main() {
  late FakeAdapter adapter;
  late MemoryTokenStore tokens;
  late CourseApi api;

  setUp(() {
    adapter = FakeAdapter(json(200, coursePage([courseJson()])));
    tokens = MemoryTokenStore('test-token');
    api = CourseApi.forBase('http://course.test', tokens);
    api.dio.httpClientAdapter = adapter;
  });

  Matcher throwsA_<T>([int? status]) =>
      throwsA(isA<T>().having((e) => (e as CourseApiException).status, 'status', status));

  group('courses', () {
    test('sends the bearer token and asks for pages of 100', () async {
      final list = await api.courses();
      expect(list.single.id, 'DU-B-bn');
      expect(list.single.title.bn, 'ঢাবি খ ইউনিট (মানবিক)');
      final request = adapter.requests.single;
      expect(request.path, '/api/v1/courses');
      expect(request.queryParameters, {'page': 1, 'per_page': 100});
      expect(request.headers['Authorization'], 'Bearer test-token');
      expect(request.headers.containsKey('If-None-Match'), isFalse);
    });

    test('follows the pages until total', () async {
      adapter.reply = (r) => json(200, {
        'items': [courseJson(id: 'C${r.queryParameters['page']}')],
        'page': r.queryParameters['page'],
        'per_page': 1,
        'total': 3,
      })(r);
      expect([for (final c in await api.courses()) c.id], ['C1', 'C2', 'C3']);
      expect(adapter.requests, hasLength(3));
    });

    test('an empty page ends the list; more pages than any real catalogue is refused, never cut short', () async {
      adapter.reply = json(200, {'items': <Object>[], 'page': 1, 'per_page': 100, 'total': 5});
      expect(await api.courses(), isEmpty);
      adapter.reply = (r) => json(200, {
        'items': [courseJson(id: 'C${r.queryParameters['page']}')],
        'page': r.queryParameters['page'],
        'per_page': 1,
        'total': 1000,
      })(r);
      await expectLater(api.courses(), throwsA_<CourseApiRequestError>(200));
    });

    test('a course without the fields the app needs is refused', () async {
      for (final bad in [
        {'items': 'x', 'total': 1},
        {'items': <Object>[], 'total': '1'},
        coursePage([
          {...courseJson(), 'language': 'fr'},
        ]),
        coursePage([
          {...courseJson(), 'title': 'DU'},
        ]),
        coursePage([
          {...courseJson(), 'set_count': '1'},
        ]),
      ]) {
        adapter.reply = json(200, bad);
        await expectLater(api.courses(), throwsA_<CourseApiRequestError>(200), reason: '$bad');
      }
      adapter.reply = text(200, 'not json');
      await expectLater(api.courses(), throwsA_<CourseApiRequestError>(200));
    });
  });

  group('statuses', () {
    test(
      '401 → sign in again; 404 → not served; 408, 429, 5xx, timeout, offline → unavailable; others → error',
      () async {
        for (final (status, matcher) in [
          (401, throwsA_<CourseApiUnauthorized>(401)),
          (404, throwsA_<CourseApiNotFound>(404)),
          (408, throwsA_<CourseApiUnavailable>(408)),
          (429, throwsA_<CourseApiUnavailable>(429)),
          (500, throwsA_<CourseApiUnavailable>(500)),
          (503, throwsA_<CourseApiUnavailable>(503)),
          (400, throwsA_<CourseApiRequestError>(400)),
          (403, throwsA_<CourseApiRequestError>(403)),
          (422, throwsA_<CourseApiRequestError>(422)),
        ]) {
          adapter.reply = json(status, {
            'error': {'code': 'x', 'message': 'm', 'details': <String, Object>{}},
          });
          await expectLater(api.courses(), matcher, reason: '$status');
          await expectLater(api.course('DU-B-bn'), matcher, reason: '$status');
          await expectLater(api.bundle('DU_B_2025-26'), matcher, reason: '$status');
        }
        for (final type in [
          DioExceptionType.connectionTimeout,
          DioExceptionType.receiveTimeout,
          DioExceptionType.connectionError,
          DioExceptionType.unknown,
        ]) {
          adapter.reply = dioFails(type);
          await expectLater(api.bundle('DU_B_2025-26'), throwsA_<CourseApiUnavailable>(), reason: '$type');
        }
      },
    );

    test('no stored token, a token that cannot be a header, or unreadable storage: nothing is sent', () async {
      for (final setup in <void Function()>[
        () => tokens.token = null,
        () => tokens.token = 'bad token\n',
        () => tokens
          ..token = 'test-token'
          ..failRead = true,
      ]) {
        setup();
        await expectLater(api.courses(), throwsA_<CourseApiUnauthorized>());
      }
      expect(adapter.requests, isEmpty);
    });

    test('errors name the endpoint and status only, never the token', () async {
      adapter.reply = json(401, {'error': 'test-token'});
      try {
        await api.courses();
        fail('expected an error');
      } on CourseApiException catch (e) {
        expect(e.toString(), 'CourseApiUnauthorized(courses, 401)');
      }
    });

    test('no redirects (they would carry the token elsewhere) and no logging interceptor', () {
      expect(api.dio.options.followRedirects, isFalse);
      expect(api.dio.interceptors.map((i) => i.runtimeType), Dio().interceptors.map((i) => i.runtimeType));
    });
  });

  group('course detail', () {
    test('the course with its sets in course-service order', () async {
      adapter.reply = json(200, courseDetailJson());
      final detail = await api.course('DU-B-bn');
      expect(adapter.requests.single.path, '/api/v1/courses/DU-B-bn');
      expect(detail.course.id, 'DU-B-bn');
      final set = detail.sets.single;
      expect(
        (set.noteCode, set.release, set.questionCount, set.heldCount, set.negativeMarking, set.twinNoteCode),
        ('DU_B_2025-26', 'v1-2026-12-14', 60, 2, '0.25', null),
      );
      expect(set.yearLabel.en, '2025–26');
    });

    test('a set without the fields the app needs is refused', () async {
      for (final change in <String, Object?>{
        'negative_marking': 0.25, // a number would be read as a double
        'question_count': '60',
        'set_label': 3,
        'twin_note_code': 1,
        'year_label': {'en': '2025–26'},
      }.entries) {
        final body = courseDetailJson();
        (body['sets']! as List<Map<String, Object?>>).single[change.key] = change.value;
        adapter.reply = json(200, body);
        await expectLater(api.course('DU-B-bn'), throwsA_<CourseApiRequestError>(200), reason: change.key);
      }
    });

    test('a negative mark that is not a decimal ≥ 0 with at most 2 places is refused, never shown', () async {
      for (final text in ['abc', '-0.25', '0.333', '', '1e-1']) {
        final body = courseDetailJson();
        (body['sets']! as List<Map<String, Object?>>).single['negative_marking'] = text;
        adapter.reply = json(200, body);
        await expectLater(api.course('DU-B-bn'), throwsA_<CourseApiRequestError>(200), reason: text);
      }
      for (final text in ['0.00', '0.2', '0.25', '1']) {
        final body = courseDetailJson();
        (body['sets']! as List<Map<String, Object?>>).single['negative_marking'] = text;
        adapter.reply = json(200, body);
        expect((await api.course('DU-B-bn')).sets.single.negativeMarking, text, reason: text);
      }
    });

    test('an id that is not a plain code is never put in the path', () async {
      for (final id in ['../me', 'DU-B-bn?x=1', 'DU B', '']) {
        await expectLater(api.course(id), throwsA_<CourseApiNotFound>(), reason: id);
        await expectLater(api.bundle(id), throwsA_<CourseApiNotFound>(), reason: id);
      }
      expect(adapter.requests, isEmpty);
    });
  });

  group('bundle', () {
    test('200: the exact text served, with its ETag', () async {
      final body = bundleText('DU_B_2025-26', 'v1-2026-12-14');
      adapter.reply = text(
        200,
        body,
        headers: {
          'etag': ['"v1-2026-12-14:0123456789abcdef"'],
        },
      );
      final response = await api.bundle('DU_B_2025-26') as BundleBody;
      expect(adapter.requests.single.path, '/api/v1/sets/DU_B_2025-26/bundle');
      expect(response.bundle.json, body);
      expect(response.bundle.release, 'v1-2026-12-14');
      expect(response.etag, '"v1-2026-12-14:0123456789abcdef"');
    });

    test('a stored copy is revalidated with If-None-Match; 304 → not modified', () async {
      adapter.reply = text(304, '');
      expect(await api.bundle('DU_B_2025-26', ifNoneMatch: '"v1:abc"'), isA<BundleNotModified>());
      expect(adapter.requests.single.headers['If-None-Match'], '"v1:abc"');
    });

    test('304 to a request without a tag is not a bundle', () async {
      adapter.reply = text(304, '');
      await expectLater(api.bundle('DU_B_2025-26'), throwsA_<CourseApiRequestError>(304));
    });

    test('a tag that cannot be a header is not sent', () async {
      adapter.reply = text(200, bundleText('DU_B_2025-26', 'v1'));
      await api.bundle('DU_B_2025-26', ifNoneMatch: 'bad\ntag');
      expect(adapter.requests.single.headers.containsKey('If-None-Match'), isFalse);
    });

    test('no ETag header → stored without one', () async {
      adapter.reply = text(200, bundleText('DU_B_2025-26', 'v1'));
      expect((await api.bundle('DU_B_2025-26') as BundleBody).etag, isNull);
    });

    test('a body that is not this set\'s bundle is refused', () async {
      for (final body in [
        'not json',
        '[]',
        bundleText('DU_A_2025-26', 'v1'), // another set
        bundleText('DU_B_2025-26', ''), // no release
        bundleText('DU_B_2025-26', 'v1', schema: 'studyroom.bundle/2'),
        bundleText('DU_B_2025-26', 'v1', questions: false),
      ]) {
        adapter.reply = text(200, body);
        await expectLater(api.bundle('DU_B_2025-26'), throwsA_<CourseApiRequestError>(200), reason: body);
      }
    });
  });

  group('attempts (F039)', () {
    const payload = '{"attempt_id":"6f1c3b9e-2a4d-4c8e-9f00-1234567890ab","note_code":"DU_A_2025-26","answers":{}}';
    const id = '6f1c3b9e-2a4d-4c8e-9f00-1234567890ab';

    test('POST /api/v1/attempts: the body exactly as queued, as JSON, with the token the caller checked', () async {
      adapter.reply = text(200, '{"attempt_id":"$id"}');
      tokens.token = 'stored-token'; // not this one: the caller's is sent
      expect(await api.submitAttempt(payload, token: 'checked-token'), '{"attempt_id":"$id"}');
      final request = adapter.requests.single;
      expect(request.method, 'POST');
      expect(request.path, '/api/v1/attempts');
      expect(request.data, payload);
      expect(request.contentType, startsWith('application/json'));
      expect(request.headers['Authorization'], 'Bearer checked-token');
    });

    test(
      'POST: 401 → sign in again; 409 → conflict; 404, 422 → error; 408, 429, 5xx, timeout, offline → unavailable',
      () async {
        for (final (status, matcher) in [
          (401, throwsA_<CourseApiUnauthorized>(401)),
          (409, throwsA_<CourseApiConflict>(409)),
          (404, throwsA_<CourseApiNotFound>(404)),
          (422, throwsA_<CourseApiRequestError>(422)),
          (408, throwsA_<CourseApiUnavailable>(408)),
          (429, throwsA_<CourseApiUnavailable>(429)),
          (500, throwsA_<CourseApiUnavailable>(500)),
          (503, throwsA_<CourseApiUnavailable>(503)),
        ]) {
          adapter.reply = json(status, {'detail': 'x'});
          await expectLater(api.submitAttempt(payload, token: 't'), matcher, reason: '$status');
        }
        for (final type in [
          DioExceptionType.connectionTimeout,
          DioExceptionType.sendTimeout,
          DioExceptionType.receiveTimeout,
          DioExceptionType.connectionError,
          DioExceptionType.unknown,
        ]) {
          adapter.reply = dioFails(type);
          await expectLater(api.submitAttempt(payload, token: 't'), throwsA_<CourseApiUnavailable>(), reason: '$type');
        }
      },
    );

    test('POST: a 2xx without a body is an error, never an empty result', () async {
      adapter.reply = text(200, '');
      await expectLater(api.submitAttempt(payload, token: 't'), throwsA_<CourseApiRequestError>(200));
    });

    test(
      "GET /api/v1/attempts/{id} with the caller's token; 404 → not found; an id that isn't one is never sent",
      () async {
        adapter.reply = text(200, '{"attempt_id":"$id","answers":[]}');
        expect(await api.attempt(id, token: 'checked-token'), '{"attempt_id":"$id","answers":[]}');
        final request = adapter.requests.single;
        expect(request.method, 'GET');
        expect(request.path, '/api/v1/attempts/$id');
        expect(request.headers['Authorization'], 'Bearer checked-token');
        adapter.reply = json(404, {'detail': 'x'});
        await expectLater(api.attempt(id, token: 't'), throwsA_<CourseApiNotFound>(404));
        await expectLater(api.attempt('../courses', token: 't'), throwsA_<CourseApiNotFound>());
        expect(adapter.requests, hasLength(2));
      },
    );

    test('a token that would break the header is never sent', () async {
      await expectLater(api.submitAttempt(payload, token: 'bad\ntoken'), throwsA_<CourseApiUnauthorized>());
      expect(adapter.requests, isEmpty);
    });
  });
}
