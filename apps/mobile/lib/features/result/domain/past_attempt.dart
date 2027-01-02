/// One attempt course-service holds, as `GET /api/v1/attempts` lists it (F132). Only what bringing it back needs.
final class PastAttempt {
  const PastAttempt({
    required this.id,
    required this.courseId,
    required this.noteCode,
    required this.release,
    required this.mode,
    required this.startedAt,
    required this.submittedAt,
    required this.seconds,
  });

  final String id;
  final String courseId;
  final String noteCode;
  final String release;

  /// `mock`, `ranked` or `drill`.
  final String mode;
  final DateTime startedAt;
  final DateTime submittedAt;
  final int seconds;
}

/// A page of them, newest first, and how many there are in all. Throws [FormatException] for an answer that isn't one; an
/// attempt the phone doesn't keep (another mode, or no course said) is left out.
({List<PastAttempt> items, int total}) pastAttempts(Object? json) {
  if (json is! Map || json['items'] is! List || json['total'] is! int) throw const FormatException('attempts');
  return (items: [for (final item in json['items'] as List) ?_past(item)], total: json['total'] as int);
}

PastAttempt? _past(Object? json) {
  if (json is! Map) throw const FormatException('attempts: item');
  String text(String key) => switch (json[key]) {
    final String value when value.isNotEmpty => value,
    _ => throw FormatException('attempts: $key'),
  };
  DateTime time(String key) => DateTime.tryParse(text(key))?.toUtc() ?? (throw FormatException('attempts: $key'));
  final mode = text('mode');
  final course = json['course_id'];
  if (!const ['mock', 'ranked', 'drill'].contains(mode) || course is! String || course.isEmpty) return null;
  final seconds = json['time_taken_seconds'];
  return PastAttempt(
    id: text('attempt_id'),
    courseId: course,
    noteCode: text('note_code'),
    release: text('release'),
    mode: mode,
    startedAt: time('started_at'),
    submittedAt: time('submitted_at'),
    seconds: seconds is int && seconds >= 0 ? seconds : 0,
  );
}

typedef PastAnswer = ({String questionId, String? choice, bool flagged});

/// The answers of [past] in `GET /attempts/{id}`. Throws [FormatException] when it is another attempt, or was graded on
/// another release since it was listed.
List<PastAnswer> answersOf(Object? json, PastAttempt past) {
  if (json is! Map ||
      '${json['attempt_id']}'.toLowerCase() != past.id.toLowerCase() ||
      json['note_code'] != past.noteCode ||
      json['release'] != past.release) {
    throw const FormatException('attempt: not the one asked for');
  }
  final answers = json['answers'];
  if (answers is! List) throw const FormatException('attempt: answers');
  return [
    for (final a in answers)
      if (a case {'question_id': final String id, 'choice': final String? choice})
        (questionId: id, choice: choice, flagged: a['flagged'] == true)
      else
        throw const FormatException('attempt: answer'),
  ];
}
