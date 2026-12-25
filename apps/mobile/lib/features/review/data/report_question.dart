import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/course_api.dart';
import '../../../core/auth/session.dart';
import '../domain/report_reason.dart';

/// "Report this question" (FR-5.5, F061, Q-07): sends one report to course-service, which stores it for the
/// Campus365 team. Signed in only. A token course-service refuses is refreshed once and the call retried; refused
/// again, the session ends ("Please sign in again", Rule I4). Nothing is stored on the phone and nothing is queued:
/// the student sees at once whether it was sent, and can send it again (a repeat replaces their open report).
class ReportQuestion {
  ReportQuestion({required this._api, required this._session});

  final CourseApi _api;
  final SessionController _session;

  /// Throws [CourseApiUnauthorized] when the student isn't signed in or the token is refused after a refresh;
  /// [CourseApiNotFound] when course-service doesn't have that question in that release; another
  /// [CourseApiException] when it can't be reached or refuses; `Campus365Unavailable` when the refresh can't reach
  /// Campus365.
  Future<void> send({
    required String noteCode,
    required String release,
    required String questionId,
    required ReportReason reason,
    required String note,
  }) async {
    Future<void> call(String token) => _api.reportQuestion(
      noteCode: noteCode,
      release: release,
      questionId: questionId,
      reason: reason.wire,
      note: reportNote(note),
      token: token,
    );
    final held = await _session.currentToken();
    if (held == null) throw const CourseApiUnauthorized('reports');
    try {
      await call(held.token);
    } on CourseApiUnauthorized {
      final fresh = await _session.renew(held);
      if (fresh == null) rethrow; // the refresh was refused: the session has ended
      try {
        await call(fresh.token);
      } on CourseApiUnauthorized {
        await _session.expireIf(fresh);
        rethrow;
      }
    }
  }
}

final reportQuestionProvider = Provider<ReportQuestion>(
  (ref) => ReportQuestion(api: ref.watch(courseApiProvider), session: ref.read(sessionProvider.notifier)),
);
