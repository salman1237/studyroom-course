// F037: the mock timer (Exam_Engine_Spec §3).
import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/domain/timer.dart';

import '../helpers/exam_fakes.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 23, 9, 0, 0, 400); // not on a whole second

  group('a new exam', () {
    test('started_at is now to the second, end_at is the set duration later', () {
      final clock = FakeExamClock(t0);
      final timer = ExamTimer.start(clock, 45);
      expect(timer.startedAt, DateTime.utc(2026, 12, 23, 9));
      expect(timer.endAt, DateTime.utc(2026, 12, 23, 9, 45));
      expect(timer.length, const Duration(minutes: 45));
      expect(timer.startedAt.isUtc && timer.endAt.isUtc, isTrue);
    });

    test('a duration of zero or less is refused', () {
      expect(() => ExamTimer.start(FakeExamClock(t0), 0), throwsArgumentError);
      expect(() => ExamTimer.start(FakeExamClock(t0), -5), throwsArgumentError);
    });

    test('remaining time is recomputed from the clock, not counted down', () {
      final clock = FakeExamClock(DateTime.utc(2026, 12, 23, 9));
      final timer = ExamTimer.start(clock, 45);
      expect(timer.remaining(), const Duration(minutes: 45));
      clock.advance(const Duration(minutes: 10, seconds: 30));
      expect(timer.remaining(), const Duration(minutes: 34, seconds: 30));
      // Ten readings in the same instant change nothing (no counter decremented per call).
      for (var i = 0; i < 10; i++) {
        timer.remaining();
      }
      expect(timer.remaining(), const Duration(minutes: 34, seconds: 30));
    });

    test('at the end time it is over; remaining never goes below zero', () {
      final clock = FakeExamClock(DateTime.utc(2026, 12, 23, 9));
      final timer = ExamTimer.start(clock, 45);
      clock.advance(const Duration(minutes: 44, seconds: 59));
      expect(timer.isOver, isFalse);
      clock.advance(const Duration(seconds: 1));
      expect((timer.remaining(), timer.isOver), (Duration.zero, true));
      clock.advance(const Duration(hours: 3));
      expect(timer.remaining(), Duration.zero);
    });
  });

  group('the clock moving', () {
    test('the wall clock moved backward while the app runs: the stopwatch keeps the time running', () {
      final clock = FakeExamClock(DateTime.utc(2026, 12, 23, 9));
      final timer = ExamTimer.start(clock, 45);
      clock.advance(const Duration(minutes: 10));
      expect(timer.remaining(), const Duration(minutes: 35));
      clock.setWall(DateTime.utc(2026, 12, 23, 8)); // an hour back, the stopwatch unchanged
      expect(timer.remaining(), const Duration(minutes: 35));
      clock.advanceMonotonicOnly(const Duration(minutes: 5));
      expect(timer.remaining(), const Duration(minutes: 30));
    });

    test('time with the phone asleep counts: the wall clock is ahead of the stopwatch', () {
      final clock = FakeExamClock(DateTime.utc(2026, 12, 23, 9));
      final timer = ExamTimer.start(clock, 45);
      clock.advanceWallOnly(const Duration(minutes: 20)); // a stopwatch that doesn't run in deep sleep
      expect(timer.remaining(), const Duration(minutes: 25));
    });

    test('a reading never goes down, whichever clock moved', () {
      final clock = FakeExamClock(DateTime.utc(2026, 12, 23, 9));
      final timer = ExamTimer.start(clock, 45);
      clock.advanceWallOnly(const Duration(minutes: 20));
      expect(timer.elapsed(), const Duration(minutes: 20));
      clock.setWall(DateTime.utc(2026, 12, 23, 9, 1)); // back again
      expect(timer.elapsed(), const Duration(minutes: 20));
      expect(timer.seen, const Duration(minutes: 20));
    });
  });

  group('after the app was killed', () {
    final startedAt = DateTime.utc(2026, 12, 23, 9);
    final endAt = DateTime.utc(2026, 12, 23, 9, 45);

    test('reopened: the same end time, and the time away counts', () {
      final clock = FakeExamClock(DateTime.utc(2026, 12, 23, 9, 30), const Duration(seconds: 3));
      final timer = ExamTimer.resume(clock, startedAt: startedAt, endAt: endAt, seen: const Duration(minutes: 12));
      expect((timer.startedAt, timer.endAt), (startedAt, endAt));
      expect(timer.remaining(), const Duration(minutes: 15));
    });

    test('reopened with the wall clock moved backward: no extra time, the saved reading stands', () {
      // Killed at 12 minutes in; the clock was then set back to 8:50, before the exam even began.
      final clock = FakeExamClock(DateTime.utc(2026, 12, 23, 8, 50));
      final timer = ExamTimer.resume(clock, startedAt: startedAt, endAt: endAt, seen: const Duration(minutes: 12));
      expect(timer.remaining(), const Duration(minutes: 33));
      clock.advance(const Duration(minutes: 3));
      expect(timer.remaining(), const Duration(minutes: 30));
    });

    test('reopened after the end time: over at once', () {
      final clock = FakeExamClock(DateTime.utc(2026, 12, 24, 8));
      final timer = ExamTimer.resume(clock, startedAt: startedAt, endAt: endAt, seen: const Duration(minutes: 12));
      expect(timer.isOver, isTrue);
    });

    test('times saved in local time read back as the same UTC instants', () {
      final clock = FakeExamClock(DateTime.utc(2026, 12, 23, 9, 30));
      final timer = ExamTimer.resume(
        clock,
        startedAt: startedAt.toLocal(),
        endAt: endAt.toLocal(),
        seen: Duration.zero,
      );
      expect((timer.startedAt, timer.endAt), (startedAt, endAt));
      expect(timer.startedAt.isUtc && timer.endAt.isUtc, isTrue);
    });

    test('an end time not after the start is refused', () {
      expect(
        () => ExamTimer.resume(FakeExamClock(startedAt), startedAt: startedAt, endAt: startedAt, seen: Duration.zero),
        throwsArgumentError,
      );
    });
  });

  group('submitted_at', () {
    test('started_at + elapsed, to the whole second below', () {
      final clock = FakeExamClock(DateTime.utc(2026, 12, 23, 9));
      final timer = ExamTimer.start(clock, 45);
      clock.advance(const Duration(minutes: 43, milliseconds: 900));
      expect(timer.submittedAt(), DateTime.utc(2026, 12, 23, 9, 43));
    });

    test('never before started_at, even with the wall clock set back a day', () {
      final clock = FakeExamClock(DateTime.utc(2026, 12, 23, 9));
      final timer = ExamTimer.start(clock, 45);
      clock
        ..advance(const Duration(minutes: 5))
        ..setWall(DateTime.utc(2026, 12, 22, 9));
      expect(timer.submittedAt(), DateTime.utc(2026, 12, 23, 9, 5));
    });

    test('never past end_at: a phone reopened a week later sends the end time', () {
      final clock = FakeExamClock(DateTime.utc(2026, 12, 30, 9));
      final timer = ExamTimer.resume(
        clock,
        startedAt: DateTime.utc(2026, 12, 23, 9),
        endAt: DateTime.utc(2026, 12, 23, 9, 45),
        seen: const Duration(minutes: 20),
      );
      expect(timer.submittedAt(), DateTime.utc(2026, 12, 23, 9, 45));
    });
  });

  group('with a boot clock (Android)', () {
    final startedAt = DateTime.utc(2026, 12, 23, 9);
    final endAt = DateTime.utc(2026, 12, 23, 9, 45);

    Future<ExamTimer> started(FakeExamClock clock) async => ExamTimer.start(clock, 45, boot: await clock.boot());

    test('killed, clock set back an hour, an hour passes: the hour counts (it is over)', () async {
      final clock = FakeExamClock.android(startedAt);
      final timer = await started(clock);
      clock.advance(const Duration(minutes: 10));
      timer.observe(await clock.boot());
      final (seen, saved) = (timer.seen, timer.lastBoot); // what the tick saves before the kill
      clock
        ..setWall(clock.now().subtract(const Duration(hours: 1)))
        ..advance(const Duration(minutes: 50)); // the app is dead; the boot clock runs
      final reopened = ExamTimer.resume(
        clock,
        startedAt: startedAt,
        endAt: endAt,
        seen: seen,
        savedBoot: saved,
        boot: await clock.boot(),
      );
      expect(reopened.elapsed(), const Duration(hours: 1));
      expect(reopened.isOver, isTrue);
    });

    test('asleep with the clock set back: the boot clock counts the sleep', () async {
      final clock = FakeExamClock.android(startedAt);
      final timer = await started(clock);
      clock
        ..advance(const Duration(minutes: 5))
        ..setWall(startedAt.subtract(const Duration(hours: 3)))
        ..sleep(const Duration(minutes: 20)); // the stopwatch stops in deep sleep
      timer.observe(await clock.boot());
      expect(timer.remaining(), const Duration(minutes: 20));
    });

    test('the wall clock moved forward (an automatic time correction) takes no time away', () async {
      final clock = FakeExamClock.android(startedAt);
      final timer = await started(clock);
      clock
        ..advance(const Duration(minutes: 5))
        ..advanceWallOnly(const Duration(minutes: 30));
      timer.observe(await clock.boot());
      expect(timer.remaining(), const Duration(minutes: 40));
    });

    test('without a boot clock the wall clock still counts (the end time is the authority)', () {
      final clock = FakeExamClock(startedAt);
      final timer = ExamTimer.start(clock, 45);
      clock.advanceWallOnly(const Duration(minutes: 30));
      expect(timer.remaining(), const Duration(minutes: 15));
    });

    test('the phone restarted since the save: the wall clock counts the time away, then the new boot clock', () async {
      final clock = FakeExamClock.android(startedAt);
      final timer = await started(clock);
      clock.advance(const Duration(minutes: 10));
      timer.observe(await clock.boot());
      final (seen, saved) = (timer.seen, timer.lastBoot);
      clock
        ..reboot()
        ..advance(const Duration(minutes: 5));
      final reopened = ExamTimer.resume(
        clock,
        startedAt: startedAt,
        endAt: endAt,
        seen: seen,
        savedBoot: saved,
        boot: await clock.boot(),
      );
      expect(reopened.remaining(), const Duration(minutes: 30));
      expect(reopened.lastBoot, await clock.boot());
      clock
        ..setWall(startedAt)
        ..sleep(const Duration(minutes: 10));
      reopened.observe(await clock.boot());
      expect(reopened.remaining(), const Duration(minutes: 20), reason: 'counted from the new boot clock');
    });

    test('restarted and the clock set back before reopening: the saved reading still stands', () async {
      final clock = FakeExamClock.android(startedAt);
      final timer = await started(clock);
      clock.advance(const Duration(minutes: 12));
      timer.observe(await clock.boot());
      final (seen, saved) = (timer.seen, timer.lastBoot);
      clock
        ..reboot()
        ..setWall(startedAt.subtract(const Duration(hours: 1)));
      final reopened = ExamTimer.resume(
        clock,
        startedAt: startedAt,
        endAt: endAt,
        seen: seen,
        savedBoot: saved,
        boot: await clock.boot(),
      );
      expect(reopened.remaining(), const Duration(minutes: 33));
    });

    test('readings from another boot, or going backward, are not compared', () {
      const a = BootReading(1, Duration(minutes: 10));
      expect(const BootReading(1, Duration(minutes: 25)).since(a), const Duration(minutes: 15));
      expect(const BootReading(2, Duration(minutes: 25)).since(a), isNull);
      expect(const BootReading(1, Duration(minutes: 5)).since(a), isNull);
      expect(const BootReading(1, Duration(minutes: 5)).since(null), isNull);
    });
  });
}
