import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

part 'app_database.g.dart';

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
/// (the same for every student): survives sign-out. Keys: `courses`, `course:<course_id>`.
@DataClassName('CachedCatalog')
class CatalogCache extends Table {
  TextColumn get key => text()();
  TextColumn get json => text()();
  DateTimeColumn get fetchedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

@DriftDatabase(tables: [Bundles, CatalogCache])
class AppDatabase extends _$AppDatabase {
  /// Tests open `NativeDatabase.memory()`.
  AppDatabase(super.executor);

  AppDatabase.onDevice() : super(driftDatabase(name: 'studyroom'));

  @override
  int get schemaVersion => 1;

  Future<StoredBundle?> bundle(String noteCode) =>
      (select(bundles)..where((b) => b.noteCode.equals(noteCode))).getSingleOrNull();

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
  }) => into(bundles).insertOnConflictUpdate(
    BundlesCompanion.insert(noteCode: noteCode, release: release, etag: Value(etag), json: json, downloadedAt: at),
  );

  Future<CachedCatalog?> cached(String key) =>
      (select(catalogCache)..where((c) => c.key.equals(key))).getSingleOrNull();

  Future<void> cache(String key, String json, DateTime at) =>
      into(catalogCache).insertOnConflictUpdate(CatalogCacheCompanion.insert(key: key, json: json, fetchedAt: at));

  Future<void> forget(String key) => (delete(catalogCache)..where((c) => c.key.equals(key))).go();
}

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase.onDevice();
  ref.onDispose(db.close);
  return db;
});
