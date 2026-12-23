/// Targets to choose from (FR-2.1): university → unit → language, built from the course list. Pure Dart.
library;

import '../../papers/data/catalog.dart';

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
