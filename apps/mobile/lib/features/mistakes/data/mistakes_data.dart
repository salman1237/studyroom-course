import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/session.dart';
import '../../../core/content/rules_asset.dart';
import '../../../core/db/exam_store.dart';
import '../../exam/data/exam_controller.dart';
import '../../exam/data/exam_screens_data.dart';
import '../../practice/data/drill_controller.dart';
import '../../practice/data/practice_data.dart';
import '../../result/data/attempt_sync.dart';
import '../domain/mistakes.dart';

/// How many questions of the chosen target are waiting to be fixed (FR-6.2, F053): last got wrong or left blank in any
/// mode, and still drillable in its downloaded papers. Read again when a drill ends or a result is stored
/// ([syncRevisionProvider]), a mock is handed in, and the papers change; the demo counts its own attempts.
final mistakesToFixProvider = FutureProvider.autoDispose<int>((ref) async {
  ref.watch(syncRevisionProvider);
  ref.watch(examControllerProvider.select(runningExamOf)); // a mock handed in counts at once
  final setupLoaded = ref.watch(practiceSetupProvider.future);
  final rulesLoaded = ref.watch(gradingRulesProvider.future);
  final store = ref.watch(examStoreProvider);
  final demo = ref.watch(sessionProvider.select((s) => s.value is GuestSession));
  final setup = await setupLoaded;
  final rules = await rulesLoaded;
  final toFix = mistakes(await pastAttempts(store, setup.courseId, demo: demo), rules);
  return mistakeQuestions(toFix, setup.papers, limit: toFix.length).length;
}, retry: (_, _) => null);
