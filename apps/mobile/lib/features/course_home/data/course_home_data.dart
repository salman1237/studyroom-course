import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/session.dart';
import '../../../core/content/rules_asset.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/exam_store.dart';
import '../../exam/data/exam_controller.dart';
import '../../exam/data/exam_screens_data.dart';
import '../../onboarding/data/target_controller.dart';
import '../../papers/data/catalog.dart';
import '../../papers/data/papers_repository.dart';
import '../../result/data/attempt_sync.dart';
import '../domain/home.dart';
import 'stored_activity.dart';

/// What the student has done in a course, from what is stored on this phone (mocks, coverage, minutes; see
/// [CourseActivity]); [sets] are the course's sets as listed (coverage counts over them). The running exam comes from
/// the exam controller, not from here.
abstract interface class CourseActivitySource {
  Future<CourseActivity> read(String courseId, List<SetSummary> sets);
}

/// Now, for the time left in a running exam (overridden in tests).
final homeClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// The stored mocks of the session's student (demo mocks in demo mode). Rebuilt when a session changes, and read again
/// whenever course-service's result for an attempt is stored ([syncRevisionProvider]) or an exam is handed in.
final courseActivitySourceProvider = Provider<CourseActivitySource>((ref) {
  ref.watch(syncRevisionProvider);
  return StoredActivity(
    store: ref.watch(examStoreProvider),
    rules: () => ref.read(gradingRulesProvider.future),
    demo: ref.watch(sessionProvider.select((s) => s.value is GuestSession)),
    now: ref.watch(homeClockProvider),
    currentBundle: (noteCode, release) async {
      final row = await ref.read(appDatabaseProvider).bundle(noteCode);
      return row != null && row.release == release ? row.json : null;
    },
  );
});

/// Everything Course home shows for the chosen target.
class CourseHome {
  CourseHome({
    required this.course,
    required this.next,
    required this.readiness,
    required this.offline,
    CourseActivity? activity,
  }) : activity = activity ?? CourseActivity.none;

  final CourseDetail course;

  /// What the student has done in this course (the stat tiles, today's mission, the weakest subject; F092).
  final CourseActivity activity;
  final NextStep next;

  /// 0–100, or null before the first mock.
  final int? readiness;

  /// The stored course list, because course-service can't be reached.
  final bool offline;
}

/// Course home for the chosen target. Throws what the papers repository throws (e.g. `CourseApiNotFound` for a
/// target that is no longer served, `CourseApiUnavailable` offline with nothing stored).
final courseHomeProvider = FutureProvider.autoDispose<CourseHome>((ref) async {
  // Every watch before the first await; then one load after the other, so a failure reaches the screen as itself.
  final target = ref.watch(targetProvider.future);
  final papers = ref.watch(papersRepositoryProvider);
  final source = ref.watch(courseActivitySourceProvider);
  final rulesLoaded = ref.watch(readinessRulesProvider.future);
  // Only an exam starting or being submitted changes this, never the ticking clock of a running one.
  ref.watch(examControllerProvider.select(runningExamOf));
  final examLoaded = ref.watch(examControllerProvider.selectAsync((_) => true));
  final courseId = courseIdOf(await target);
  if (courseId == null) throw StateError('Course home without a target'); // the router never shows it then
  final rules = await rulesLoaded;
  final catalog = await papers.course(courseId);
  final stored = await source.read(courseId, catalog.value.sets);
  try {
    await examLoaded; // a running exam saved on the phone is read before Continue is chosen
  } on Object {
    // the exam store can't be read: Course home still opens (the exam screen says what is wrong)
  }
  final activity = CourseActivity(
    running: runningExamOf(ref.read(examControllerProvider)), // as loaded; the watch above rebuilds on a change
    mocks: stored.mocks,
    coveragePercent: stored.coveragePercent,
    minutesLast7Days: stored.minutesLast7Days,
    subjects: stored.subjects,
    drillsSubmittedAt: stored.drillsSubmittedAt,
    mocksSubmittedAt: stored.mocksSubmittedAt,
    answeredBy: stored.answeredBy,
  );
  return CourseHome(
    course: catalog.value,
    next: nextStep(catalog.value.sets, activity),
    readiness: activity.readinessWith(rules),
    offline: catalog.offline,
    activity: activity,
  );
}, retry: (_, _) => null);

/// Goes up when the student dismisses a corrected-mark notice, so Course home reads the notices again.
class CorrectionNoticeRevision extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final correctionNoticeRevisionProvider = NotifierProvider<CorrectionNoticeRevision, int>(CorrectionNoticeRevision.new);

/// The corrected-mark notices of [courseId] (F052), newest first; read again when a re-graded result is stored
/// ([syncRevisionProvider]) or one is dismissed. None in demo mode, and none when the store can't be read.
final correctionNoticesProvider = FutureProvider.autoDispose.family<List<StoredCorrectionNotice>, String>((
  ref,
  courseId,
) async {
  ref.watch(syncRevisionProvider);
  ref.watch(correctionNoticeRevisionProvider);
  if (ref.watch(sessionProvider.select((s) => s.value is! SignedIn))) return const [];
  try {
    return await ref.watch(examStoreProvider).correctionNotices(courseId);
  } on Object {
    return const [];
  }
});
