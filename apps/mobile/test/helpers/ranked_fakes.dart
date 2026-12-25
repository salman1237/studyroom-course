// F050: course-service's ranked answers, faked (app/modules/ranked, app/domain/ranked.py).
import 'dart:convert';

import 'exam_fakes.dart';

const rankedNoteCode = 'RANK_2026-27';
const rankedAttemptId = '0f8fad5b-d9cb-469f-a165-70867728950e';

/// The paper as course-service serves a ranked one before the hand-in (app/domain/ranked.py `withhold_answers`).
String withheldPaper({int durationMin = 45}) =>
    withheldPaperOf(paperText(noteCode: rankedNoteCode, durationMin: durationMin));

/// [paper] (a bundle's text) as course-service serves it with its answers withheld.
String withheldPaperOf(String paper) {
  final full = jsonDecode(paper) as Map<String, Object?>;
  return jsonEncode({
    ...full,
    'answers_withheld': true,
    'questions': [
      for (final q in full['questions']! as List)
        {...(q as Map<String, Object?>), 'answer': null, 'explanation': null, 'bonus_reason': null},
    ],
  });
}

/// `POST /ranked/{nc}/start`'s answer: started at [startedAt] on the server, whose clock reads [serverTime] now.
String startAnswer({
  required DateTime startedAt,
  required DateTime serverTime,
  int durationMin = 45,
  Duration grace = const Duration(hours: 24),
  String id = rankedAttemptId,
  String? bundle,
}) {
  final ends = startedAt.add(Duration(minutes: durationMin));
  String iso(DateTime t) => t.toUtc().toIso8601String();
  return jsonEncode({
    'attempt_id': id,
    'note_code': rankedNoteCode,
    'release': 'v1-test',
    'started_at': iso(startedAt),
    'ends_at': iso(ends),
    'upload_by': iso(ends.add(grace)),
    'server_time': iso(serverTime),
    'bundle': jsonDecode(bundle ?? withheldPaper(durationMin: durationMin)),
  });
}

/// `POST /ranked/{nc}/submit`'s answer for [payload]: graded, with `on_time` and the full paper.
String submitAnswer(String payload, {bool onTime = true, String? bundle, String? release}) {
  final p = jsonDecode(payload) as Map<String, Object?>;
  return jsonEncode({
    'attempt_id': p['attempt_id'],
    'note_code': rankedNoteCode,
    'release': release ?? p['release'],
    'mode': 'ranked',
    'started_at': '2026-12-23T09:00:00Z',
    'submitted_at': p['submitted_at'],
    'time_taken_seconds': 600,
    'mark': '2.75',
    'percent': '68.8',
    'scored_total': 4,
    'counts': {'right': 2, 'wrong': 1, 'blank': 0, 'bonus': 1, 'held': 1},
    'by_subject': {
      'physics': {'mark': '1.75', 'percent': '87.5', 'right': 2, 'wrong': 1, 'blank': 0},
    },
    'grade_matches_client': null,
    'on_time': onTime,
    'bundle': jsonDecode(bundle ?? paperText(noteCode: rankedNoteCode)),
  });
}
