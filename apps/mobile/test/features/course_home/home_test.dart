// F035: what Course home's Continue offers (Open_Questions Q-17) and the readiness it shows, from made-up activity
// and the real readiness rules.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/domain/exact.dart';
import 'package:studyroom_course/domain/readiness.dart';
import 'package:studyroom_course/features/course_home/domain/home.dart';

import '../../helpers/papers_fakes.dart';

final rules = ReadinessRules.fromJson(
  jsonDecode(File('assets/grading/rules.json').readAsStringSync()) as Map<String, Object?>,
);

final sets = [testSet('Y26', '2025-26'), testSet('Y25', '2024-25'), testSet('Y24', '2023-24')];

var _ids = 0;

MockRecord mock(String noteCode, String percent, int day, {String? attemptId}) => MockRecord(
  attemptId: attemptId ?? 'attempt-${_ids++}',
  noteCode: noteCode,
  percent: Exact.tryParse(percent)!,
  submittedAt: DateTime.utc(2026, 12, day),
);

String? noteOf(NextStep step) => switch (step) {
  NextPaper(:final set) => set.noteCode,
  ContinueExam(:final exam) => exam.noteCode,
  NoPaper() => null,
};

void main() {
  group('next step', () {
    test('a new student is offered the newest paper as the first step', () {
      final step = nextStep(sets, CourseActivity.none);
      expect(step, isA<NextPaper>().having((s) => s.first, 'first', true));
      expect(noteOf(step), 'Y26');
    });

    test('after a mock: the newest paper not taken yet, no longer the first step', () {
      final step = nextStep(sets, CourseActivity(mocks: [mock('Y26', '50', 1)]));
      expect(step, isA<NextPaper>().having((s) => s.first, 'first', false));
      expect(noteOf(step), 'Y25');
      expect(noteOf(nextStep(sets, CourseActivity(mocks: [mock('Y26', '50', 1), mock('Y25', '50', 2)]))), 'Y24');
      expect(noteOf(nextStep(sets, CourseActivity(mocks: [mock('Y25', '50', 1)]))), 'Y26');
    });

    test('every paper taken: the one whose latest mock is the oldest', () {
      final all = [mock('Y26', '50', 1), mock('Y25', '50', 2), mock('Y24', '50', 3), mock('Y26', '60', 4)];
      expect(noteOf(nextStep(sets, CourseActivity(mocks: all))), 'Y25'); // Y26 retaken on day 4
      expect(noteOf(nextStep(sets, CourseActivity(mocks: [...all, mock('Y25', '70', 5)]))), 'Y24');
    });

    test('a running exam comes before any paper, with its set when it is in this course', () {
      final running = RunningExam(attemptId: 'a1', noteCode: 'Y25', endAt: DateTime.utc(2026, 12, 23, 10));
      final step = nextStep(sets, CourseActivity(running: running, mocks: [mock('Y26', '50', 1)]));
      expect(step, isA<ContinueExam>());
      expect((step as ContinueExam).set?.noteCode, 'Y25');
    });

    test('a running exam from another course is still offered, without a set', () {
      final running = RunningExam(attemptId: 'a1', noteCode: 'OTHER', endAt: DateTime.utc(2026, 12, 23, 10));
      final step = nextStep(sets, CourseActivity(running: running));
      expect(step, isA<ContinueExam>().having((s) => s.set, 'set', isNull));
      expect(nextStep(const [], CourseActivity(running: running)), isA<ContinueExam>());
    });

    test('no paper in the course: nothing to suggest', () {
      expect(nextStep(const [], CourseActivity.none), isA<NoPaper>());
      expect(nextStep(const [], CourseActivity(mocks: [mock('Y26', '50', 1)])), isA<NoPaper>());
    });

    test('minutes left round up, and are 0 once the end time has passed', () {
      final end = DateTime.utc(2026, 12, 23, 10);
      final step = ContinueExam(RunningExam(attemptId: 'a', noteCode: 'Y26', endAt: end), null);
      expect(step.minutesLeft(end.subtract(const Duration(minutes: 12, seconds: 1))), 13);
      expect(step.minutesLeft(end.subtract(const Duration(minutes: 12))), 12);
      expect(step.minutesLeft(end.subtract(const Duration(seconds: 1))), 1);
      expect(step.minutesLeft(end.subtract(const Duration(milliseconds: 300))), 1); // not "time is up" early
      expect(step.minutesLeft(end), 0);
      expect(step.minutesLeft(end.add(const Duration(minutes: 5))), 0);
    });
  });

  group('readiness', () {
    test('none before the first mock, even with practice time and coverage', () {
      expect(CourseActivity.none.readinessWith(rules), isNull);
      expect(
        CourseActivity(coveragePercent: Exact.tryParse('40')!, minutesLast7Days: 300).readinessWith(rules),
        isNull,
      );
    });

    test('from the last mocks by submission time, coverage and minutes (0.6·A + 0.3·C + 0.1·S)', () {
      // Out of order on purpose: the last 3 by time are 60, 70, 80 → A = 70; C = 40; S = 150/300 → 50.
      final activity = CourseActivity(
        mocks: [mock('Y24', '80', 9), mock('Y26', '10', 1), mock('Y25', '60', 3), mock('Y26', '70', 5)],
        coveragePercent: Exact.tryParse('40')!,
        minutesLast7Days: 150,
      );
      expect(activity.readinessWith(rules), 59); // 42 + 12 + 5
    });

    test('mocks submitted at the same instant are ordered by attempt id, as course-service orders them', () {
      // a (0) and b (100) tie on day 2, at the edge of the last-3 window. By id, b is later: the last 3 are
      // 100, 50, 50 → A = 66.67 → 0.6·A = 40. Taking b before a would give 0, 50, 50 → 20.
      final mocks = [
        mock('Y24', '20', 1, attemptId: 'y'),
        mock('Y25', '100', 2, attemptId: 'b'),
        mock('Y25', '0', 2, attemptId: 'a'),
        mock('Y26', '50', 8, attemptId: 'z'),
        mock('Y26', '50', 9, attemptId: 'x'),
      ];
      expect(CourseActivity(mocks: mocks).readinessWith(rules), 40);
      expect(CourseActivity(mocks: mocks.reversed.toList()).readinessWith(rules), 40);
    });
  });

  group("today's mission (F092)", () {
    final today = DateTime(2026, 12, 23, 10); // the phone's local time, as the app reads it
    MockRecord at(DateTime t) =>
        MockRecord(attemptId: 'a-$t', noteCode: 'P', percent: Exact.integer(50), submittedAt: t);

    test('ticks only what happened today: an answer, a mock in this course, a drill in this course', () {
      final none = TodayMission.of(CourseActivity.none, answeredToday: false, now: today);
      expect((none.answered, none.mock, none.drill, none.done, none.complete), (false, false, false, 0, false));
      final some = TodayMission.of(
        CourseActivity(mocks: [at(DateTime(2026, 12, 23, 0, 1))], drillsSubmittedAt: [DateTime(2026, 12, 22, 23, 59)]),
        answeredToday: true,
        now: today,
      );
      expect((some.answered, some.mock, some.drill, some.done), (true, true, false, 2));
      final all = TodayMission.of(
        CourseActivity(mocks: [at(DateTime(2026, 12, 23, 9))], drillsSubmittedAt: [DateTime(2026, 12, 23, 9)]),
        answeredToday: true,
        now: today,
      );
      expect((all.done, all.complete), (3, true));
    });

    test('local dates: a minute after midnight is today, a minute before is yesterday (any time zone)', () {
      final m = TodayMission.of(
        CourseActivity(
          mocksSubmittedAt: [DateTime(2026, 12, 23, 0, 1)],
          drillsSubmittedAt: [DateTime(2026, 12, 22, 23, 59)],
        ),
        answeredToday: false,
        now: DateTime(2026, 12, 23, 23, 59),
      );
      expect((m.mock, m.drill), (true, false));
      // the same instants given in UTC count by the phone's date, not UTC's
      final u = TodayMission.of(
        CourseActivity(mocksSubmittedAt: [DateTime(2026, 12, 23, 0, 1).toUtc()]),
        answeredToday: false,
        now: DateTime(2026, 12, 23, 12).toUtc(),
      );
      expect(u.mock, isTrue);
    });

    test('a mock handed in without a result (none stored) still counts as taken today', () {
      final m = TodayMission.of(
        CourseActivity(mocksSubmittedAt: [DateTime(2026, 12, 23, 9)]), // no MockRecord: no percent yet
        answeredToday: true,
        now: today,
      );
      expect(m.mock, isTrue);
      expect(CourseActivity(mocks: [at(DateTime(2026, 12, 20))]).mocksSubmittedAt, [DateTime(2026, 12, 20)]);
    });

    test("yesterday's mock and drill don't count today", () {
      final m = TodayMission.of(
        CourseActivity(mocks: [at(DateTime(2026, 12, 22, 9))], drillsSubmittedAt: [DateTime(2026, 12, 22, 9)]),
        answeredToday: false,
        now: today,
      );
      expect(m.done, 0);
    });

    test('answered in a course: every right and wrong answer over its subjects', () {
      final a = CourseActivity(
        subjects: const [
          SubjectTally(subject: 'math', right: 3, wrong: 2),
          SubjectTally(subject: 'physics', right: 1),
        ],
      );
      expect(a.answered, 6);
      expect(CourseActivity.none.answered, 0);
    });
  });
}
