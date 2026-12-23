import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_database.dart';

/// Where the chosen target (a course id) is kept: a drift preference (Data_Model §2). Cleared at sign-out with the
/// student's other data, so the next student on this phone chooses their own.
abstract interface class TargetStore {
  Future<String?> read();
  Future<void> write(String courseId);
  Future<void> clear();
}

class DbTargetStore implements TargetStore {
  const DbTargetStore(this._db);

  final AppDatabase _db;

  @override
  Future<String?> read() => _db.preference(Preference.targetCourseId);

  @override
  Future<void> write(String courseId) => _db.setPreference(Preference.targetCourseId, courseId);

  @override
  Future<void> clear() => _db.clearPreference(Preference.targetCourseId);
}

final targetStoreProvider = Provider<TargetStore>((ref) => DbTargetStore(ref.watch(appDatabaseProvider)));
