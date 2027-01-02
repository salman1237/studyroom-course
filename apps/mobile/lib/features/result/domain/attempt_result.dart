import '../../../domain/exact.dart';

/// A result as the result screen shows it, read from either source: the phone's grading at submit (`local`) or
/// course-service's (`server`, API_Design §3 `AttemptResult`), which replaces it. Both carry these fields; anything
/// else is ignored. Throws [FormatException] for a result without them (never shown half-read).
final class AttemptResult {
  const AttemptResult({
    required this.mark,
    required this.percent,
    required this.scoredTotal,
    required this.counts,
    required this.bySubject,
    required this.timeTakenSeconds,
    this.onTime,
    this.fullMarks,
    this.xp,
  });

  factory AttemptResult.fromJson(Object? json) {
    if (json is! Map) throw const FormatException('result: not an object');
    final counts = json['counts'];
    final subjects = json['by_subject'];
    if (counts is! Map || subjects is! Map) throw const FormatException('result: counts / by_subject');
    return AttemptResult(
      mark: _decimal(json['mark'], 'mark'),
      percent: _decimal(json['percent'], 'percent'),
      scoredTotal: _count(json['scored_total'], 'scored_total'),
      fullMarks: json['full_marks'] == null ? null : _decimal(json['full_marks'], 'full_marks'),
      counts: ResultCounts(
        right: _count(counts['right'], 'counts.right'),
        wrong: _count(counts['wrong'], 'counts.wrong'),
        blank: _count(counts['blank'], 'counts.blank'),
        bonus: _count(counts['bonus'], 'counts.bonus'),
        held: _count(counts['held'], 'counts.held'),
      ),
      bySubject: _subjects(subjects),
      timeTakenSeconds: _count(json['time_taken_seconds'], 'time_taken_seconds'),
      onTime: switch (json['on_time']) {
        final bool value => value,
        null => null,
        _ => throw const FormatException('result: on_time'),
      },
      xp: json['xp'] is int ? json['xp'] as int : null,
    );
  }

  /// Decimal strings as course-service reports them ("61.75", "68.6"): shown as text, compared exactly.
  final String mark;
  final String percent;

  /// Questions that count (held ones don't).
  final int scoredTotal;

  /// What those questions are worth together, on a paper with its own mark per right answer (F115); null: 1 each.
  final String? fullMarks;

  /// What the mark is out of.
  Exact get outOf => fullMarks == null ? Exact.integer(scoredTotal) : Exact.tryParse(fullMarks!)!;
  final ResultCounts counts;

  /// Subject id → its line, in paper order.
  final Map<String, SubjectLine> bySubject;
  final int timeTakenSeconds;

  /// A ranked mock's (F050): handed in by its end and received within the upload window, so it counts as ranked;
  /// null for any other attempt.
  final bool? onTime;

  /// What it earned (F129), once course-service has counted it; null from the phone's own grading.
  final int? xp;

  /// Exact values of [mark] and [percent] (checked when read, so never null).
  Exact get markValue => Exact.tryParse(mark)!;
  Exact get percentValue => Exact.tryParse(percent)!;
}

final class ResultCounts {
  const ResultCounts({
    required this.right,
    required this.wrong,
    required this.blank,
    required this.bonus,
    required this.held,
  });

  final int right;
  final int wrong;
  final int blank;
  final int bonus;

  /// Under review: shown, never scored.
  final int held;
}

final class SubjectLine {
  const SubjectLine({required this.mark, required this.right, required this.wrong, required this.blank});

  final String mark;
  final int right;
  final int wrong;
  final int blank;
}

Map<String, SubjectLine> _subjects(Map<Object?, Object?> subjects) => {
  for (final MapEntry(:key, :value) in subjects.entries) _subjectId(key): _subject(value, '$key'),
};

String _subjectId(Object? key) => key is String ? key : throw const FormatException('result: by_subject key');

SubjectLine _subject(Object? value, String id) {
  if (value is! Map) throw FormatException('result: by_subject.$id');
  return SubjectLine(
    mark: _decimal(value['mark'], '$id.mark'),
    right: _count(value['right'], '$id.right'),
    wrong: _count(value['wrong'], '$id.wrong'),
    blank: _count(value['blank'], '$id.blank'),
  );
}

String _decimal(Object? value, String what) {
  if (value is! String || Exact.tryParse(value) == null) throw FormatException('result: $what');
  return value;
}

int _count(Object? value, String what) {
  if (value is! int || value < 0) throw FormatException('result: $what');
  return value;
}
