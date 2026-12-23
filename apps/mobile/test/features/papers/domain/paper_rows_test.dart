// F036: a paper's row from the course's sets, what is saved on the phone and the stored mocks.
import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/domain/exact.dart';
import 'package:studyroom_course/features/course_home/domain/home.dart';
import 'package:studyroom_course/features/papers/domain/paper_rows.dart';

import '../../../helpers/activity_fakes.dart';
import '../../../helpers/papers_fakes.dart';

MockRecord mock(String noteCode, String percent, int day) => testMock(noteCode, percent, day);

void main() {
  final sets = [testSet('Y26', '2025-26', release: 'v2'), testSet('Y25', '2024-25', release: 'v1')];

  test('rows keep course-service order (newest first)', () {
    expect(paperRows(sets, const {}, const []).map((r) => r.set.noteCode), ['Y26', 'Y25']);
  });

  test('best is the highest percent of that paper only, null when never taken', () {
    final rows = paperRows(sets, const {}, [mock('Y26', '40.5', 1), mock('Y26', '62.5', 2), mock('Y26', '50', 3)]);
    expect(rows[0].best, Exact.tryParse('62.5'));
    expect(rows[1].best, isNull);
  });

  test(
    "best is the attempt with the highest mark (course-service's pick), the latest on a tie, shown by its percent",
    () {
      MockRecord m(String id, String mark, String percent, int day) => MockRecord(
        attemptId: id,
        noteCode: 'Y26',
        percent: Exact.tryParse(percent)!,
        mark: Exact.tryParse(mark),
        submittedAt: DateTime.utc(2026, 12, day),
      );
      // A corrected release scores fewer questions: a higher percent with a lower mark is not the best.
      expect(
        paperRows(sets, const {}, [m('b', '60.00', '75.0', 2), m('a', '62.00', '70.0', 1)])[0].best,
        Exact.tryParse('70.0'),
      );
      // Same mark: the later one (its percent can differ across releases).
      expect(
        paperRows(sets, const {}, [m('b', '62.00', '72.0', 2), m('a', '62.00', '70.0', 1)])[0].best,
        Exact.tryParse('72.0'),
      );
    },
  );

  test('downloaded when a release is saved; updated only when the saved one is older than the listed one', () {
    final rows = paperRows(sets, {'Y26': 'v1', 'Y25': 'v1'}, const []);
    expect(rows[0].downloaded, isTrue);
    expect(rows[0].updated, isTrue); // saved v1, listed v2
    expect(rows[1].downloaded, isTrue);
    expect(rows[1].updated, isFalse);
    final none = paperRows(sets, const {}, const []);
    expect(none.map((r) => (r.downloaded, r.updated)), [(false, false), (false, false)]);
  });

  test('negative marking is read exactly from its decimal text', () {
    expect(
      paperRows([testSet('A', '2025-26', negative: '0.20')], const {}, const []).single.negativeMarking,
      Exact.tryParse('0.2'),
    );
    expect(
      paperRows([testSet('A', '2025-26', negative: '0.00')], const {}, const []).single.negativeMarking,
      Exact.zero,
    );
  });
}
