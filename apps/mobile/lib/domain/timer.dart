/// The mock timer (docs/Exam_Engine_Spec.md §3, FR-4.4, NFR-R2, D-035). Pure Dart: the clocks are passed in.
///
/// Elapsed time never goes down, and the largest value read is saved with the exam on every tick and tap, together
/// with the boot clock read at that moment. It is the largest of:
/// - the value saved before (time already counted is never given back);
/// - this run's stopwatch, added to the elapsed time when the run began;
/// - with a boot clock ([BootReading]: time since the phone started, counting deep sleep, untouched by wall-clock
///   changes): the elapsed time at the last boot reading saved or read on this boot, plus the boot clock's time since.
///   This holds across an app kill and while the phone sleeps, whatever the wall clock is set to;
/// - without a boot clock reading from this boot (no boot clock, or the phone restarted since the last save): wall
///   clock − `started_at`, the saved end time being the authority.
///
/// So with a boot clock a wall clock moved backward gives nothing back and one moved forward (an automatic time
/// correction) takes nothing away; only a restart falls back to the wall clock.
library;

/// The clocks the timer reads.
abstract interface class ExamClock {
  /// The wall clock, in UTC.
  DateTime now();

  /// A stopwatch for this run that never runs backward, from any origin; only differences are used.
  Duration monotonic();

  /// The phone's boot clock, or null where there is none (`core/platform/exam_clock.dart`).
  Future<BootReading?> boot();
}

/// Time since the phone started, counting deep sleep, which no wall-clock change moves; [boot] tells restarts apart.
final class BootReading {
  const BootReading(this.boot, this.elapsed);

  final int boot;
  final Duration elapsed;

  /// The time from [earlier] to this reading, when both come from the same boot; otherwise null.
  Duration? since(BootReading? earlier) {
    if (earlier == null || earlier.boot != boot || elapsed < earlier.elapsed) return null;
    return elapsed - earlier.elapsed;
  }

  @override
  bool operator ==(Object other) => other is BootReading && other.boot == boot && other.elapsed == elapsed;

  @override
  int get hashCode => Object.hash(boot, elapsed);

  @override
  String toString() => 'BootReading($boot, $elapsed)';
}

/// One exam's clock. Times are whole seconds in UTC, so what is saved reads back the same.
final class ExamTimer {
  ExamTimer._(this._clock, this.startedAt, this.endAt, Duration elapsed)
    : _seen = elapsed,
      _runElapsed = elapsed,
      _runMonotonic = _clock.monotonic();

  /// A new exam: `started_at` is now (to the second) and `end_at` is [durationMin] later; [boot] is the boot clock
  /// read just before. Save both times (and [lastBoot]) before showing question 1.
  factory ExamTimer.start(ExamClock clock, int durationMin, {BootReading? boot}) {
    if (durationMin <= 0) throw ArgumentError.value(durationMin, 'durationMin', 'must be > 0');
    final startedAt = _wholeSeconds(clock.now());
    return ExamTimer._(clock, startedAt, startedAt.add(Duration(minutes: durationMin)), Duration.zero)
      .._anchor(boot, Duration.zero);
  }

  /// An exam saved earlier, e.g. after the app was killed: the same end time, never less elapsed time than [seen]
  /// (the largest value saved with it), plus the boot clock's time since [savedBoot] (read with [seen]) when [boot],
  /// read now, is from the same boot. Otherwise the wall clock counts the time away.
  factory ExamTimer.resume(
    ExamClock clock, {
    required DateTime startedAt,
    required DateTime endAt,
    required Duration seen,
    BootReading? savedBoot,
    BootReading? boot,
  }) {
    if (!endAt.isAfter(startedAt)) throw ArgumentError('end_at must be after started_at');
    final start = startedAt.toUtc();
    final sinceSaved = boot?.since(savedBoot);
    final Duration elapsed;
    if (sinceSaved != null) {
      elapsed = seen + sinceSaved; // the wall clock is not read: it may have been moved meanwhile
    } else {
      final wall = clock.now().difference(start);
      elapsed = wall > seen ? wall : seen; // a restart (or no boot clock): the wall clock counts the time away
    }
    return ExamTimer._(clock, start, endAt.toUtc(), elapsed).._anchor(boot, elapsed);
  }

  final ExamClock _clock;
  final DateTime startedAt;
  final DateTime endAt;
  Duration _seen;

  // This run's stopwatch, from the elapsed time when the run began.
  final Duration _runElapsed;
  final Duration _runMonotonic;

  // The latest boot clock reading and the elapsed time at it; null without a boot clock on this boot.
  BootReading? _boot;
  Duration _bootElapsed = Duration.zero;

  Duration get length => endAt.difference(startedAt);

  /// The largest elapsed time read so far: save it with the exam (on every tick and tap), with [lastBoot].
  Duration get seen => _seen;

  /// The boot clock reading the timer counts from, or null: save it with [seen].
  BootReading? get lastBoot => _boot;

  /// Counts the time since the last boot reading, then counts from [boot] (a fresh reading, e.g. at a tick or tap). A
  /// first reading starts the count. (A restart ends the app, so a run never sees two boots: [ExamTimer.resume]
  /// handles that.)
  void observe(BootReading? boot) {
    if (boot == null) return;
    if (boot.since(_boot) case final since?) _seen = _max(_seen, _bootElapsed + since);
    elapsed();
    _anchor(boot, _seen);
  }

  /// Reads the clocks; never less than the last reading.
  Duration elapsed() {
    final run = _runElapsed + (_clock.monotonic() - _runMonotonic);
    var next = _max(_seen, run);
    if (_boot == null) next = _max(next, _wall()); // no boot clock on this boot: the end time is the authority
    _seen = next;
    return _seen;
  }

  /// Time left, never below zero.
  Duration remaining() {
    final left = length - elapsed();
    return left.isNegative ? Duration.zero : left;
  }

  /// Time is up: the exam must submit itself.
  bool get isOver => remaining() == Duration.zero;

  /// When the answers were handed in: `started_at` + elapsed, to the whole second below, and never past `end_at`
  /// (answers stop at the end time, so a phone reopened days later still sends a valid attempt). Never before
  /// `started_at`, whatever the wall clock says (API_Design, F020).
  DateTime submittedAt() {
    final taken = _min(elapsed(), length);
    return startedAt.add(Duration(seconds: taken.inSeconds));
  }

  void _anchor(BootReading? boot, Duration elapsed) {
    if (boot == null) return;
    _boot = boot;
    _bootElapsed = elapsed;
  }

  Duration _wall() {
    final wall = _clock.now().difference(startedAt);
    return wall.isNegative ? Duration.zero : wall;
  }
}

DateTime _wholeSeconds(DateTime t) {
  final utc = t.toUtc();
  return DateTime.utc(utc.year, utc.month, utc.day, utc.hour, utc.minute, utc.second);
}

Duration _max(Duration a, Duration b) => a >= b ? a : b;
Duration _min(Duration a, Duration b) => a <= b ? a : b;
