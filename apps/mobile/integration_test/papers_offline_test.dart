// F032 on the phone (Testing_Standards §9): the drift store works on Android, a stored set survives closing the
// database, and the demo sets load from the real APK assets. Run: flutter test integration_test/papers_offline_test.dart
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/features/papers/data/papers_repository.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  testWidgets('a stored bundle is read back after the database is closed and opened again', (tester) async {
    // A file of its own in the app's temp folder, deleted at the end: the app's own database is never touched.
    final dir = await Directory.systemTemp.createTemp('f032_check');
    addTearDown(() => dir.delete(recursive: true));
    final options = DriftNativeOptions(databasePath: () async => '${dir.path}/check.sqlite');
    final first = AppDatabase(driftDatabase(name: 'check', native: options));
    await first.saveBundle(
      noteCode: 'DU_B_2025-26',
      release: 'v1',
      etag: '"v1:abc"',
      json: '{"text": "ঢাকা"}',
      at: DateTime.utc(2026, 12, 23),
    );
    await first.close();
    final again = AppDatabase(driftDatabase(name: 'check', native: options));
    final row = await again.bundle('DU_B_2025-26');
    expect((row?.release, row?.etag, row?.json), ('v1', '"v1:abc"', '{"text": "ঢাকা"}'));
    await again.close();
  });

  testWidgets('the demo sets load from the APK and every one opens', (tester) async {
    final repo = DemoPapersRepository();
    final courses = (await repo.courses()).value;
    expect([for (final c in courses) c.id], ['DU-A-bn', 'DU-A-en', 'DU-B-bn']);
    final downloaded = await repo.downloaded();
    expect(downloaded.keys.toSet(), {'DU_A_2024-25', 'DU_A_2025-26', 'DU_A_2025-26_EN', 'DU_B_2025-26'});
    for (final code in downloaded.keys) {
      expect((await repo.bundle(code)).decode()['note_code'], code);
    }
  });
}
