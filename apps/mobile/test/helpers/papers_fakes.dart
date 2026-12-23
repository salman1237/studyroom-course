import 'dart:async';

import 'package:studyroom_course/features/papers/data/catalog.dart';
import 'package:studyroom_course/features/papers/data/papers_repository.dart';

import 'catalog_fixtures.dart';

/// Made-up courses like the demo's: DU Unit-A in Bangla and English, DU Unit-B in Bangla only.
final testCourses = [
  CourseSummary.fromJson({
    ...courseJson(id: 'DU-A-bn', setCount: 2),
    'unit_code': 'A',
    'title': {'en': 'DU Unit-A (Science), Bangla version', 'bn': 'ঢাবি ক ইউনিট (বিজ্ঞান), বাংলা ভার্সন'},
  }),
  CourseSummary.fromJson({
    ...courseJson(id: 'DU-A-en'),
    'unit_code': 'A',
    'language': 'en',
    'title': {'en': 'DU Unit-A (Science), English version', 'bn': 'ঢাবি ক ইউনিট (বিজ্ঞান), ইংরেজি ভার্সন'},
  }),
  CourseSummary.fromJson(courseJson()),
];

/// A course list in memory. [failWith] makes [courses] throw; [pending] keeps it loading until completed.
class FakePapersRepository implements PapersRepository {
  FakePapersRepository({List<CourseSummary>? courses, this.offline = false}) : list = courses ?? testCourses;

  List<CourseSummary> list;
  bool offline;
  Object? failWith;
  Completer<void>? pending;
  int courseCalls = 0;

  @override
  Future<Catalog<List<CourseSummary>>> courses() async {
    courseCalls++;
    await pending?.future;
    final failure = failWith;
    if (failure != null) throw failure;
    return Catalog(list, offline: offline, fetchedAt: offline ? DateTime.utc(2026, 12, 23) : null);
  }

  @override
  Future<Catalog<CourseDetail>> course(String courseId) => throw UnimplementedError();

  @override
  Future<Bundle> bundle(String noteCode) => throw UnimplementedError();

  @override
  Future<Map<String, String>> downloaded() async => const {};
}
