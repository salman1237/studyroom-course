/// Targets to choose from (FR-2.1): university → unit → language, built from the course list. Pure Dart.
library;

import '../../papers/data/catalog.dart';

/// A target the question bank has questions of but we have no papers of (F114) is stored as `bank:<code>` where a course
/// id stands for the others.
const _bankPrefix = 'bank:';

String bankTargetId(String code) => '$_bankPrefix$code';

/// The university or admission test of the bank that [targetId] names; null for a course.
String? bankTargetCode(String? targetId) =>
    targetId != null && targetId.startsWith(_bankPrefix) ? targetId.substring(_bankPrefix.length) : null;

/// A course was asked for, but the target is one of the bank's: it has no papers, so no course to load.
class NoCourseForTarget implements Exception {
  const NoCourseForTarget();
}

class UnitTargets {
  const UnitTargets(this.code, this.courses);

  final String code;

  /// One course per language, Bangla first. Two courses = Bangla and English twins.
  final List<CourseSummary> courses;

  bool get hasLanguageChoice => courses.length > 1;
}

class UniversityTargets {
  const UniversityTargets(this.code, this.units);

  final String code;
  final List<UnitTargets> units;
}

/// Courses grouped by university and unit, in course-service order (university, unit, then Bangla before English).
/// A course without sets is not a target: there is nothing to practise.
List<UniversityTargets> groupTargets(List<CourseSummary> courses) {
  final byUniversity = <String, Map<String, List<CourseSummary>>>{};
  for (final course in courses) {
    if (course.setCount <= 0) continue;
    ((byUniversity[course.universityCode] ??= {})[course.unitCode] ??= []).add(course);
  }
  int languageOrder(CourseSummary c) => c.language == 'bn' ? 0 : 1;
  return [
    for (final university in (byUniversity.keys.toList()..sort()))
      UniversityTargets(university, [
        for (final unit in (byUniversity[university]!.keys.toList()..sort()))
          UnitTargets(unit, byUniversity[university]![unit]!..sort((a, b) => languageOrder(a) - languageOrder(b))),
      ]),
  ];
}

/// The university and unit of [courseId] in [targets], to open the picker where the student's current choice is.
(UniversityTargets, UnitTargets)? findTarget(List<UniversityTargets> targets, String? courseId) {
  if (courseId == null) return null;
  for (final university in targets) {
    for (final unit in university.units) {
      if (unit.courses.any((c) => c.id == courseId)) return (university, unit);
    }
  }
  return null;
}
