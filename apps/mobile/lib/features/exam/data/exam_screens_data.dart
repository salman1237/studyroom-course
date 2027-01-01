import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/content/rules_asset.dart';
import '../../course_home/domain/home.dart';
import '../../onboarding/data/target_controller.dart';
import '../../onboarding/domain/targets.dart';
import '../../papers/data/catalog.dart';
import '../../papers/data/papers_repository.dart';
import '../domain/exam_paper.dart';
import 'exam_controller.dart';

/// Subject id → its name in Bangla and English, from `assets/catalog/subjects.json` (synced from content/catalog).
final subjectNamesProvider = FutureProvider<Map<String, Label>>((ref) async {
  final text = await rootBundle.loadString('assets/catalog/subjects.json', cache: false);
  final data = jsonDecode(text);
  if (data is! Map || data['subjects'] is! Map) throw const CatalogShapeError('subjects');
  return {
    for (final e in (data['subjects'] as Map).entries) e.key as String: Label.fromJson(e.value, 'subjects.${e.key}'),
  };
}, retry: (_, _) => null); // a bundled file that fails once fails every time

/// The subject's name in [language]; the id itself for a subject the catalogue doesn't know (never seen: the
/// importer refuses unknown subjects) or while the names load.
String subjectName(Map<String, Label>? names, String subject, String language) =>
    names?[subject]?.of(language) ?? subject;

/// What the start sheet shows for one paper: the set as the course lists it (its name), the course, and the paper
/// itself as stored on the phone, which is what the exam will run: its duration, count, marking and held questions
/// are shown from it, never from a listing that may be older (content review).
class StartSheet {
  const StartSheet({required this.courseId, required this.set, required this.paper, required this.bundleText});

  final String courseId;
  final SetSummary set;
  final ExamPaper paper;

  /// The bundle exactly as stored; Start hands this same text to the exam controller.
  final String bundleText;
}

/// Thrown by [startSheetProvider] when the chosen course doesn't list the paper (any more).
class PaperNotInCourse implements Exception {
  const PaperNotInCourse();
}

/// The paper [noteCode] in the chosen target's course, with its bundle (downloaded now if needed, F032). Throws
/// [PaperNotInCourse] when the course doesn't list it, [ExamPaperError] for a paper the exam or the marking can't run, and what the
/// papers repository throws when the course or the bundle can't be loaded.
final startSheetProvider = FutureProvider.autoDispose.family<StartSheet, String>((ref, noteCode) async {
  final target = ref.watch(targetProvider.future);
  final papers = ref.watch(papersRepositoryProvider);
  final courseId = await target;
  if (bankTargetCode(courseId) != null) throw const PaperNotInCourse();
  if (courseId == null) throw StateError('Start sheet without a target'); // the router never shows it then
  final catalog = await papers.course(courseId);
  final set = catalog.value.sets.where((s) => s.noteCode == noteCode).firstOrNull;
  if (set == null) throw const PaperNotInCourse();
  final bundle = await papers.bundle(noteCode);
  final paper = ExamPaper.parse(bundle.json);
  // A ranked mock (F050) is started and marked on course-service: its paper comes without answers, and Start asks
  // course-service for it. Any other: the same checks Start runs (exam controller), so a paper the marking can't run
  // is refused here, not drawn.
  if (!set.ranked) paper.checkGradable(await ref.read(gradingRulesProvider.future));
  return StartSheet(courseId: courseId, set: set, paper: paper, bundleText: bundle.json);
}, retry: (_, _) => null);

/// The phone's running exam for Course home, from the exam controller: changes only when an exam starts or is
/// submitted, not on every tick of its clock.
RunningExam? runningExamOf(AsyncValue<ExamState?> exam) => switch (exam) {
  AsyncData(:final value?) when !value.submitted => RunningExam(
    attemptId: value.attemptId,
    noteCode: value.paper.noteCode,
    endAt: value.endAt,
  ),
  _ => null,
};
