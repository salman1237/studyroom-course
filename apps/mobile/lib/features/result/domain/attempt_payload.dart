import 'dart:convert';

/// The `POST /api/v1/attempts` body for a submitted mock (API_Design §3, D-026), built once at submit and queued: it
/// is resent unchanged. Times are UTC with a `Z`; only answered questions are sent (a mock's missing question is
/// blank), answers by question id and flags sorted, so the same attempt is always the same text.
/// [clientMark]/[clientPercent] are the phone's grading (decimal strings), left out when the phone couldn't grade it.
String attemptPayload({
  required String attemptId,
  required String noteCode,
  required String release,
  required DateTime startedAt,
  required DateTime submittedAt,
  required Map<String, String> answers,
  required Set<String> flags,
  String? clientMark,
  String? clientPercent,
}) {
  if (submittedAt.isBefore(startedAt)) {
    // course-service refuses this for good (D-026); the exam timer never produces it
    throw ArgumentError.value(submittedAt, 'submittedAt', 'before startedAt');
  }
  final ids = answers.keys.toList()..sort();
  return jsonEncode({
    'attempt_id': attemptId,
    'note_code': noteCode,
    'release': release,
    'mode': 'mock',
    'started_at': _utc(startedAt),
    'submitted_at': _utc(submittedAt),
    'answers': {for (final id in ids) id: answers[id]},
    'flags': flags.toList()..sort(),
    if (clientMark != null) 'client_result': {'mark': clientMark, 'percent': ?clientPercent},
  });
}

/// The `POST /api/v1/attempts` body for one set of a drill (F041, API_Design §3): `mode: drill`, every question shown
/// in [answers] (null = skipped; course-service grades over these only), no flags and no client mark (accuracy only).
String drillPayload({
  required String attemptId,
  required String noteCode,
  required String release,
  required DateTime startedAt,
  required DateTime submittedAt,
  required Map<String, String?> answers,
}) {
  if (submittedAt.isBefore(startedAt)) throw ArgumentError.value(submittedAt, 'submittedAt', 'before startedAt');
  final ids = answers.keys.toList()..sort();
  return jsonEncode({
    'attempt_id': attemptId,
    'note_code': noteCode,
    'release': release,
    'mode': 'drill',
    'started_at': _utc(startedAt),
    'submitted_at': _utc(submittedAt),
    'answers': {for (final id in ids) id: answers[id]},
    'flags': const <String>[],
  });
}

/// `2026-12-23T09:00:00Z`: whole seconds (the exam stores whole seconds), always UTC.
String _utc(DateTime t) {
  final u = t.toUtc();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${u.year.toString().padLeft(4, '0')}-${two(u.month)}-${two(u.day)}T${two(u.hour)}:${two(u.minute)}:'
      '${two(u.second)}Z';
}

/// The `POST /api/v1/ranked/{note_code}/submit` body for a handed-in ranked mock (F050, API_Design §2), built once at
/// hand-in and queued: resent unchanged. [submittedAt] is on the server's clock (the phone's hand-in plus the offset
/// measured at start). Only answered questions are sent, flags sorted, so the same hand-in is always the same text.
String rankedPayload({
  required String attemptId,
  required String release,
  required DateTime submittedAt,
  required Map<String, String> answers,
  required Set<String> flags,
}) {
  final ids = answers.keys.toList()..sort();
  return jsonEncode({
    'attempt_id': attemptId,
    'release': release,
    'submitted_at': _utc(submittedAt),
    'answers': {for (final id in ids) id: answers[id]},
    'flags': flags.toList()..sort(),
  });
}
