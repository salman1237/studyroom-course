import 'dart:async';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

part 'app_database.g.dart';

/// A stored bundle as the Downloads screen lists it (F063): no questions. The labels are null when the stored text
/// lacks them (a damaged copy): the screen still lists it by its note code, so it can be deleted.
class StoredDownload {
  const StoredDownload({
    required this.noteCode,
    required this.release,
    required this.downloadedAt,
    required this.bytes,
    this.yearEn,
    this.yearBn,
    this.setLabel,
    this.language,
    this.university,
    this.unitEn,
    this.unitBn,
    this.readable = true,
    this.answersWithheld = false,
  });

  final String noteCode;
  final String release;
  final DateTime downloadedAt;
  final int bytes;
  final String? yearEn;
  final String? yearBn;
  final String? setLabel;
  final String? language;
  final String? university;
  final String? unitEn;
  final String? unitBn;

  /// False for a stored text that isn't JSON or has no list of questions (a damaged copy): it can't open, offline or
  /// not. A copy with its questions can still fail the app's full check; that is rare and not looked for here.
  final bool readable;

  /// A ranked-only paper's copy, served without its answers (`answers_withheld`, F050): a ranked mock starts on
  /// course-service, never from this copy.
  final bool answersWithheld;
}

/// A set's bundle as last downloaded (docs/Data_Model.md §2). Public content: survives sign-out (Rule B6).
@DataClassName('StoredBundle')
class Bundles extends Table {
  TextColumn get noteCode => text()();
  TextColumn get release => text()();

  /// The `ETag` course-service sent with [json]; null when it sent none (then the next open downloads again).
  TextColumn get etag => text().nullable()();

  /// The bundle exactly as served.
  TextColumn get json => text()();
  DateTimeColumn get downloadedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {noteCode};
}

/// The last course list and course details course-service returned, so the papers list opens offline. Public content
/// (the same for every student): survives sign-out. Keys: `courses`, `course:<course_id>`; the university guide's
/// body and tag (F076): `guide`, `guide:etag`.
@DataClassName('CachedCatalog')
class CatalogCache extends Table {
  TextColumn get key => text()();
  TextColumn get json => text()();
  DateTimeColumn get fetchedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

/// Small settings by key (Data_Model §2 "plain preferences"): the chosen target (F031), language and theme (F044).
/// Never a token, a uid or an
/// answer (Rule B3). Keys are the [Preference] names.
@DataClassName('StoredPreference')
class Preferences extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

enum Preference {
  /// The course id the student chose (`DU-A-bn`); cleared at sign-out.
  targetCourseId,

  /// The app language chosen in Settings (`en` / `bn`); none is Bangla (D-095). Kept at sign-out (not private).
  language,

  /// The theme chosen in Settings (`light` / `dark`); none follows the phone. Kept at sign-out (not private).
  theme,

  /// The time of the once-a-day study reminder (`20:00`, F059). A setting of this phone, kept at sign-out (not private).
  reminderTime,

  /// How often the study reminders come (a `ReminderFrequency` name, F127); none: every three hours, or daily when
  /// only [reminderTime] is there (from before). A setting of this phone, kept at sign-out (not private).
  reminderFrequency,

  /// `yes` once the phone was asked for permission to notify (F127), so it is asked by itself only once.
  reminderAsked,

  /// The student's answer to "send crash reports?" (`on` / `off`, F062); none: not asked yet, nothing sent. A setting
  /// of this phone, kept at sign-out (not private).
  crashReports,

  /// `yes` once the three-step introduction was finished or skipped (F091); none: show it before the target. A
  /// setting of this phone, kept at sign-out (not private).
  onboardingSeen,

  /// The papers the student saved from their details (F093): a JSON list of note codes; none: nothing saved. Private
  /// (which papers a student keeps): cleared at sign-out.
  savedPapers,

  /// The colour of the student's sheet chosen in Settings (a `SheetColor` name, F109); none: pencil yellow. A setting
  /// of this phone, kept at sign-out (not private).
  sheetColor,

  /// Which accounts joined the StudyRoom from this phone (F132), as one-way marks in a JSON list, so each joins once and
  /// none is named. Kept at sign-out.
  joinedRoom,

