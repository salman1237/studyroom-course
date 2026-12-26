import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_database.dart';

/// The papers a student saved (F093, Past papers' "Saved"): a drift preference holding their note codes (Data_Model
/// §2). Private, so cleared at sign-out with the student's other data.
abstract interface class SavedPapersStore {
  /// The saved note codes; an empty set when none is saved or the stored value can't be read as a list of them.
  Future<Set<String>> read();
  Future<void> write(Set<String> noteCodes);
  Future<void> clear();
}

class DbSavedPapersStore implements SavedPapersStore {
  const DbSavedPapersStore(this._db);

  final AppDatabase _db;

  @override
  Future<Set<String>> read() async {
    final text = await _db.preference(Preference.savedPapers);
    if (text == null) return {};
    try {
      final value = jsonDecode(text);
      return value is List ? {...value.whereType<String>()} : {};
    } on FormatException {
      return {};
    }
  }

  @override
  Future<void> write(Set<String> noteCodes) => noteCodes.isEmpty
      ? _db.clearPreference(Preference.savedPapers)
      : _db.setPreference(Preference.savedPapers, jsonEncode([...noteCodes]..sort()));

  @override
  Future<void> clear() => _db.clearPreference(Preference.savedPapers);
}

final savedPapersStoreProvider = Provider<SavedPapersStore>(
  (ref) => DbSavedPapersStore(ref.watch(appDatabaseProvider)),
);
