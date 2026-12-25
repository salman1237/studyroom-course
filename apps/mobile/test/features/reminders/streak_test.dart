// F059: the study streak (Q-30 ASSUMED): consecutive local days with an answered question; today counts once answered.
import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/features/reminders/domain/streak.dart';

void main() {
  final today = DateTime(2026, 12, 25, 21, 30);
  DateTime at(int day, [int hour = 10]) => DateTime(2026, 12, day, hour);

  test('nothing answered: no streak', () {
    expect(streakOf(const [], today), Streak.none);
  });

  test('answered today only: 1 day, counted', () {
    expect(streakOf([at(25, 7)], today), const Streak(days: 1, studiedToday: true));
  });

  test('several answers a day count that day once; three days in a row ending today', () {
    expect(
      streakOf([at(23), at(23, 22), at(24), at(25, 0), at(25, 21)], today),
      const Streak(days: 3, studiedToday: true),
    );
  });

  test('not yet today: the run to yesterday still stands, today not counted yet', () {
    expect(streakOf([at(22), at(23), at(24, 23)], today), const Streak(days: 3, studiedToday: false));
  });

  test('a missed day breaks it: only the days after the gap count', () {
    expect(streakOf([at(20), at(21), at(23), at(24), at(25)], today), const Streak(days: 3, studiedToday: true));
  });

  test('last answer the day before yesterday: no streak', () {
    expect(streakOf([at(22), at(23)], today), Streak.none);
  });

  test('local days: 23:59 and 00:01 are two days', () {
    expect(
      streakOf([DateTime(2026, 12, 24, 23, 59), DateTime(2026, 12, 25, 0, 1)], today),
      const Streak(days: 2, studiedToday: true),
    );
  });

  test('across a month and a year end', () {
    final newYear = DateTime(2027, 1, 1, 9);
    expect(
      streakOf([DateTime(2026, 12, 30), DateTime(2026, 12, 31), DateTime(2027, 1, 1, 8)], newYear),
      const Streak(days: 3, studiedToday: true),
    );
  });

  test('an answer stamped after today (the clock moved back since) counts as today', () {
    expect(streakOf([at(24), at(27)], today), const Streak(days: 2, studiedToday: true));
  });

  test('order does not matter', () {
    expect(streakOf([at(25), at(23), at(24)], today), streakOf([at(23), at(24), at(25)], today));
  });
}