  /// Which of the signed-in student's choices course-service doesn't have yet (F134), as JSON, with a one-way mark of whose
  /// they are. Stays when a session expires, so a change made offline is sent after they sign in again; cleared at sign-out.
  choicesKept,
}

/// A mock as started on this phone (Exam_Engine_Spec §3, FR-4.4/4.5). Private: wiped at sign-out (Rule B6). At most
/// one row is `running` (a partial unique index). Times are whole seconds in UTC.
@DataClassName('StoredExam')
@TableIndex.sql("CREATE UNIQUE INDEX one_running_exam ON exam_sessions (status) WHERE status = 'running'")
class ExamSessions extends Table {
  /// Client-generated UUID v4, the attempt id course-service keys on (idempotency).
  TextColumn get attemptId => text()();

  /// The target the exam was started from.
  TextColumn get courseId => text()();
  TextColumn get noteCode => text()();
  TextColumn get release => text()();

  /// `mock`, `ranked` (F050: a ranked mock, started and marked on course-service), or `drill` (F041: one session per
  /// set a subject drill draws from).
  TextColumn get mode => text()();

  /// Started in a demo session: never sent to course-service.
  BoolColumn get demo => boolean()();

  /// The Campus365 uid of the student who started it (F039); null in demo, or when the uid wasn't known yet (an
  /// install upgraded while offline: the next launch check claims it). Only the owner's token ever sends it, and a
  /// sign-in by someone else removes it (D-037).
  TextColumn get ownerUid => text().nullable()();
  DateTimeColumn get startedAt => dateTime()();

  /// Saved before question 1 and never changed.
  DateTimeColumn get endAt => dateTime()();

  /// The largest elapsed time read so far, in milliseconds: a clock moved backward never gives it back.
  IntColumn get seenMs => integer()();

  /// The phone's boot count and boot clock (ms) when [seenMs] was saved (D-035); null without a boot clock.
  IntColumn get bootCount => integer().nullable()();
  IntColumn get bootMs => integer().nullable()();

  /// A ranked mock (F050): course-service's clock minus the phone's, in ms, measured at its start. Its start and end
  /// are stored on the phone's clock; the hand-in is sent on the server's (+ this). Null for every other exam.
  IntColumn get clockOffsetMs => integer().nullable()();
  DateTimeColumn get submittedAt => dateTime().nullable()();

  /// `running` (a mock), `drilling` (an open drill session), `submitted` or `synced` ([ExamStatus]).
  TextColumn get status => text()();

  /// The paper exactly as started (its own release), whatever later replaces the set in `bundles` (D-030).
  TextColumn get bundle => text()();

  @override
  Set<Column<Object>> get primaryKey => {attemptId};
}

/// One question's state in an exam, written on every tap before the screen changes (FR-4.5).
@DataClassName('StoredAnswer')
class ExamAnswers extends Table {
  TextColumn get attemptId => text().references(ExamSessions, #attemptId, onDelete: KeyAction.cascade)();
  TextColumn get questionId => text()();

  /// The option chosen (A-D, or A-E on a five-option question, F105), or null (blank).
  TextColumn get choice => text().nullable()();
  BoolColumn get flagged => boolean()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {attemptId, questionId};
}

/// The result of a submitted exam: graded on the phone first (`local`); the server's result replaces it (F039). An exam
/// the phone could not grade (rules changed by an update) has no row until the server grades it.
@DataClassName('StoredResult')
class AttemptResults extends Table {
  TextColumn get attemptId => text().references(ExamSessions, #attemptId, onDelete: KeyAction.cascade)();
  TextColumn get resultJson => text()();

  /// `local` or `server`.
  TextColumn get source => text()();

  @override
  Set<Column<Object>> get primaryKey => {attemptId};
}

/// A submitted attempt waiting to be sent to course-service (F039, NFR-R3). One row per attempt; it goes with its exam.
/// [payload] is the request body built once at submit and resent unchanged (API_Design: idempotency by `attempt_id`).
@DataClassName('QueuedAttempt')
class SyncQueue extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// `attempt`.
  TextColumn get kind => text()();
  TextColumn get attemptId => text().unique().references(ExamSessions, #attemptId, onDelete: KeyAction.cascade)();
  TextColumn get payload => text()();
  IntColumn get tries => integer()();
  DateTimeColumn get nextTryAt => dateTime()();

  /// The last failure as a code (`unavailable`, `http_422`, …): never a body or a token (Rule B2).
  TextColumn get lastErrorCode => text().nullable()();
}

/// A mock whose mark changed because course-service corrected its paper's answer key (F052): Course home says so until
/// the student dismisses it. One row per attempt; it goes with its exam (sign-out wipe, another student's sign-in).
@DataClassName('StoredCorrectionNotice')
class CorrectionNotices extends Table {
  TextColumn get attemptId => text().references(ExamSessions, #attemptId, onDelete: KeyAction.cascade)();
  TextColumn get courseId => text()();
  TextColumn get noteCode => text()();

  /// Exact decimal text as course-service sent it: the mark the phone showed before, and the corrected one.
  TextColumn get oldMark => text()();
  TextColumn get newMark => text()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {attemptId};
}

/// A finished question-bank practice not handed in yet (F130, F132): it goes once course-service has it. Private: wiped at
/// sign-out, and never sent for anyone but [ownerUid].
@DataClassName('PendingPractice')
class PendingPractices extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// As an exam's owner: null when the uid wasn't known yet.
  TextColumn get ownerUid => text().nullable()();

