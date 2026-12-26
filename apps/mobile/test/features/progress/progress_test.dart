// F042: the Progress screen's numbers (FR-7.1–FR-7.4), counted as course-service's progress counts them.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/domain/exact.dart';
import 'package:studyroom_course/domain/readiness.dart';
import 'package:studyroom_course/features/course_home/domain/home.dart';
import 'package:studyroom_course/features/progress/domain/progress.dart';

import '../../helpers/papers_fakes.dart';

void main() {
  final rules = ReadinessRules.fromJson(
    jsonDecode(File('assets/grading/rules.json').readAsStringSync()) as Map<String, Object?>,
  );
  final sets = [testSet('DU_A_2025-26', '2025-26'), testSet('DU_A_2024-25', '2024-25')];

  MockRecord mock(String noteCode, int day, String percent, {String? mark, String? id}) => MockRecord(
    attemptId: id ?? '$noteCode-$day',
    noteCode: noteCode,
    percent: Exact.tryParse(percent)!,
    mark: mark == null ? null : Exact.tryParse(mark),
    submittedAt: DateTime.utc(2026, 12, day),
  );

  SubjectTally tally(String subject, int right, int wrong) =>
      SubjectTally(subject: subject, right: right, wrong: wrong);

  group('weakest subject (FR-7.3)', () {
    test('only after 10 answers in it: 9 never, 10 yes', () {
      expect(weakestSubject([tally('physics', 0, 9)]), isNull);
      expect(weakestSubject([tally('physics', 0, 10)])?.subject, 'physics');
    });

    test('the lowest share right among subjects with 10 answers; one with fewer is never named', () {
      final pick = weakestSubject([
        tally('bangla', 0, 9), // 0 % but only 9 answers
        tally('chemistry', 7, 3), // 70 %
        tally('physics', 4, 6), // 40 %
      ]);
      expect(pick?.subject, 'physics');
    });

    test('compared exactly: 3 of 10 (30 %) is weaker than 7 of 23 (30.4 %), though both show "30"', () {
      expect(weakestSubject([tally('english', 7, 16), tally('math', 3, 7)])?.subject, 'math');
      expect(weakestSubject([tally('math', 3, 7), tally('english', 7, 16)])?.subject, 'math');
    });

    test('a tie: more answers first, then the first subject id', () {
      expect(weakestSubject([tally('math', 5, 5), tally('physics', 10, 10)])?.subject, 'physics');
      expect(weakestSubject([tally('physics', 5, 5), tally('math', 5, 5)])?.subject, 'math');
      expect(weakestSubject([tally('physics', 10, 10), tally('math', 5, 5)])?.subject, 'physics'); // fewer later
    });
  });

  group('weak subjects, the weakest first (the Practice hub, F096)', () {
    test("only those with 10 answers, in the weakest subject's order; its first is the weakest subject", () {
      final subjects = [
        tally('bangla', 0, 9), // 0 % but only 9 answers: never named
        tally('chemistry', 7, 3), // 70 %
        tally('physics', 4, 6), // 40 %
        tally('math', 3, 7), // 30 %
        tally('english', 7, 16), // 30.4 %: close to math's 30 %, compared exactly
        tally('biology', 2, 2), // 4 answers
      ];
      expect(weakSubjects(subjects).map((s) => s.subject), ['math', 'english', 'physics', 'chemistry']);
      expect(weakestSubject(subjects)?.subject, weakSubjects(subjects).first.subject);
    });

    test('a tie: more answers first, then the first subject id; nothing with enough answers: empty', () {
      expect(weakSubjects([tally('physics', 5, 5), tally('math', 5, 5), tally('ict', 10, 10)]).map((s) => s.subject), [
        'ict',
        'math',
        'physics',
      ]);
      expect(weakSubjects([tally('physics', 1, 8)]), isEmpty);
      expect(weakSubjects(const []), isEmpty);
    });
  });

  group('subject accuracy', () {
    test('half-up to 1 decimal as course-service reports it; null before an answer', () {
      expect(tally('physics', 2, 1).percent?.format(1), '66.7');
      expect(tally('physics', 1, 7).percent?.format(1), '12.5');
      expect(tally('physics', 1, 0).percent?.format(1), '100.0');
      expect(tally('physics', 0, 0).percent, isNull);
    });
  });

  group('mocks per paper (FR-7.1)', () {
    test('best = highest mark, the latest on a tie; last = the latest; the paper mocked most recently first', () {
      final progress = Progress(
        activity: CourseActivity(
          mocks: [
            mock('DU_A_2025-26', 1, '50.0', mark: '30.00'),
            mock('DU_A_2025-26', 2, '70.0', mark: '42.00', id: 'best-early'),
            mock('DU_A_2025-26', 3, '70.0', mark: '42.00', id: 'best-late'), // a tie: the latest
            mock('DU_A_2025-26', 4, '40.0', mark: '24.00', id: 'last'),
            mock('DU_A_2024-25', 5, '80.0', mark: '48.00'),
          ],
        ),
        sets: sets,
        rules: rules,
      );
      expect([for (final s in progress.sets) s.noteCode], ['DU_A_2024-25', 'DU_A_2025-26']);
      final a = progress.sets[1];
      expect((a.mockCount, a.best.attemptId, a.last.attemptId), (4, 'best-late', 'last'));
      expect(a.set?.noteCode, 'DU_A_2025-26');
      expect(progress.mockCount, 5);
    });

    test('the mark decides, not the percent (a release with another scored count)', () {
      final progress = Progress(
        activity: CourseActivity(
          mocks: [
            mock('DU_A_2025-26', 1, '75.0', mark: '30.00', id: 'fewer-scored'),
            mock('DU_A_2025-26', 2, '70.0', mark: '42.00', id: 'more-marks'),
          ],
        ),
        sets: sets,
        rules: rules,
      );
      expect(progress.sets.single.best.attemptId, 'more-marks');
    });

    test('no mark known: the percent decides, the latest on a tie', () {
      final progress = Progress(
        activity: CourseActivity(
          mocks: [
            MockRecord(
              attemptId: 'early',
              noteCode: 'DU_A_2025-26',
              percent: Exact.integer(60),
              submittedAt: DateTime.utc(2026, 12, 1),
            ),
            MockRecord(
              attemptId: 'late',
              noteCode: 'DU_A_2025-26',
              percent: Exact.integer(60),
              submittedAt: DateTime.utc(2026, 12, 2),
            ),
          ],
        ),
        sets: sets,
        rules: rules,
      );
      expect(progress.sets.single.best.attemptId, 'late');
    });

    test('last mocks at the same instant: by note code, descending (course-service\'s order)', () {
      final progress = Progress(
        activity: CourseActivity(
          mocks: [mock('B_2025-26', 1, '50.0'), mock('A_2025-26', 1, '50.0'), mock('C_2025-26', 1, '50.0')],
        ),
        sets: sets,
        rules: rules,
      );
      expect([for (final s in progress.sets) s.noteCode], ['C_2025-26', 'B_2025-26', 'A_2025-26']);
    });

    test('a stored percent below 0 is shown as 0 on a paper card', () {
      expect(shownPercent(Exact.tryParse('-0.5')!), Exact.zero);
      expect(shownPercent(Exact.tryParse('12.25')!).toString(), '49/4');
    });

    test('a paper the course no longer lists still counts, without its listing', () {
      final progress = Progress(
        activity: CourseActivity(mocks: [mock('OLD_2019-20', 1, '50.0')]),
        sets: sets,
        rules: rules,
      );
      expect(progress.sets.single.set, isNull);
      expect(progress.sets.single.mockCount, 1);
    });
  });

  group('readiness and its inputs (FR-7.2)', () {
    test('A = the mean of the last 3 mocks as shown (half-up, 1 decimal); readiness as Course home', () {
      final activity = CourseActivity(
        mocks: [
          mock('DU_A_2025-26', 1, '10.0'), // older than the last 3: not in A
          mock('DU_A_2025-26', 2, '60.0'),
          mock('DU_A_2025-26', 3, '70.0'),
          mock('DU_A_2024-25', 4, '70.1'),
        ],
        coveragePercent: Exact.integer(40),
        minutesLast7Days: 150,
      );
      final progress = Progress(activity: activity, sets: sets, rules: rules);
      expect(progress.recentAverage?.format(1), '66.7'); // 200.1 / 3 = 66.7
      expect(progress.averagedMocks, 3);
      expect(progress.readiness, activity.readinessWith(rules));
      expect(progress.readiness, 57); // 0.6·66.7 + 0.3·40 + 0.1·50 = 57.02
    });

    test('fewer mocks than 3: the mean of those there are', () {
      final progress = Progress(
        activity: CourseActivity(mocks: [mock('DU_A_2025-26', 1, '45.5')]),
        sets: sets,
        rules: rules,
      );
      expect((progress.recentAverage?.format(1), progress.averagedMocks), ('45.5', 1));
    });

    test('before the first mock: no readiness and no A, even with practice answers', () {
      final progress = Progress(
        activity: CourseActivity(subjects: [tally('physics', 3, 1)], coveragePercent: Exact.integer(5)),
        sets: sets,
        rules: rules,
      );
      expect((progress.readiness, progress.recentAverage, progress.isEmpty), (null, null, false));
    });
  });

  test('a new student: nothing done (FR-7.4)', () {
    final progress = Progress(activity: CourseActivity.none, sets: sets, rules: rules);
    expect(progress.isEmpty, isTrue);
    expect(progress.sets, isEmpty);
    expect(progress.weakest, isNull);
  });
}
