import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/course_api.dart';
import '../../../core/auth/session.dart';
import '../../../domain/timer.dart';
import '../../exam/data/exam_controller.dart';
import '../domain/ranked_start.dart';

/// Starts a ranked mock on course-service (F050, FR-4.8): online and signed in only, since its clock and its answers
/// are the server's. A token course-service refuses is refreshed once and the call retried; refused again, the session
/// ends (Rule I4). Nothing is stored here: the exam controller stores the exam.
class RankedStarter {
  RankedStarter({required this._api, required this._session, required this._clock});

  final CourseApi _api;
  final SessionController _session;
  final ExamClock _clock;

  /// My ranked mock of [noteCode]. Throws [CourseApiConflict] when I have handed it in already, [CourseApiNotFound]
  /// when the paper isn't ranked (any more), [CourseApiUnauthorized] when I'm not signed in (or the token is refused
  /// after a refresh), another [CourseApiException] when course-service can't be reached, and [RankedShapeError] for an
  /// answer the exam can't run.
  Future<RankedStart> start(String noteCode) async {
    Future<RankedStart> call(String token) async {
      final text = await _api.startRanked(noteCode, token: token);
      return RankedStart.parse(text, noteCode: noteCode, receivedAt: _clock.now());
    }

    final held = await _session.currentToken();
    if (held == null) throw const CourseApiUnauthorized('ranked_start');
    try {
      return await call(held.token);
    } on CourseApiUnauthorized {
      final fresh = await _session.renew(held);
      if (fresh == null) rethrow; // the refresh was refused: the session has ended
      try {
        return await call(fresh.token);
      } on CourseApiUnauthorized {
        await _session.expireIf(fresh);
        rethrow;
      }
    }
  }
}

final rankedStarterProvider = Provider<RankedStarter>(
  (ref) => RankedStarter(
    api: ref.watch(courseApiProvider),
    session: ref.read(sessionProvider.notifier),
    clock: ref.watch(examClockProvider),
  ),
);
