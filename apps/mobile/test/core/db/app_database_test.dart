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

  test('preferences: set, replace, clear', () async {
    expect(await db.preference(Preference.targetCourseId), isNull);
    await db.setPreference(Preference.targetCourseId, 'DU-A-bn');
    await db.setPreference(Preference.targetCourseId, 'DU-A-en');
    expect(await db.preference(Preference.targetCourseId), 'DU-A-en');
    expect(await db.select(db.preferences).get(), hasLength(1));
    await db.clearPreference(Preference.targetCourseId);
    expect(await db.preference(Preference.targetCourseId), isNull);
  });

  test('a version 1 database (F032) is upgraded in place: stored bundles stay, preferences work', () async {
    final dir = await Directory.systemTemp.createTemp('studyroom_db_v1');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/studyroom.sqlite');
    // The schema version 1 shipped (F032), written as drift wrote it, with one stored bundle.
    final v1 = AppDatabase(
      NativeDatabase(
        file,
        setup: (raw) {
          if (raw.userVersion != 0) return;
          raw.execute(
            'CREATE TABLE bundles (note_code TEXT NOT NULL, release TEXT NOT NULL, etag TEXT NULL, '
            'json TEXT NOT NULL, downloaded_at INTEGER NOT NULL, PRIMARY KEY (note_code))',
          );
          raw.execute(
            'CREATE TABLE catalog_cache (key TEXT NOT NULL, json TEXT NOT NULL, fetched_at INTEGER NOT NULL, '
            'PRIMARY KEY (key))',
          );
          raw.execute("INSERT INTO bundles VALUES ('DU_B_2025-26', 'v1', '\"v1:abc\"', '{\"q\": 1}', 1798000000)");
          raw.userVersion = 1;
        },
      ),
    );
    addTearDown(v1.close);
    expect((await v1.bundle('DU_B_2025-26'))!.json, '{"q": 1}');
    await v1.setPreference(Preference.targetCourseId, 'DU-A-bn');
    expect(await v1.preference(Preference.targetCourseId), 'DU-A-bn');
    final version = await v1.customSelect('PRAGMA user_version').getSingle();
    expect(version.data.values.single, 2);
  });
}
