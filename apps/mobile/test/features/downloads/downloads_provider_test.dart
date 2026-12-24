// F063: the Downloads list misses no change, even one made while its first read is still running.
import 'dart:async';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/features/downloads/data/downloads_data.dart';

/// A database whose first [downloads] read takes what is stored, then waits for [gate] before answering.
class _SlowFirstRead extends AppDatabase {
  _SlowFirstRead() : super(NativeDatabase.memory());

  final gate = Completer<void>();
  var reads = 0;

  @override
  Future<List<StoredDownload>> downloads() async {
    final list = await super.downloads();
    if (reads++ == 0) await gate.future;
    return list;
  }
}

void main() {
  test('a paper saved while the first read runs is listed when it ends', () async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final db = _SlowFirstRead();
    final c = ProviderContainer(overrides: [appDatabaseProvider.overrideWithValue(db)]);
    addTearDown(() async {
      c.dispose();
      await db.close();
    });
    final seen = <List<String>>[];
    c.listen(downloadsProvider, (_, next) {
      if (next case AsyncData(:final value)) seen.add([for (final d in value) d.noteCode]);
    }, fireImmediately: true);
    await pumpEventQueue();
    expect(db.reads, 1, reason: 'the first read is waiting');
    await db.saveBundle(noteCode: 'NEW', release: 'v1', etag: null, json: '{}', at: DateTime.utc(2026, 12, 24));
    db.gate.complete();
    for (var i = 0; i < 20 && (seen.isEmpty || seen.last.isEmpty); i++) {
      await pumpEventQueue();
    }
    expect(seen.first, isEmpty, reason: 'the first read began before the save');
    expect(seen.last, ['NEW'], reason: 'the save during it was read again');
  });
}
