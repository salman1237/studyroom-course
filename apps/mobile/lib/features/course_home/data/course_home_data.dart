import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/readiness.dart';
import '../../onboarding/data/target_controller.dart';
import '../../papers/data/catalog.dart';
import '../../papers/data/papers_repository.dart';
import '../domain/home.dart';

/// What the student has done in a course, from what is stored on this phone. `running` is the phone's one running
/// exam whatever its course; see [CourseActivity] for what coverage and minutes must already be.
abstract interface class CourseActivitySource {
  Future<CourseActivity> read(String courseId);
}

/// No exam can be started or submitted yet: the exam controller (F037) and results (F039) store them in drift and
/// replace this source. Until then every student is new, which is exactly what is stored.
class NothingStoredYet implements CourseActivitySource {
  const NothingStoredYet();

  @override
  Future<CourseActivity> read(String courseId) async => CourseActivity.none;
}

/// Now, for the time left in a running exam (overridden in tests).
final homeClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final courseActivitySourceProvider = Provider<CourseActivitySource>((ref) => const NothingStoredYet());

/// The readiness rules shipped with the app (assets/grading/rules.json, the same file course-service uses).
final readinessRulesProvider = FutureProvider<ReadinessRules>((ref) async {
  final text = await rootBundle.loadString('assets/grading/rules.json', cache: false); // read once per launch
  return ReadinessRules.fromJson(jsonDecode(text) as Map<String, Object?>);
});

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
  final courseId = await target;
  if (courseId == null) throw StateError('Course home without a target'); // the router never shows it then
  final rules = await rulesLoaded;
  final catalog = await papers.course(courseId);
  final activity = await source.read(courseId);
  return CourseHome(
    course: catalog.value,
    next: nextStep(catalog.value.sets, activity),
    readiness: activity.readinessWith(rules),
    offline: catalog.offline,
  );
}, retry: (_, _) => null);
