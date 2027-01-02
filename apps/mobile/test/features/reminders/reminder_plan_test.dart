// F127: what the reminders say and when: every few hours from 9 to 21, the exam and the form to fill in first, quiet on
// an exam day and just after an answer. Pure: no phone, no clock but the one given.
import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/features/reminders/domain/reminder_plan.dart';
import 'package:studyroom_course/features/reminders/domain/reminder_time.dart';

ReminderDate date(int month, int day, {String name = 'JU Unit D', bool own = true}) =>
    ReminderDate(day: DateTime.utc(2027, month, day), en: name, bn: name, own: own);

/// "9 exam 8", "12 practice", … for the reminders of [day] in January 2027.
List<String> said(List<PlannedReminder> plan, int day) => [
  for (final p in plan)
    if (p.at.month == 1 && p.at.day == day)
      '${p.at.hour} ${switch (p.message) {
        ExamAhead(:final days) => 'exam $days',
        ExamComing() => 'coming',
        FormCloses(:final days) => 'form $days',
        PracticeNow() => 'practice',
        MistakesWait(:final count) => 'mistakes $count',
        StreakEnds(:final days) => 'streak $days',
        ComeBack() => 'come back',
      }}',
];

void main() {
  final early = DateTime(2027, 1, 2, 6); // before the day's first
  const every3 = ReminderSetting.byDefault;

  test('every three hours is the default: 9, 12, 15, 18 and 21, never at night, for a week ahead', () {
    final plan = planReminders(every3, const ReminderFacts(), early);
    expect([for (final p in plan.take(6)) (p.at.day, p.at.hour)], [(2, 9), (2, 12), (2, 15), (2, 18), (2, 21), (3, 9)]);
    expect(plan.every((p) => p.at.hour >= 9 && p.at.hour <= 21), isTrue);
    expect([for (final p in plan.where((p) => p.at.day == 8 && p.at.month == 1)) p.at.hour], [9, 12, 15, 18, 21]);
  });

  test('after the week one a day, in the evening, until the phone holds sixty; each on its own day', () {
    for (final frequency in [ReminderFrequency.threeHours, ReminderFrequency.hourly, ReminderFrequency.twelveHours]) {
      final plan = planReminders(ReminderSetting(frequency), const ReminderFacts(), early);
      expect(plan, hasLength(planAtMost), reason: frequency.name);
      final times = [for (final p in plan) p.at];
      expect(times.toSet(), hasLength(plan.length), reason: 'never two at one time');
      expect([...times]..sort(), times);
      final tail = times.sublist(times.length - planTail);
      expect(tail.map((t) => t.hour).toSet(), {20});
      for (var i = 1; i < tail.length; i++) {
        expect(DateTime(tail[i].year, tail[i].month, tail[i].day - 1, 20), tail[i - 1]);
      }
    }
  });

  test("the days of a plan made long ago are still right: the exam's own day is counted from the day it comes", () {
    final plan = planReminders(every3, ReminderFacts(exams: [date(1, 20)]), early); // 20 January is past the week
    expect(said(plan, 19), ['20 exam 1']);
    expect(said(plan, 20), isEmpty, reason: 'in the evening it is over');
    expect(said(plan, 15), ['20 exam 5']);
  });

  test('each choice has its hours; off has none; never more than the phone keeps', () {
    for (final (frequency, hours) in [
      (ReminderFrequency.hourly, [for (var h = 9; h <= 21; h++) h]),
      (ReminderFrequency.sixHours, [9, 15, 21]),
      (ReminderFrequency.twelveHours, [9, 21]),
      (ReminderFrequency.daily, [20]),
      (ReminderFrequency.off, <int>[]),
    ]) {
      final plan = planReminders(ReminderSetting(frequency), const ReminderFacts(), early);
      expect(
        [for (final p in plan.where((p) => p.at.month == 1 && p.at.day == 2)) p.at.hour],
        hours,
        reason: frequency.name,
      );
      expect(plan.length, lessThanOrEqualTo(planAtMost), reason: frequency.name);
    }
    final own = planReminders(
      const ReminderSetting(ReminderFrequency.daily, time: ReminderTime(6, 30)),
      const ReminderFacts(),
      early,
    );
    expect((own.first.at, own.length), (DateTime(2027, 1, 2, 6, 30), planAtMost));
  });

  test('what has passed today is not planned', () {
    final plan = planReminders(every3, const ReminderFacts(), DateTime(2027, 1, 2, 12));
    expect(plan.first.at, DateTime(2027, 1, 2, 15));
  });

  test('a day: the exam, practice, the form, practice; the days left count down', () {
    final facts = ReminderFacts(
      exams: [date(1, 10)],
      forms: [date(1, 7, name: 'BUET')],
    );
    final plan = planReminders(every3, facts, early);
    expect(said(plan, 2), ['9 exam 8', '12 practice', '15 form 5', '18 practice', '21 practice']);
    expect(said(plan, 3).first, '9 exam 7');
    expect(said(plan, 7), ['9 exam 3', '12 practice', '15 form 0', '18 practice', '21 form 0']);
    expect(said(plan, 8)[2], '15 practice', reason: 'the form has closed');
  });

  test('the evening before an exam says so; on its day one reminder, in the morning; the next exam after it', () {
    final facts = ReminderFacts(
      exams: [
        date(1, 4),
        date(1, 20, name: 'CU Unit A'),
      ],
    );
    final plan = planReminders(every3, facts, early);
    expect(said(plan, 3).last, '21 exam 1');
    expect(said(plan, 4), ['9 exam 0']);
    final after = plan.firstWhere((p) => p.at.day == 5).message as ExamAhead;
    expect((after.exam.en, after.days), ('CU Unit A', 15));
  });

  test('an exam more than 30 days away and a form more than 7 are not spoken of yet', () {
    final facts = ReminderFacts(exams: [date(3, 27)], forms: [date(1, 15)]);
    final plan = planReminders(every3, facts, early);
    expect(said(plan, 2).where((s) => !s.contains('practice')), isEmpty);
    expect(said(plan, 8)[2], '15 form 7');
  });

  test('just answered: nothing within the step; then it goes on', () {
    final facts = ReminderFacts(lastAnswered: DateTime(2027, 1, 2, 10), streakDays: 1, studiedToday: true);
    final plan = planReminders(every3, facts, DateTime(2027, 1, 2, 10, 5));
    expect(plan.first.at, DateTime(2027, 1, 2, 15));
  });

  test('a streak is spoken of this evening only, and not once today counts', () {
    final open = ReminderFacts(lastAnswered: DateTime(2027, 1, 1, 20), streakDays: 4);
    final plan = planReminders(every3, open, early);
    expect(said(plan, 2).last, '21 streak 4');
    expect(said(plan, 3).last, '21 practice', reason: 'nobody knows yet whether it still stands then');
    final done = ReminderFacts(lastAnswered: DateTime(2027, 1, 2, 5), streakDays: 5, studiedToday: true);
    expect(said(planReminders(every3, done, early), 2).last, '21 practice');
  });

  test('three days without an answer: come back, in the morning; never for a student who has answered nothing yet', () {
    final plan = planReminders(every3, ReminderFacts(lastAnswered: DateTime(2026, 12, 30, 8)), early);
    expect(said(plan, 2).first, '9 come back');
    expect(said(planReminders(every3, const ReminderFacts(), early), 2).first, '9 practice');
  });

  test('mistakes to fix are spoken of among the practice ones', () {
    final plan = planReminders(every3, const ReminderFacts(mistakes: 6), early);
    expect(said(plan, 2), contains(endsWith('mistakes 6')));
    expect(said(plan, 2), contains(endsWith('practice')));
  });

  test("an exam that isn't known to be the student's is news: no admit card, no quiet day, no good luck", () {
    final facts = ReminderFacts(
      exams: [
        date(1, 4, own: false),
        date(1, 20, name: 'CU Unit A', own: false),
      ],
    );
    final plan = planReminders(every3, facts, early);
    expect(said(plan, 2).first, '9 coming');
    expect(said(plan, 3).last, '21 practice');
    expect(said(plan, 4), hasLength(5));
    expect((plan.firstWhere((p) => p.at.day == 4).message as ExamComing).exam.en, 'CU Unit A');
  });

  test("others' exams day after day: each morning names the next one, never the one of today", () {
    final facts = ReminderFacts(exams: [for (var d = 3; d <= 7; d++) date(1, d, name: 'E$d', own: false)]);
    final plan = planReminders(every3, facts, early);
    String named(int day) => switch (plan.firstWhere((p) => p.at.day == day).message) {
      ExamComing(:final exam) => exam.en,
      _ => 'none',
    };
    expect([for (var d = 2; d <= 7; d++) named(d)], ['E3', 'E4', 'E5', 'E6', 'E7', 'none']);
  });

  test('six and twelve hours: the form is spoken of before its last evening', () {
    final facts = ReminderFacts(
      exams: [date(1, 20)],
      forms: [date(1, 7, name: 'BUET')],
    );
    final six = planReminders(const ReminderSetting(ReminderFrequency.sixHours), facts, early);
    expect(said(six, 2), ['9 exam 18', '15 form 5', '21 practice']);
    final twelve = planReminders(const ReminderSetting(ReminderFrequency.twelveHours), facts, early);
    expect(
      [for (var d = 2; d <= 7; d++) said(twelve, d).first],
      [
        '9 exam 18', '9 form 4', '9 exam 16', '9 form 2', '9 form 1', '9 form 0', //
      ],
    );
  });

  test('once a day: what presses most', () {
    const daily = ReminderSetting(ReminderFrequency.daily);
    final facts = ReminderFacts(
      exams: [date(1, 6)],
      forms: [date(1, 3, name: 'BUET')],
    );
    final plan = planReminders(daily, facts, early);
    expect(
      [for (var d = 2; d <= 6; d++) said(plan, d).join()],
      [
        '20 form 1',
        '20 form 0',
        '20 exam 2',
        '20 exam 1',
        '', // in the evening the exam is over
      ],
    );
    const mornings = ReminderSetting(ReminderFrequency.daily, time: ReminderTime(7, 0));
    expect(said(planReminders(mornings, facts, early), 6), ['7 exam 0']);
  });
}
