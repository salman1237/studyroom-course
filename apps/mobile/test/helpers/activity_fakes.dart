import 'package:studyroom_course/domain/exact.dart';
import 'package:studyroom_course/features/course_home/data/course_home_data.dart';
import 'package:studyroom_course/features/course_home/domain/home.dart';
import 'package:studyroom_course/features/papers/data/catalog.dart';

/// What the student has done, in memory. [reads] records the course ids asked for.
class FakeActivity implements CourseActivitySource {
  FakeActivity([CourseActivity? value]) : value = value ?? CourseActivity.none;

  CourseActivity value;
  final reads = <String>[];

  @override
  Future<CourseActivity> read(String courseId, List<SetSummary> sets) async {
    reads.add(courseId);
    return value;
  }
}

/// A submitted mock on [noteCode] at [percent], on day [day] of December 2026.
MockRecord testMock(String noteCode, String percent, int day) => MockRecord(
  attemptId: 'attempt-$noteCode-$day',
  noteCode: noteCode,
  percent: Exact.tryParse(percent)!,
  submittedAt: DateTime.utc(2026, 12, day),
);