  /// The `POST /bank/practices` body, built once and resent unchanged (its `practice_id` makes that safe).
  TextColumn get payload => text()();
}

@DriftDatabase(
  tables: [
    Bundles,
    CatalogCache,
    Preferences,
    ExamSessions,
    ExamAnswers,
    AttemptResults,
    SyncQueue,
    CorrectionNotices,
    PendingPractices,
  ],
)
class AppDatabase extends _$AppDatabase {
  /// Tests open `NativeDatabase.memory()`.
  AppDatabase(super.executor);

  AppDatabase.onDevice() : super(driftDatabase(name: 'studyroom'));

  /// 1: bundles, catalog_cache (F032). 2: preferences (F031). 3: exam_sessions, exam_answers, attempt_results (F037).
  /// 4: exam_sessions.boot_count, boot_ms (F037, D-035). 5: exam_sessions.owner_uid, sync_queue (F039, D-037). 6: correction_notices (F052, D-047).
  /// 7: exam_sessions.clock_offset_ms (F050). 8: pending_practices (F132).
  @override
  int get schemaVersion => 8;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      if (from < 2) await m.createTable(preferences);
      if (from < 3) {
        await m.createTable(examSessions); // already with the version 5 columns
        await m.createTable(examAnswers);
        await m.createTable(attemptResults);
        await m.create(oneRunningExam);
      } else {
        if (from < 4) {
          await m.addColumn(examSessions, examSessions.bootCount);
          await m.addColumn(examSessions, examSessions.bootMs);
        }
        if (from < 5) await m.addColumn(examSessions, examSessions.ownerUid);
        if (from < 7) await m.addColumn(examSessions, examSessions.clockOffsetMs);
      }
      if (from < 5) await m.createTable(syncQueue);
      if (from < 6) await m.createTable(correctionNotices);
      if (from < 8) await m.createTable(pendingPractices);
    },
    beforeOpen: (details) => customStatement('PRAGMA foreign_keys = ON'),
  );

  Future<StoredBundle?> bundle(String noteCode) =>
      (select(bundles)..where((b) => b.noteCode.equals(noteCode))).getSingleOrNull();

  final _bundlesChanged = StreamController<void>.broadcast(sync: true);

  /// Fires after [saveBundle] (a set downloaded or replaced by a new release) and [deleteBundle] (a download deleted,
  /// F063): practice reads its papers again (F041).
  Stream<void> get bundlesChanged => _bundlesChanged.stream;

  /// Every stored bundle without its questions (FR-3.5, F063): what it is, its release, when it was downloaded and the
  /// bytes its text takes (UTF-8). The labels are read inside SQLite, so no paper is parsed in Dart. Newest first.
  Future<List<StoredDownload>> downloads() => _downloads().get();

  Selectable<StoredDownload> _downloads() {
    // A damaged copy (not JSON) makes json_extract fail: its labels read as null instead, and it is still listed.
    String field(String path, String as) => "CASE WHEN json_valid(json) THEN json_extract(json, '\$.$path') END AS $as";
    return customSelect(
      'SELECT note_code, release, downloaded_at, length(CAST(json AS BLOB)) AS bytes, '
      '${field('academic_year.en', 'year_en')}, ${field('academic_year.bn', 'year_bn')}, '
      '${field('set_label', 'set_label')}, ${field('language', 'language')}, '
      '${field('university.code', 'university')}, ${field('unit.en', 'unit_en')}, ${field('unit.bn', 'unit_bn')}, '
      "CASE WHEN json_valid(json) THEN json_type(json, '\$.questions') = 'array' ELSE 0 END AS readable, "
      "${field('answers_withheld', 'withheld')} "
      'FROM bundles ORDER BY downloaded_at DESC, note_code',
      readsFrom: {bundles},
    ).map(
      (r) => StoredDownload(
        noteCode: r.read<String>('note_code'),
        release: r.read<String>('release'),
        downloadedAt: r.read<DateTime>('downloaded_at'),
        bytes: r.read<int>('bytes'),
        yearEn: _text(r, 'year_en'),
        yearBn: _text(r, 'year_bn'),
        setLabel: _text(r, 'set_label'),
        language: _text(r, 'language'),
        university: _text(r, 'university'),
        unitEn: _text(r, 'unit_en'),
        unitBn: _text(r, 'unit_bn'),
        readable: r.data['readable'] == 1,
        answersWithheld: r.data['withheld'] == 1,
      ),
    );
  }

