import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/content/rules_asset.dart';
import '../../onboarding/data/target_controller.dart';
import '../../papers/data/catalog.dart';
import '../../exam/data/exam_controller.dart';
import '../../exam/data/exam_screens_data.dart';
import '../../papers/data/papers_repository.dart';
import '../domain/home.dart';

/// What the student has done in a course, from what is stored on this phone (mocks, coverage, minutes; see
/// [CourseActivity]). The running exam comes from the exam controller, not from here.
abstract interface class CourseActivitySource {
  Future<CourseActivity> read(String courseId);
}

/// No submitted mock is read back yet: results (F039) store them and replace this source. Until then every student
/// has no mocks, which is what Course home and Past papers can show.
class NothingStoredYet implements CourseActivitySource {
  const NothingStoredYet();

  @override
  Future<CourseActivity> read(String courseId) async => CourseActivity.none;
}

/// Now, for the time left in a running exam (overridden in tests).
final homeClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final courseActivitySourceProvider = Provider<CourseActivitySource>((ref) => const NothingStoredYet());

/// Everything Course home shows for the chosen target.
class CourseHome {
  const CourseHome({required this.course, required this.next, required this.readiness, required this.offline});

  final CourseDetail course;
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
  final courseId = await target;
  if (courseId == null) throw StateError('Course home without a target'); // the router never shows it then
  final rules = await rulesLoaded;
  final catalog = await papers.course(courseId);
  final stored = await source.read(courseId);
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
  );
  return CourseHome(
    course: catalog.value,
    next: nextStep(catalog.value.sets, activity),
    readiness: activity.readinessWith(rules),
    offline: catalog.offline,
  );
}, retry: (_, _) => null);
