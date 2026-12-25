// F076: the guide comes from course-service without a token, is stored on the phone with its ETag, revalidated, and
// opens offline from the last download (NFR-R1).
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/features/universities/data/guide_repository.dart';

import '../../helpers/auth_fakes.dart';
import '../../helpers/fake_http.dart';
import '../../helpers/guide_fakes.dart';

void main() {
  late FakeAdapter adapter;
  late AppDatabase db;
  late RemoteGuideRepository repo;
  late MemoryTokenStore tokens;
  var now = DateTime.utc(2026, 12, 25, 10);

  final v1 = guideText([university('DU')]);
  final v2 = guideText([university('DU'), university('RU')]);
  Map<String, List<String>> tag(String t) => {
    'etag': [t],
  };
  final offline = dioFails(DioExceptionType.connectionError);

  setUp(() {
    now = DateTime.utc(2026, 12, 25, 10);
    adapter = FakeAdapter(text(200, v1, headers: tag('"g1"')));
    tokens = MemoryTokenStore('test-token');
    final api = CourseApi.forBase('http://course.test', tokens)..dio.httpClientAdapter = adapter;
    db = AppDatabase(NativeDatabase.memory());
    repo = RemoteGuideRepository(api, db, clock: () => now);
  });
  tearDown(() => db.close());

  test('downloads GET /api/v1/guide without the bearer token and stores the exact text and its tag', () async {
    final copy = await repo.load();
    expect(copy.guide.universities.map((u) => u.id), ['DU']);
    expect(copy.offline, isFalse);
    final request = adapter.requests.single;
    expect(request.path, '/api/v1/guide');
    expect(request.headers.containsKey('Authorization'), isFalse, reason: 'public facts: no token sent');
    expect(request.headers.containsKey('If-None-Match'), isFalse);
    expect((await db.cached(RemoteGuideRepository.bodyKey))!.json, v1);
    expect((await db.cached(RemoteGuideRepository.etagKey))!.json, '"g1"');
  });

  test('works signed out (no token stored)', () async {
    tokens.token = null;
    expect((await repo.load()).guide.universities, hasLength(1));
  });

  test('next load revalidates with the tag: 304 → the stored copy, nothing rewritten', () async {
    await repo.load();
    final first = (await db.cached(RemoteGuideRepository.bodyKey))!.fetchedAt;
    now = now.add(const Duration(days: 1));
    adapter.reply = text(304, '');
    final copy = await repo.load();
    expect(copy.guide.universities.single.id, 'DU');
    expect(copy.offline, isFalse);
    expect(adapter.requests.last.headers['If-None-Match'], '"g1"');
    expect((await db.cached(RemoteGuideRepository.bodyKey))!.fetchedAt, first);
    expect(copy.fetchedAt, first, reason: 'when it was downloaded, not when it was checked');
  });

  test('a changed guide replaces the stored copy and its tag; no tag sent back → the old one is forgotten', () async {
    await repo.load();
    adapter.reply = text(200, v2);
    expect((await repo.load()).guide.universities, hasLength(2));
    expect((await db.cached(RemoteGuideRepository.bodyKey))!.json, v2);
    expect(await db.cached(RemoteGuideRepository.etagKey), isNull);
  });

  test('offline → the last download, marked offline with when it was downloaded', () async {
    await repo.load();
    adapter.reply = offline;
    final copy = await repo.load();
    expect(copy.offline, isTrue);
    expect(copy.fetchedAt!.toUtc(), now);
    expect(copy.guide.universities.single.id, 'DU');
  });

  test('something else answering (a portal page, a 5xx) → the last download', () async {
    await repo.load();
    adapter.reply = text(200, '<html>Login to Wi-Fi</html>');
    expect((await repo.load()).offline, isTrue);
    adapter.reply = text(502, 'bad gateway');
    expect((await repo.load()).offline, isTrue);
    expect((await db.cached(RemoteGuideRepository.bodyKey))!.json, v1, reason: 'the portal page is never stored');
  });

  test('offline with nothing stored → the error reaches the screen', () async {
    adapter.reply = offline;
    await expectLater(repo.load(), throwsA(isA<CourseApiUnavailable>()));
  });

  test('a 404 (an older course-service) is not hidden behind the stored copy', () async {
    await repo.load();
    adapter.reply = text(404, '{}');
    await expectLater(repo.load(), throwsA(isA<CourseApiNotFound>()));
  });

  test('a damaged stored copy counts as none: downloaded again with no tag', () async {
    await db.cache(RemoteGuideRepository.bodyKey, '{broken', now);
    await db.cache(RemoteGuideRepository.etagKey, '"old"', now);
    await repo.load();
    expect(adapter.requests.single.headers.containsKey('If-None-Match'), isFalse);
    expect((await db.cached(RemoteGuideRepository.bodyKey))!.json, v1);
  });

  test('a tag unsafe to send back (control characters) is neither stored nor sent', () async {
    adapter.reply = text(200, v1, headers: tag('"g1"\u0007'));
    await repo.load();
    expect(await db.cached(RemoteGuideRepository.etagKey), isNull);
    await db.cache(RemoteGuideRepository.etagKey, 'bad tag\r\nX-Evil: 1', now);
    adapter.reply = text(200, v1);
    await repo.load();
    expect(adapter.requests.last.headers.containsKey('If-None-Match'), isFalse);
  });

  test('a 304 to a request with no tag is refused, not taken as current', () async {
    adapter.reply = text(304, '');
    await expectLater(repo.load(), throwsA(isA<CourseApiRequestError>()));
  });
}