  static String? _text(QueryRow r, String column) {
    final value = r.data[column];
    return value is String ? value : null;
  }

  /// Deletes the stored copy of a set (F063). Exams keep their own copy of the paper they ran (D-030), so results and
  /// reviews stay; the set downloads again when it is opened online.
  Future<void> deleteBundle(String noteCode) async {
    await (delete(bundles)..where((b) => b.noteCode.equals(noteCode))).go();
    _bundlesChanged.add(null);
  }

  /// note_code → release of every stored bundle.
  Future<Map<String, String>> storedReleases() async {
    final rows = await (selectOnly(bundles)..addColumns([bundles.noteCode, bundles.release])).get();
    return {for (final r in rows) r.read(bundles.noteCode)!: r.read(bundles.release)!};
  }

  /// Replaces the stored copy of a set: one row per set, so an old release's answer keys are never kept.
  Future<void> saveBundle({
    required String noteCode,
    required String release,
    required String? etag,
    required String json,
    required DateTime at,
  }) async {
    await into(bundles).insertOnConflictUpdate(
      BundlesCompanion.insert(noteCode: noteCode, release: release, etag: Value(etag), json: json, downloadedAt: at),
    );
    _bundlesChanged.add(null);
  }

  @override
  Future<void> close() async {
    await _bundlesChanged.close();
    await _preferencesChanged.close();
    await _preferencesRestored.close();
    return super.close();
  }

  Future<CachedCatalog?> cached(String key) =>
      (select(catalogCache)..where((c) => c.key.equals(key))).getSingleOrNull();

  Future<void> cache(String key, String json, DateTime at) =>
      into(catalogCache).insertOnConflictUpdate(CatalogCacheCompanion.insert(key: key, json: json, fetchedAt: at));

  Future<void> forget(String key) => (delete(catalogCache)..where((c) => c.key.equals(key))).go();

  Future<String?> preference(Preference key) async =>
      (await (select(preferences)..where((p) => p.key.equals(key.name))).getSingleOrNull())?.value;

  Future<void> setPreference(Preference key, String value) async {
    await into(preferences).insertOnConflictUpdate(PreferencesCompanion.insert(key: key.name, value: value));
    if (!_preferencesChanged.isClosed) _preferencesChanged.add(key);
  }

  Future<void> clearPreference(Preference key) async {
    await (delete(preferences)..where((p) => p.key.equals(key.name))).go();
    if (!_preferencesChanged.isClosed) _preferencesChanged.add(key);
  }

  final _preferencesChanged = StreamController<Preference>.broadcast(sync: true);

  /// Fires with each preference saved or cleared here, not for those that came from the account.
  Stream<Preference> get preferencesChanged => _preferencesChanged.stream;

  final _preferencesRestored = StreamController<void>.broadcast(sync: true);

  /// Fires after [restorePreferences]: what shows a preference reads it again.
  Stream<void> get preferencesRestored => _preferencesRestored.stream;

  /// Stores what came back with the student's account (F134), together; null: back to the default.
  Future<void> restorePreferences(Map<Preference, String?> values) async {
    if (values.isEmpty) return;
    await transaction(() async {
      for (final MapEntry(:key, :value) in values.entries) {
        if (value == null) {
          await (delete(preferences)..where((p) => p.key.equals(key.name))).go();
        } else {
          await into(preferences).insertOnConflictUpdate(PreferencesCompanion.insert(key: key.name, value: value));
        }
      }
    });
    if (!_preferencesRestored.isClosed) _preferencesRestored.add(null);
  }
}

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase.onDevice();
  ref.onDispose(db.close);
  return db;
});
