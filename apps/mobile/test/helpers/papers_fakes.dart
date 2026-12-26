import 'dart:async';

import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/db/saved_papers_store.dart';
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

/// A made-up set like the demo's (60 questions, 45 min unless given).
SetSummary testSet(
  String noteCode,
  String year, {
  String language = 'bn',
  int questions = 60,
  String? setLabel,
  int held = 2,
  int bonus = 0,
  String negative = '0.25',
  String release = 'v1-2026-12-14',
  String? twin,
  bool ranked = false,
}) => SetSummary.fromJson({
  ...setJson(noteCode: noteCode, release: release, ranked: ranked),
  'academic_year': year,
  'year_label': {'en': year.replaceAll('-', '–'), 'bn': _bnDigits(year.replaceAll('-', '–'))},
  'language': language,
  'question_count': questions,
  'set_label': setLabel,
  'held_count': held,
  'bonus_count': bonus,
  'bonus_only_count': 0,
  'negative_marking': negative,
  'twin_note_code': twin,
});

String _bnDigits(String s) => s.replaceAllMapped(RegExp('[0-9]'), (m) => '০১২৩৪৫৬৭৮৯'[int.parse(m[0]!)]);

/// The sets of [testCourses], newest first (as course-service lists them).
Map<String, List<SetSummary>> testSets() => {
  'DU-A-bn': [testSet('DU_A_2025-26', '2025-26'), testSet('DU_A_2024-25', '2024-25')],
  'DU-A-en': [testSet('DU_A_2025-26_EN', '2025-26', language: 'en')],
  'DU-B-bn': [testSet('DU_B_2025-26', '2025-26')],
};

/// A course list in memory. [failWith] makes [courses] throw; [pending] keeps it loading until completed. [course]
/// serves [sets] (a course not in it is not served); [courseFailWith] makes it throw.
class FakePapersRepository implements PapersRepository {
  FakePapersRepository({List<CourseSummary>? courses, this.offline = false, Map<String, List<SetSummary>>? sets})
    : list = courses ?? testCourses,
      sets = sets ?? testSets();

  List<CourseSummary> list;
  Map<String, List<SetSummary>> sets;
  bool offline;
  Object? failWith;
  Object? courseFailWith;
  Completer<void>? pending;
  Completer<void>? detailPending;

  /// note_code → release saved on this phone ([downloaded]).
  Map<String, String> stored = {};
  int courseCalls = 0;
  int detailCalls = 0;

  @override
  Future<Catalog<List<CourseSummary>>> courses() async {
    courseCalls++;
    await pending?.future;
    final failure = failWith;
    if (failure != null) throw failure;
    return Catalog(list, offline: offline, fetchedAt: offline ? DateTime.utc(2026, 12, 23) : null);
  }

  @override
  Future<Catalog<CourseDetail>> course(String courseId) async {
    detailCalls++;
    await detailPending?.future;
    final failure = courseFailWith;
    if (failure != null) throw failure;
    final summary = list.where((c) => c.id == courseId).firstOrNull;
    final courseSets = sets[courseId];
    if (summary == null || courseSets == null) throw const CourseApiNotFound('course');
    return Catalog(
      CourseDetail(course: summary, sets: courseSets),
      offline: offline,
      fetchedAt: offline ? DateTime.utc(2026, 12, 23) : null,
    );
  }

  /// Note code → bundle text served by [bundle]; [bundleFailWith] is thrown instead when set.
  final bundles = <String, String>{};
  Object? bundleFailWith;
  int bundleCalls = 0;

  @override
  Future<Bundle> bundle(String noteCode) async {
    bundleCalls++;
    if (bundleFailWith case final error?) throw error;
    final text = bundles[noteCode];
    if (text == null) throw const CourseApiNotFound('bundle');
    return Bundle.parse(noteCode, text);
  }

  @override
  Future<Map<String, String>> downloaded() async => Map.of(stored);

  /// Note code → text of the copy on this phone when it differs from what [bundle] serves (an older release).
  final storedTexts = <String, String>{};

  /// [storedTexts], else [bundles], text of a set in [stored].
  @override
  Future<Bundle?> storedBundle(String noteCode) async {
    final text = storedTexts[noteCode] ?? bundles[noteCode];
    return stored.containsKey(noteCode) && text != null ? Bundle.parse(noteCode, text) : null;
  }
}

/// Bookmarked papers in memory (F093). [failRead] / [failWrite] make the next reads / writes throw.
class MemorySavedPapersStore implements SavedPapersStore {
  MemorySavedPapersStore([Set<String>? saved]) : saved = {...?saved};

  Set<String> saved;
  bool failRead = false;
  bool failWrite = false;
  int reads = 0;
  int writes = 0;

  @override
  Future<Set<String>> read() async {
    reads++;
    if (failRead) throw StateError('read failed');
    return {...saved};
  }

  @override
  Future<void> write(Set<String> noteCodes) async {
    writes++;
    if (failWrite) throw StateError('write failed');
    saved = {...noteCodes};
  }

  @override
  Future<void> clear() async => saved = {};
}
