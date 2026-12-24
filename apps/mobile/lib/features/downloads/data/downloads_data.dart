import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/app_database.dart';

/// The papers stored on this phone (FR-3.5, F063), newest download first, read again whenever one is downloaded,
/// replaced or deleted ([AppDatabase.bundlesChanged]). It listens before its first read, so a change made while that
/// read runs is read again too; reads run one after the other. Public content (bundles survive sign-out): the list is
/// the same signed in or in the demo.
final downloadsProvider = StreamProvider.autoDispose<List<StoredDownload>>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final out = StreamController<List<StoredDownload>>();
  var reading = Future<void>.value();
  void read() {
    reading = reading.then((_) async {
      try {
        final list = await db.downloads();
        if (!out.isClosed) out.add(list);
      } on Object catch (e, s) {
        if (!out.isClosed) out.addError(e, s);
      }
    });
  }

  final changed = db.bundlesChanged.listen((_) => read());
  read();
  ref.onDispose(() {
    changed.cancel();
    out.close();
  });
  return out.stream;
}, retry: (_, _) => null);

/// Deletes a download (F063). Exams keep their own copy of the paper they ran (D-030): results, reviews and a running
/// exam are untouched; practice, Fix my mistakes and Past papers' "Saved on this phone" follow (bundlesChanged).
final deleteDownloadProvider = Provider<Future<void> Function(String noteCode)>(
  (ref) =>
      (noteCode) => ref.read(appDatabaseProvider).deleteBundle(noteCode),
);
