import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/telemetry/event_log.dart';
import 'package:studyroom_course/features/papers/data/catalog.dart';

/// course-service's attempts routes, faked: every call is recorded (the body exactly as sent); [onSubmit] answers a
/// POST (default: a graded result for the payload, as course-service would) and [onAttempt] a GET.
class FakeCourseApi implements CourseApi {
  final posts = <String>[];
  final gets = <String>[];

  /// The token each call carried, in call order (POSTs and GETs together).
  final tokens = <String>[];

  /// The answer to each POST (the payload is given); throw a CourseApiException to fail it.
  Future<String> Function(String payload) onSubmit = (payload) async => serverResult(payload);
  Future<String> Function(String attemptId) onAttempt = (id) async => throw const CourseApiNotFound('attempt', 404);

  @override
  Future<String> submitAttempt(String payload, {required String token}) {
    posts.add(payload);
    tokens.add(token);
    return onSubmit(payload);
  }

  @override
  Future<String> attempt(String attemptId, {required String token}) {
    gets.add(attemptId);
    tokens.add(token);
    return onAttempt(attemptId);
  }

  @override
  Dio get dio => throw UnimplementedError();

  @override
  Future<List<CourseSummary>> courses() => throw UnimplementedError();

  @override
  Future<CourseDetail> course(String courseId) => throw UnimplementedError();

  @override
  Future<BundleResponse> bundle(String noteCode, {String? ifNoneMatch}) => throw UnimplementedError();
}

/// A result shaped like course-service's `AttemptResult` for [payload]: its client mark (or [mark]), and
/// `grade_matches_client` true unless [mark] differs. [stored]: as `GET /attempts/{id}` gives it, with `answers` (the
/// payload's choices, or [answers] instead, plus one question left blank).
String serverResult(
  String payload, {
  String? mark,
  String percent = '50.0',
  bool stored = false,
  Map<String, String>? answers,
}) {
  final p = jsonDecode(payload) as Map<String, Object?>;
  final client = p['client_result'] as Map<String, Object?>?;
  final shown = mark ?? (client?['mark'] as String?) ?? '1.00';
  return jsonEncode({
    'attempt_id': p['attempt_id'],
    'note_code': p['note_code'],
    'release': p['release'],
    'mode': 'mock',
    'started_at': p['started_at'],
    'submitted_at': p['submitted_at'],
    'time_taken_seconds': 600,
    'mark': shown,
    'percent': (client?['percent'] as String?) ?? percent,
    'scored_total': 4,
    'counts': {'right': 1, 'wrong': 0, 'blank': 2, 'bonus': 1, 'held': 1},
    'by_subject': {
      'physics': {'mark': '1.00', 'percent': '50.0', 'right': 1, 'wrong': 0, 'blank': 1},
    },
    'grade_matches_client': client == null ? null : shown == client['mark'],
    if (stored)
      'answers': [
        for (final (i, MapEntry(:key, :value))
            in (answers ?? (p['answers'] as Map).cast<String, String>()).entries.indexed)
          {'question_id': key, 'num': i + 1, 'choice': value, 'outcome': 'right', 'flagged': false},
        {'question_id': 'q-blank', 'num': 99, 'choice': null, 'outcome': 'blank', 'flagged': false},
      ],
  });
}

/// Events logged, with their ids.
class SpyEventLog implements EventLog {
  final events = <(String, Map<String, String>)>[];

  @override
  void event(String name, Map<String, String> ids) => events.add((name, ids));
}
