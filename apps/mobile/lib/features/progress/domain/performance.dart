import '../../course_home/domain/home.dart' show SubjectTally;

/// `GET /api/v1/me/performance` (F133): everything course-service has stored of the student, in every course: mocks, drills
/// and question-bank practice. A record, never a mark; [accuracy] leaves out answers that aren't verified yet.
final class Performance {
  const Performance({
    required this.answered,
    required this.accuracy,
    required this.minutes,
    required this.activeDays,
    required this.subjects,
  });

  /// Throws [FormatException] for an answer without what the app shows.
  factory Performance.fromJson(Object? json) {
    if (json is! Map || json['by_subject'] is! List) throw const FormatException('performance');
    int count(Map<Object?, Object?> from, String key) => switch (from[key]) {
      final int value when value >= 0 => value,
      _ => throw FormatException('performance: $key'),
    };
    final accuracy = json['accuracy'];
    if (accuracy is! String? || (accuracy != null && double.tryParse(accuracy) == null)) {
      throw const FormatException('performance: accuracy');
    }
    return Performance(
      answered: count(json, 'answered') + count(json, 'unverified'),
      accuracy: accuracy,
      minutes: count(json, 'minutes'),
      activeDays: count(json, 'active_days'),
      subjects: [
        for (final s in json['by_subject'] as List)
          if (s case {'subject': final String subject})
            SubjectTally(subject: subject, right: count(s, 'right'), wrong: count(s, 'answered') - count(s, 'right'))
          else
            throw const FormatException('performance: subject'),
      ],
    );
  }

  /// Every question answered, also those whose answer isn't verified yet.
  final int answered;

  /// Percent with one decimal ("65.0"); null before an answer that counts.
  final String? accuracy;
  final int minutes;

  /// Days with an answer among the last 30.
  final int activeDays;

  /// Most answered first.
  final List<SubjectTally> subjects;
}
