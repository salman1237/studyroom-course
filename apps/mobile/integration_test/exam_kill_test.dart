// F037 on the phone (Testing_Standards §9, NFR-R2): a running exam survives a real process kill with its answers and
// end time, and submits itself when reopened after the end time. Real clocks, the real rules asset, drift on Android.
//
// Three launches of this build, with `adb shell am force-stop` between them (see PROGRESS.md for the commands):
//   1. starts a 1-minute copy of the DU_B_2025-26 demo paper, answers and flags, and lets the ticker run;
//   2. (killed, reopened within the minute) the same attempt, answers, flags and end time, time still running;
//   3. (killed, reopened after the minute) submitted at once, at the end time, with the saved answers.
// Built with `--dart-define=F037_KILL_CHECK=true`; without it (as in `flutter test integration_test`, which can't kill
// the app between launches) the check is skipped, so one run never leaves a half-done check for the next.
// Each launch prints `F037 phase <n> passed`. The exam lives in a database file of its own in the app's cache
// folder (the app's own database is never touched); phase 3 deletes it.
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/db/exam_store.dart';
import 'package:studyroom_course/features/exam/data/exam_controller.dart';
import 'package:studyroom_course/features/papers/data/papers_repository.dart';

const _killCheck = bool.fromEnvironment('F037_KILL_CHECK');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  testWidgets('F037: kill and reopen a running exam', (tester) async {
    final dir = Directory('${Directory.systemTemp.path}/f037_check');
    final phaseFile = File('${dir.path}/phase');
    final phase = phaseFile.existsSync() ? int.parse(phaseFile.readAsStringSync()) : 1;
    if (phase == 1 && dir.existsSync()) await dir.delete(recursive: true); // left by a failed run
    await dir.create(recursive: true);
    final options = DriftNativeOptions(databasePath: () async => '${dir.path}/exam.sqlite');
    final db = AppDatabase(driftDatabase(name: 'f037_check', native: options));
    final c = ProviderContainer(overrides: [appDatabaseProvider.overrideWithValue(db)]);
    final controller = c.read(examControllerProvider.notifier);
    final store = c.read(examStoreProvider);

    switch (phase) {
      case 1:
        expect(await c.read(examControllerProvider.future), isNull);
        final bundle = (await DemoPapersRepository().bundle('DU_B_2025-26')).decode();
        bundle['duration_min'] = 1; // a 1-minute copy of the real paper, for the check only
        final id = await controller.start(jsonEncode(bundle), courseId: 'DU-B-bn', demo: true);
        final paper = (await c.read(examControllerProvider.future))!.paper;
        final first = paper.questions.first;
        final third = paper.questions[2];
        await controller.choose(first.id, 'B');
        await controller.choose(third.id, 'C');
        await controller.toggleFlag(third.id);
        await Future<void>.delayed(const Duration(seconds: 3)); // the real ticker saves the elapsed time
        final row = (await store.exam(id))!;
        expect(row.seenMs, greaterThanOrEqualTo(2000));
        expect(row.bootCount, isNotNull, reason: "Android's boot clock is saved");
        expect(row.bootMs, isNotNull);
        phaseFile.writeAsStringSync('2');
        // ignore: avoid_print
        print('F037 phase 1 passed');
      case 2:
        final s = (await c.read(examControllerProvider.future))!;
        final row = (await store.exam(s.attemptId))!;
        expect(s.submitted, isFalse, reason: 'reopened within the minute');
        expect(s.endAt, row.endAt.toUtc());
        expect(s.endAt.difference(s.startedAt), const Duration(minutes: 1));
        final paper = s.paper;
        expect(s.answers, {paper.questions.first.id: 'B', paper.questions[2].id: 'C'});
        expect(s.flags, {paper.questions[2].id});
        expect(s.remaining, lessThan(const Duration(seconds: 57)));
        expect(s.remaining, greaterThan(Duration.zero));
        phaseFile.writeAsStringSync('3');
        // ignore: avoid_print
        print('F037 phase 2 passed (boot clock ${row.bootCount != null ? 'saved' : 'missing'})');
      default:
        final s = (await c.read(examControllerProvider.future))!;
        expect((s.submitted, s.timeUp), (true, true));
        expect(s.submittedAt, s.endAt);
        final row = (await store.exam(s.attemptId))!;
        expect(row.status, ExamStatus.submitted.name);
        final result = jsonDecode((await store.result(s.attemptId))!.resultJson) as Map<String, Object?>;
        expect(result['time_up'], isTrue);
        expect(result['time_taken_seconds'], 60);
        final blank = s.paper.questions.where((q) => !q.held && !s.answers.containsKey(q.id)).length;
        expect((result['counts']! as Map)['blank'], blank);
        // ignore: avoid_print
        print('F037 phase 3 passed');
        c.dispose();
        await db.close();
        await dir.delete(recursive: true);
        return;
    }
    c.dispose();
    await db.close();
  }, skip: !_killCheck);
}
