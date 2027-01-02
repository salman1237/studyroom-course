// F032: the on-device store for bundles and the last course lists (docs/Data_Model.md §2).
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/db/exam_store.dart';
import 'package:studyroom_course/domain/timer.dart';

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
    expect(version.data.values.single, 8);
  });

  test('a version 2 database (F031) is upgraded in place: bundles and the target stay, exams can be stored', () async {
    final dir = await Directory.systemTemp.createTemp('studyroom_db_v2');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/studyroom.sqlite');
    // The schema version 2 shipped (F031), written as drift wrote it.
    final v2 = AppDatabase(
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
          raw.execute('CREATE TABLE preferences (key TEXT NOT NULL, value TEXT NOT NULL, PRIMARY KEY (key))');
          raw.execute("INSERT INTO bundles VALUES ('DU_B_2025-26', 'v1', NULL, '{\"q\": 1}', 1798000000)");
          raw.execute("INSERT INTO preferences VALUES ('targetCourseId', 'DU-B-bn')");
          raw.userVersion = 2;
        },
      ),
    );
    addTearDown(v2.close);
    expect((await v2.bundle('DU_B_2025-26'))!.json, '{"q": 1}');
    expect(await v2.preference(Preference.targetCourseId), 'DU-B-bn');
    final store = ExamStore(v2);
    Future<void> start(String id) => store.create(
      ExamSessionsCompanion.insert(
        attemptId: id,
        courseId: 'DU-B-bn',
        noteCode: 'DU_B_2025-26',
        release: 'v1',
        mode: 'mock',
        demo: false,
        startedAt: t0,
        endAt: t0.add(const Duration(minutes: 45)),
        seenMs: 0,
        status: 'running',
        bundle: '{}',
      ),
    );
    await start('a1');
    await store.saveAnswer(
      attemptId: 'a1',
      questionId: 'q1',
      choice: 'B',
      flagged: false,
      at: t0,
      seen: Duration.zero,
      boot: null,
    );
    expect((await store.answers('a1')).single.choice, 'B');
    final running = await store.running();
    expect((running!.startedAt.toUtc(), running.endAt.toUtc()), (t0, t0.add(const Duration(minutes: 45))));
    await expectLater(
      v2.customStatement(
        "INSERT INTO exam_sessions (attempt_id, course_id, note_code, release, mode, demo, started_at, end_at, "
        "seen_ms, status, bundle) VALUES ('raw', 'x', 'x', 'x', 'mock', 0, 0, 0, 0, 'running', '{}')",
      ),
      throwsA(isA<SqliteException>()),
      reason: 'the upgrade adds the one-running-exam index too',
    );
    final version = await v2.customSelect('PRAGMA user_version').getSingle();
    expect(version.data.values.single, 8);
  });

  test('a version 3 database (F037 first build) gains the boot clock columns; a running exam in it stays', () async {
    final dir = await Directory.systemTemp.createTemp('studyroom_db_v3');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/studyroom.sqlite');
    final v3 = AppDatabase(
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
          raw.execute('CREATE TABLE preferences (key TEXT NOT NULL, value TEXT NOT NULL, PRIMARY KEY (key))');
          raw.execute(
            'CREATE TABLE exam_sessions (attempt_id TEXT NOT NULL, course_id TEXT NOT NULL, note_code TEXT NOT NULL, '
            'release TEXT NOT NULL, mode TEXT NOT NULL, demo INTEGER NOT NULL CHECK (demo IN (0, 1)), '
            'started_at INTEGER NOT NULL, end_at INTEGER NOT NULL, seen_ms INTEGER NOT NULL, submitted_at INTEGER NULL, '
            'status TEXT NOT NULL, bundle TEXT NOT NULL, PRIMARY KEY (attempt_id))',
          );
          raw.execute(
            'CREATE TABLE exam_answers (attempt_id TEXT NOT NULL REFERENCES exam_sessions (attempt_id) ON DELETE CASCADE, '
            'question_id TEXT NOT NULL, choice TEXT NULL, flagged INTEGER NOT NULL CHECK (flagged IN (0, 1)), '
            'updated_at INTEGER NOT NULL, PRIMARY KEY (attempt_id, question_id))',
          );
          raw.execute(
            'CREATE TABLE attempt_results (attempt_id TEXT NOT NULL REFERENCES exam_sessions (attempt_id) ON DELETE '
            'CASCADE, result_json TEXT NOT NULL, source TEXT NOT NULL, PRIMARY KEY (attempt_id))',
          );
          raw.execute("CREATE UNIQUE INDEX one_running_exam ON exam_sessions (status) WHERE status = 'running'");
          raw.execute(
            "INSERT INTO exam_sessions VALUES ('a1', 'DU-B-bn', 'DU_B_2025-26', 'v1', 'mock', 1, 1798016400, "
            "1798019100, 600000, NULL, 'running', '{}')",
          );
          raw.execute("INSERT INTO exam_answers VALUES ('a1', 'q1', 'C', 1, 1798016500)");
          raw.userVersion = 3;
        },
      ),
    );
    addTearDown(v3.close);
    final store = ExamStore(v3);
    final running = (await store.running())!;
    expect((running.attemptId, running.seenMs, running.bootCount, running.bootMs), ('a1', 600000, null, null));
    expect((await store.answers('a1')).single.choice, 'C');
    await store.saveSeen('a1', const Duration(minutes: 11), const BootReading(3, Duration(hours: 2)));
    final saved = (await store.running())!;
    expect((saved.seenMs, saved.bootCount, saved.bootMs), (660000, 3, 7200000));
    final version = await v3.customSelect('PRAGMA user_version').getSingle();
    expect(version.data.values.single, 8);
  });

  test('a version 4 database (F037) gains the owner column and the send queue; a submitted exam in it stays', () async {
    final dir = await Directory.systemTemp.createTemp('studyroom_db_v4');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/studyroom.sqlite');
    final v4 = AppDatabase(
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
          raw.execute('CREATE TABLE preferences (key TEXT NOT NULL, value TEXT NOT NULL, PRIMARY KEY (key))');
          raw.execute(
            'CREATE TABLE exam_sessions (attempt_id TEXT NOT NULL, course_id TEXT NOT NULL, note_code TEXT NOT NULL, '
            'release TEXT NOT NULL, mode TEXT NOT NULL, demo INTEGER NOT NULL CHECK (demo IN (0, 1)), '
            'started_at INTEGER NOT NULL, end_at INTEGER NOT NULL, seen_ms INTEGER NOT NULL, submitted_at INTEGER NULL, '
            'status TEXT NOT NULL, bundle TEXT NOT NULL, boot_count INTEGER NULL, boot_ms INTEGER NULL, '
            'PRIMARY KEY (attempt_id))',
          );
          raw.execute(
            'CREATE TABLE exam_answers (attempt_id TEXT NOT NULL REFERENCES exam_sessions (attempt_id) ON DELETE CASCADE, '
            'question_id TEXT NOT NULL, choice TEXT NULL, flagged INTEGER NOT NULL CHECK (flagged IN (0, 1)), '
            'updated_at INTEGER NOT NULL, PRIMARY KEY (attempt_id, question_id))',
          );
          raw.execute(
            'CREATE TABLE attempt_results (attempt_id TEXT NOT NULL REFERENCES exam_sessions (attempt_id) ON DELETE '
            'CASCADE, result_json TEXT NOT NULL, source TEXT NOT NULL, PRIMARY KEY (attempt_id))',
          );
          raw.execute("CREATE UNIQUE INDEX one_running_exam ON exam_sessions (status) WHERE status = 'running'");
          raw.execute(
            "INSERT INTO exam_sessions VALUES ('a1', 'DU-B-bn', 'DU_B_2025-26', 'v1', 'mock', 0, 1798016400, "
            "1798019100, 600000, 1798018000, 'submitted', '{}', NULL, NULL)",
          );
          raw.execute("INSERT INTO attempt_results VALUES ('a1', '{}', 'local')");
          raw.userVersion = 4;
        },
      ),
    );
    addTearDown(v4.close);
    final store = ExamStore(v4);
    final exam = (await store.exam('a1'))!;
    expect((exam.status, exam.ownerUid), ('submitted', null));
    expect((await store.result('a1'))!.source, 'local');
    // the old exam has no owner yet (the next launch check claims it); submitted before the queue existed, it is never
    // queued: only developer phones have such exams (D-037)
    await store.claimUnowned('uid-1');
    expect((await store.exam('a1'))!.ownerUid, 'uid-1');
    expect(await store.queuedCount(), 0);
    final version = await v4.customSelect('PRAGMA user_version').getSingle();
    expect(version.data.values.single, 8);
  });

  test('a version 5 database (F039) gains the correction notices (F052); its exams stay', () async {
    final dir = await Directory.systemTemp.createTemp('studyroom_v5_');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/studyroom.sqlite');
    final v5 = AppDatabase(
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
          raw.execute('CREATE TABLE preferences (key TEXT NOT NULL, value TEXT NOT NULL, PRIMARY KEY (key))');
          raw.execute(
            'CREATE TABLE exam_sessions (attempt_id TEXT NOT NULL, course_id TEXT NOT NULL, note_code TEXT NOT NULL, '
            'release TEXT NOT NULL, mode TEXT NOT NULL, demo INTEGER NOT NULL CHECK (demo IN (0, 1)), '
            'owner_uid TEXT NULL, started_at INTEGER NOT NULL, end_at INTEGER NOT NULL, seen_ms INTEGER NOT NULL, '
            'boot_count INTEGER NULL, boot_ms INTEGER NULL, submitted_at INTEGER NULL, status TEXT NOT NULL, '
            'bundle TEXT NOT NULL, PRIMARY KEY (attempt_id))',
          );
          raw.execute(
            'CREATE TABLE exam_answers (attempt_id TEXT NOT NULL REFERENCES exam_sessions (attempt_id) ON DELETE CASCADE, '
            'question_id TEXT NOT NULL, choice TEXT NULL, flagged INTEGER NOT NULL CHECK (flagged IN (0, 1)), '
            'updated_at INTEGER NOT NULL, PRIMARY KEY (attempt_id, question_id))',
          );
          raw.execute(
            'CREATE TABLE attempt_results (attempt_id TEXT NOT NULL REFERENCES exam_sessions (attempt_id) ON DELETE '
            'CASCADE, result_json TEXT NOT NULL, source TEXT NOT NULL, PRIMARY KEY (attempt_id))',
          );
          raw.execute(
            'CREATE TABLE sync_queue (id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, kind TEXT NOT NULL, '
            'attempt_id TEXT NOT NULL UNIQUE REFERENCES exam_sessions (attempt_id) ON DELETE CASCADE, '
            'payload TEXT NOT NULL, tries INTEGER NOT NULL, next_try_at INTEGER NOT NULL, last_error_code TEXT NULL)',
          );
          raw.execute("CREATE UNIQUE INDEX one_running_exam ON exam_sessions (status) WHERE status = 'running'");
          raw.execute(
            "INSERT INTO exam_sessions (attempt_id, course_id, note_code, release, mode, demo, owner_uid, started_at, "
            "end_at, seen_ms, submitted_at, status, bundle) VALUES ('a1', 'DU-B-bn', 'DU_B_2025-26', 'v1', 'mock', 0, "
            "'uid-1', 1798016400, 1798019100, 600000, 1798018000, 'synced', '{}')",
          );
          raw.execute("INSERT INTO attempt_results VALUES ('a1', '{}', 'server')");
          raw.userVersion = 5;
        },
      ),
    );
    addTearDown(v5.close);
    final store = ExamStore(v5);
    expect((await store.exam('a1'))!.status, 'synced');
    expect(await store.correctionNotices('DU-B-bn'), isEmpty);
    expect(
      await store.applyCorrection(
        attemptId: 'a1',
        uid: 'uid-1',
        noteCode: 'DU_B_2025-26',
        release: 'v2',
        bundleJson: '{"v": 2}',
        resultJson: '{"mark": "2.00"}',
        at: t0,
        oldMark: '1.00',
        newMark: '2.00',
      ),
      isTrue,
    );
    expect((await store.correctionNotices('DU-B-bn')).single.newMark, '2.00');
    expect((await store.exam('a1'))!.release, 'v2');
    final version = await v5.customSelect('PRAGMA user_version').getSingle();
    expect(version.data.values.single, 8);
  });

  test('a version 6 database (F052) gains the ranked clock offset (F050); a running exam in it stays', () async {
    final dir = await Directory.systemTemp.createTemp('studyroom_v6_');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/studyroom.sqlite');
    final v6 = AppDatabase(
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
          raw.execute('CREATE TABLE preferences (key TEXT NOT NULL, value TEXT NOT NULL, PRIMARY KEY (key))');
          raw.execute(
            'CREATE TABLE exam_sessions (attempt_id TEXT NOT NULL, course_id TEXT NOT NULL, note_code TEXT NOT NULL, '
            'release TEXT NOT NULL, mode TEXT NOT NULL, demo INTEGER NOT NULL CHECK (demo IN (0, 1)), '
            'owner_uid TEXT NULL, started_at INTEGER NOT NULL, end_at INTEGER NOT NULL, seen_ms INTEGER NOT NULL, '
            'boot_count INTEGER NULL, boot_ms INTEGER NULL, submitted_at INTEGER NULL, status TEXT NOT NULL, '
            'bundle TEXT NOT NULL, PRIMARY KEY (attempt_id))',
          );
          raw.execute(
            'CREATE TABLE exam_answers (attempt_id TEXT NOT NULL REFERENCES exam_sessions (attempt_id) ON DELETE CASCADE, '
            'question_id TEXT NOT NULL, choice TEXT NULL, flagged INTEGER NOT NULL CHECK (flagged IN (0, 1)), '
            'updated_at INTEGER NOT NULL, PRIMARY KEY (attempt_id, question_id))',
          );
          raw.execute(
            'CREATE TABLE attempt_results (attempt_id TEXT NOT NULL REFERENCES exam_sessions (attempt_id) ON DELETE '
            'CASCADE, result_json TEXT NOT NULL, source TEXT NOT NULL, PRIMARY KEY (attempt_id))',
          );
          raw.execute(
            'CREATE TABLE sync_queue (id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, kind TEXT NOT NULL, '
            'attempt_id TEXT NOT NULL UNIQUE REFERENCES exam_sessions (attempt_id) ON DELETE CASCADE, '
            'payload TEXT NOT NULL, tries INTEGER NOT NULL, next_try_at INTEGER NOT NULL, last_error_code TEXT NULL)',
          );
          raw.execute(
            'CREATE TABLE correction_notices (attempt_id TEXT NOT NULL REFERENCES exam_sessions (attempt_id) ON DELETE '
            'CASCADE, course_id TEXT NOT NULL, note_code TEXT NOT NULL, old_mark TEXT NOT NULL, new_mark TEXT NOT NULL, '
            'created_at INTEGER NOT NULL, PRIMARY KEY (attempt_id))',
          );
          raw.execute("CREATE UNIQUE INDEX one_running_exam ON exam_sessions (status) WHERE status = 'running'");
          raw.execute(
            "INSERT INTO exam_sessions (attempt_id, course_id, note_code, release, mode, demo, owner_uid, started_at, "
            "end_at, seen_ms, submitted_at, status, bundle) VALUES ('a1', 'DU-B-bn', 'DU_B_2025-26', 'v1', 'mock', 0, "
            "'uid-1', 1798016400, 1798019100, 600000, NULL, 'running', '{}')",
          );
          raw.userVersion = 6;
        },
      ),
    );
    addTearDown(v6.close);
    final store = ExamStore(v6);
    final running = (await store.running())!;
    expect(running.attemptId, 'a1');
    expect(running.clockOffsetMs, isNull, reason: 'an exam from before is not a ranked mock');
    await store.saveSeen('a1', const Duration(minutes: 11), null);
    expect((await store.running())!.seenMs, 660000);
    final version = await v6.customSelect('PRAGMA user_version').getSingle();
    expect(version.data.values.single, 8);
  });

  test('a version 7 database (F050) gains the practices to hand in (F132); a running exam in it stays', () async {
    final dir = await Directory.systemTemp.createTemp('studyroom_v7_');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/studyroom.sqlite');
    final v7 = AppDatabase(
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
          raw.execute('CREATE TABLE preferences (key TEXT NOT NULL, value TEXT NOT NULL, PRIMARY KEY (key))');
          raw.execute(
            'CREATE TABLE exam_sessions (attempt_id TEXT NOT NULL, course_id TEXT NOT NULL, note_code TEXT NOT NULL, '
            'release TEXT NOT NULL, mode TEXT NOT NULL, demo INTEGER NOT NULL CHECK (demo IN (0, 1)), '
            'owner_uid TEXT NULL, started_at INTEGER NOT NULL, end_at INTEGER NOT NULL, seen_ms INTEGER NOT NULL, '
            'boot_count INTEGER NULL, boot_ms INTEGER NULL, clock_offset_ms INTEGER NULL, submitted_at INTEGER NULL, status TEXT NOT NULL, '
            'bundle TEXT NOT NULL, PRIMARY KEY (attempt_id))',
          );
          raw.execute(
            'CREATE TABLE exam_answers (attempt_id TEXT NOT NULL REFERENCES exam_sessions (attempt_id) ON DELETE CASCADE, '
            'question_id TEXT NOT NULL, choice TEXT NULL, flagged INTEGER NOT NULL CHECK (flagged IN (0, 1)), '
            'updated_at INTEGER NOT NULL, PRIMARY KEY (attempt_id, question_id))',
          );
          raw.execute(
            'CREATE TABLE attempt_results (attempt_id TEXT NOT NULL REFERENCES exam_sessions (attempt_id) ON DELETE '
            'CASCADE, result_json TEXT NOT NULL, source TEXT NOT NULL, PRIMARY KEY (attempt_id))',
          );
          raw.execute(
            'CREATE TABLE sync_queue (id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, kind TEXT NOT NULL, '
            'attempt_id TEXT NOT NULL UNIQUE REFERENCES exam_sessions (attempt_id) ON DELETE CASCADE, '
            'payload TEXT NOT NULL, tries INTEGER NOT NULL, next_try_at INTEGER NOT NULL, last_error_code TEXT NULL)',
          );
          raw.execute(
            'CREATE TABLE correction_notices (attempt_id TEXT NOT NULL REFERENCES exam_sessions (attempt_id) ON DELETE '
            'CASCADE, course_id TEXT NOT NULL, note_code TEXT NOT NULL, old_mark TEXT NOT NULL, new_mark TEXT NOT NULL, '
            'created_at INTEGER NOT NULL, PRIMARY KEY (attempt_id))',
          );
          raw.execute("CREATE UNIQUE INDEX one_running_exam ON exam_sessions (status) WHERE status = 'running'");
          raw.execute(
            "INSERT INTO exam_sessions (attempt_id, course_id, note_code, release, mode, demo, owner_uid, started_at, "
            "end_at, seen_ms, submitted_at, status, bundle) VALUES ('a1', 'DU-B-bn', 'DU_B_2025-26', 'v1', 'mock', 0, "
            "'uid-1', 1798016400, 1798019100, 600000, NULL, 'running', '{}')",
          );
          raw.userVersion = 7;
        },
      ),
    );
    addTearDown(v7.close);
    final store = ExamStore(v7);
    final running = (await store.running())!;
    expect(running.attemptId, 'a1');
    await store.addPractice('{}', ownerUid: 'uid-1');
    expect((await store.nextPractice('uid-1'))!.payload, '{}');
    final version = await v7.customSelect('PRAGMA user_version').getSingle();
    expect(version.data.values.single, 8);
  });

  test('answers and results go with their exam (foreign keys on)', () async {
    final store = ExamStore(db);
    await store.create(
      ExamSessionsCompanion.insert(
        attemptId: 'a1',
        courseId: 'x',
        noteCode: 'x',
        release: 'x',
        mode: 'mock',
        demo: false,
        startedAt: t0,
        endAt: t0.add(const Duration(minutes: 1)),
        seenMs: 0,
        status: 'running',
        bundle: '{}',
      ),
    );
    await expectLater(
      db.customStatement(
        "INSERT INTO exam_answers (attempt_id, question_id, choice, flagged, updated_at) VALUES ('nope', 'q', 'A', 0, 0)",
      ),
      throwsA(isA<SqliteException>()),
    );
  });
}
