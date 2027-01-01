import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/content/rules_asset.dart';
import '../../course_home/data/course_home_data.dart';
import '../../exam/data/exam_controller.dart';
import '../../exam/data/exam_screens_data.dart';
import '../../onboarding/data/target_controller.dart';
import '../../papers/data/catalog.dart';
import '../../papers/data/papers_repository.dart';
import '../domain/progress.dart';

/// The Progress screen for the chosen target and whether its course list is the stored copy (offline).
class ProgressView {
  const ProgressView({required this.course, required this.progress, required this.offline});

  final CourseDetail course;
  final Progress progress;
  final bool offline;
}

/// Progress for the chosen target, from the attempts stored on this phone ([courseActivitySourceProvider], the source
/// Course home reads, so the two never show another readiness). Read again when a result is stored or a drill ends
/// (the source is rebuilt then) and when an exam is handed in. Throws what the papers repository throws.
final progressProvider = FutureProvider.autoDispose<ProgressView>((ref) async {
  // Every watch before the first await, as Course home.
  final target = ref.watch(targetProvider.future);
  final papers = ref.watch(papersRepositoryProvider);
  final source = ref.watch(courseActivitySourceProvider);
  final rulesLoaded = ref.watch(readinessRulesProvider.future);
  ref.watch(examControllerProvider.select(runningExamOf)); // a hand-in adds a mock
  final courseId = courseIdOf(await target);
  if (courseId == null) throw StateError('Progress without a target'); // the router never shows it then
  final rules = await rulesLoaded;
  final catalog = await papers.course(courseId);
  final activity = await source.read(courseId, catalog.value.sets);
  return ProgressView(
    course: catalog.value,
    progress: Progress(activity: activity, sets: catalog.value.sets, rules: rules),
    offline: catalog.offline,
  );
}, retry: (_, _) => null);
