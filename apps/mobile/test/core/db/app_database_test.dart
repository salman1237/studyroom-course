// F032: the on-device store for bundles and the last course lists (docs/Data_Model.md §2).
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/core/db/app_database.dart';

void main() {
  // Each test opens its own executor (memory, or its own file); the restart test needs two at once.
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  final t0 = DateTime.utc(2026, 12, 23, 10);

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  test('a bundle is stored and read back exactly', () async {
    await db.saveBundle(noteCode: 'DU_B_2025-26', release: 'v1', etag: '"v1:abc"', json: '{"a": "ক"}', at: t0);
    final row = (await db.bundle('DU_B_2025-26'))!;
    expect((row.release, row.etag, row.json, row.downloadedAt.toUtc()), ('v1', '"v1:abc"', '{"a": "ক"}', t0));
    expect(await db.bundle('DU_A_2025-26'), isNull);
  });

  test('a new release replaces the old copy: one row per set, the old answer keys are gone', () async {
    await db.saveBundle(noteCode: 'DU_B_2025-26', release: 'v1', etag: '"v1:abc"', json: '{"old": 1}', at: t0);
    await db.saveBundle(noteCode: 'DU_B_2025-26', release: 'v2', etag: null, json: '{"new": 1}', at: t0);
    final rows = await db.select(db.bundles).get();
    expect(rows, hasLength(1));
    expect((rows.single.release, rows.single.etag, rows.single.json), ('v2', null, '{"new": 1}'));
  });

  test('stored releases by set', () async {
    expect(await db.storedReleases(), isEmpty);
    await db.saveBundle(noteCode: 'A', release: 'v1', etag: null, json: '{}', at: t0);
    await db.saveBundle(noteCode: 'B', release: 'v3', etag: null, json: '{}', at: t0);
    expect(await db.storedReleases(), {'A': 'v1', 'B': 'v3'});
  });

  test('catalogue cache: write, replace, forget', () async {
    await db.cache('courses', '[1]', t0);
    await db.cache('courses', '[2]', t0.add(const Duration(hours: 1)));
    final row = (await db.cached('courses'))!;
    expect((row.json, row.fetchedAt.toUtc()), ('[2]', t0.add(const Duration(hours: 1))));
    await db.forget('courses');
    expect(await db.cached('courses'), isNull);
  });

  test('a bundle on disk is still there after the app restarts (offline after a kill)', () async {
    final dir = await Directory.systemTemp.createTemp('studyroom_db');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/studyroom.sqlite');
    final first = AppDatabase(NativeDatabase(file));
    await first.saveBundle(noteCode: 'DU_B_2025-26', release: 'v1', etag: '"v1:abc"', json: '{"q": 1}', at: t0);
    await first.close();
    final again = AppDatabase(NativeDatabase(file));
    addTearDown(again.close);
    expect((await again.bundle('DU_B_2025-26'))!.json, '{"q": 1}');
  });
}
