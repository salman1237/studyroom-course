// F031: targets grouped as university → unit → language, from the course list.
import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/features/onboarding/domain/targets.dart';
import 'package:studyroom_course/features/papers/data/catalog.dart';

import '../../helpers/catalog_fixtures.dart';

CourseSummary course(String university, String unit, String language, {int sets = 1}) => CourseSummary.fromJson({
  ...courseJson(id: '$university-$unit-$language', setCount: sets),
  'university_code': university,
  'unit_code': unit,
  'language': language,
});

void main() {
  test('grouped by university and unit, sorted, Bangla before English', () {
    final targets = groupTargets([
      course('JU', 'A', 'bn'),
      course('DU', 'B', 'bn'),
      course('DU', 'A', 'en'),
      course('DU', 'A', 'bn'),
    ]);
    expect([for (final u in targets) u.code], ['DU', 'JU']);
    expect([for (final u in targets.first.units) u.code], ['A', 'B']);
    final unitA = targets.first.units.first;
    expect([for (final c in unitA.courses) c.id], ['DU-A-bn', 'DU-A-en']);
    expect(unitA.hasLanguageChoice, isTrue);
    expect(targets.first.units.last.hasLanguageChoice, isFalse);
  });

  test('a course without past papers is not a target, and a university left empty disappears', () {
    final targets = groupTargets([
      course('DU', 'A', 'bn'),
      course('DU', 'A', 'en', sets: 0),
      course('JU', 'A', 'bn', sets: 0),
    ]);
    expect([for (final u in targets) u.code], ['DU']);
    expect(targets.single.units.single.hasLanguageChoice, isFalse);
    expect(groupTargets([]), isEmpty);
  });

  test('the current choice is found, an unknown one is not', () {
    final targets = groupTargets([course('DU', 'A', 'bn'), course('DU', 'A', 'en'), course('DU', 'B', 'bn')]);
    final found = findTarget(targets, 'DU-A-en')!;
    expect((found.$1.code, found.$2.code), ('DU', 'A'));
    expect(findTarget(targets, 'JU-A-bn'), isNull);
    expect(findTarget(targets, null), isNull);
  });
}
