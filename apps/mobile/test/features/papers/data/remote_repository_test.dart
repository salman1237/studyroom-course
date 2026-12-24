// F032: signed in, sets come from course-service and are stored; a stored set opens with no network (NFR-R1).
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/features/papers/data/papers_repository.dart';

import '../../../helpers/auth_fakes.dart';
import '../../../helpers/catalog_fixtures.dart';
import '../../../helpers/fake_http.dart';

void main() {
  late FakeAdapter adapter;
  late AppDatabase db;
  late RemotePapersRepository repo;
  var now = DateTime.utc(2026, 12, 23, 10);

  const code = 'DU_B_2025-26';
  final v1 = bundleText(code, 'v1-2026-12-14');
  final v2 = bundleText(code, 'v2-2026-12-20');
  Map<String, List<String>> tag(String t) => {
    'etag': [t],
  };
  final offline = dioFails(DioExceptionType.connectionError);

  setUp(() {
    now = DateTime.utc(2026, 12, 23, 10);
    adapter = FakeAdapter(text(200, v1, headers: tag('"v1:aaaa"')));
    final api = CourseApi.forBase('http://course.test', MemoryTokenStore('test-token'))
      ..dio.httpClientAdapter = adapter;
    db = AppDatabase(NativeDatabase.memory());
    repo = RemotePapersRepository(api, db, clock: () => now);
  });
  tearDown(() => db.close());

  group('bundles', () {
    test('first open downloads and stores the exact text with its tag', () async {
      final bundle = await repo.bundle(code);
      expect(bundle.json, v1);
      final row = (await db.bundle(code))!;
      expect((row.release, row.etag, row.json, row.downloadedAt.toUtc()), ('v1-2026-12-14', '"v1:aaaa"', v1, now));
      expect(adapter.requests.single.headers.containsKey('If-None-Match'), isFalse);
      expect(await repo.downloaded(), {code: 'v1-2026-12-14'});
    });

    test('next open revalidates with the tag; 304 → the stored copy, nothing rewritten', () async {
      await repo.bundle(code);
      final first = (await db.bundle(code))!.downloadedAt;
      now = now.add(const Duration(days: 1));
      adapter.reply = text(304, '');
      expect((await repo.bundle(code)).json, v1);
      expect(adapter.requests.last.headers['If-None-Match'], '"v1:aaaa"');
      expect((await db.bundle(code))!.downloadedAt, first);
    });

    test('a new release replaces the stored copy', () async {
      await repo.bundle(code);
      adapter.reply = text(200, v2, headers: tag('"v2:bbbb"'));
      expect((await repo.bundle(code)).release, 'v2-2026-12-20');
      final rows = await db.select(db.bundles).get();
      expect((rows.single.release, rows.single.etag, rows.single.json), ('v2-2026-12-20', '"v2:bbbb"', v2));
    });

    test(
      'a download or a new release fires bundlesChanged (Practice reads its papers again, F041); 304 does not',
      () async {
        var saved = 0;
        final sub = db.bundlesChanged.listen((_) => saved++);
        addTearDown(sub.cancel);
        await repo.bundle(code);
        expect(saved, 1);
        adapter.reply = text(304, '');
        await repo.bundle(code);
        expect(saved, 1); // nothing saved, nothing to read again
        adapter.reply = text(200, v2, headers: tag('"v2:bbbb"'));
        await repo.bundle(code);
        expect(saved, 2);
      },
    );

    test('offline (airplane mode, timeout, 503): the stored copy opens', () async {
      await repo.bundle(code);
      for (final reply in [offline, dioFails(DioExceptionType.connectionTimeout), json(503, {})]) {
        adapter.reply = reply;
        expect((await repo.bundle(code)).json, v1);
      }
    });

    test('captive portal (a redirect, or an HTML page with 200): the stored copy opens', () async {
      await repo.bundle(code);
      for (final reply in [
        text(
          302,
          '',
          headers: {
            'location': ['http://portal.test/login'],
          },
        ),
        text(200, '<html>Sign in to Wi-Fi</html>'),
      ]) {
        adapter.reply = reply;
        expect((await repo.bundle(code)).json, v1);
      }
      adapter.reply = text(200, '<html>Sign in to Wi-Fi</html>');
      await db.delete(db.bundles).go();
      await expectLater(repo.bundle(code), throwsA(isA<CourseApiRequestError>()));
    });

    test('offline and never downloaded: the error reaches the caller', () async {
      adapter.reply = offline;
      await expectLater(repo.bundle(code), throwsA(isA<CourseApiUnavailable>()));
      expect(await repo.downloaded(), isEmpty);
    });

    test('a damaged stored copy is never served: it is downloaded again without a tag', () async {
      await db.saveBundle(noteCode: code, release: 'v1', etag: '"v1:aaaa"', json: '{"broken"', at: now);
      expect((await repo.bundle(code)).json, v1);
      expect(adapter.requests.single.headers.containsKey('If-None-Match'), isFalse);
      adapter.reply = offline;
      await db.saveBundle(noteCode: code, release: 'v1', etag: '"v1:aaaa"', json: '{"broken"', at: now);
      await expectLater(repo.bundle(code), throwsA(isA<CourseApiUnavailable>()));
    });

    test('signed out by the server (401) or not served (404): no fallback to the stored copy', () async {
      await repo.bundle(code);
      adapter.reply = json(401, {});
      await expectLater(repo.bundle(code), throwsA(isA<CourseApiUnauthorized>()));
      adapter.reply = json(404, {});
      await expectLater(repo.bundle(code), throwsA(isA<CourseApiNotFound>()));
    });

    test('the server sent no tag: stored, and the next open downloads again', () async {
      adapter.reply = text(200, v1);
      await repo.bundle(code);
      expect((await db.bundle(code))!.etag, isNull);
      await repo.bundle(code);
      expect(adapter.requests.last.headers.containsKey('If-None-Match'), isFalse);
    });
  });

  group('course lists', () {
    test('fresh lists are stored; offline, the last stored list is shown and marked offline', () async {
      adapter.reply = json(200, coursePage([courseJson()]));
      final fresh = await repo.courses();
      expect((fresh.offline, fresh.value.single.id), (false, 'DU-B-bn'));
      adapter.reply = offline;
      final stored = await repo.courses();
      expect(
        (stored.offline, stored.fetchedAt?.toUtc(), stored.value.single.title.bn),
        (true, now, 'ঢাবি খ ইউনিট (মানবিক)'),
      );
    });

    test('captive portal: the stored lists are shown, marked offline', () async {
      adapter.reply = json(200, coursePage([courseJson()]));
      await repo.courses();
      adapter.reply = json(200, courseDetailJson());
      await repo.course('DU-B-bn');
      adapter.reply = text(200, '<html>Sign in to Wi-Fi</html>');
      expect((await repo.courses()).offline, isTrue);
      expect((await repo.course('DU-B-bn')).offline, isTrue);
    });

    test('course detail offline: the stored sets, the same fields', () async {
      adapter.reply = json(200, courseDetailJson());
      await repo.course('DU-B-bn');
      adapter.reply = offline;
      final stored = await repo.course('DU-B-bn');
      expect(stored.offline, isTrue);
      expect(stored.value.toJson(), courseDetailJson());
    });

    test('offline with nothing stored, or a damaged stored list: the error reaches the caller', () async {
      adapter.reply = offline;
      await expectLater(repo.courses(), throwsA(isA<CourseApiUnavailable>()));
      await db.cache('courses', '[{"id": 1}]', now);
      await expectLater(repo.courses(), throwsA(isA<CourseApiUnavailable>()));
      await db.cache('course:DU-B-bn', 'not json', now);
      await expectLater(repo.course('DU-B-bn'), throwsA(isA<CourseApiUnavailable>()));
    });

    test('a course no longer served (404) is forgotten, so it is not listed offline either', () async {
      adapter.reply = json(200, courseDetailJson());
      await repo.course('DU-B-bn');
      adapter.reply = json(404, {});
      await expectLater(repo.course('DU-B-bn'), throwsA(isA<CourseApiNotFound>()));
      adapter.reply = offline;
      await expectLater(repo.course('DU-B-bn'), throwsA(isA<CourseApiUnavailable>()));
    });

    test('401 never falls back to the stored list', () async {
      adapter.reply = json(200, coursePage([courseJson()]));
      await repo.courses();
      adapter.reply = json(401, {});
      await expectLater(repo.courses(), throwsA(isA<CourseApiUnauthorized>()));
    });
  });
}
