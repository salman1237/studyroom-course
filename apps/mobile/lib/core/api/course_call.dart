import '../auth/session.dart';
import 'course_api.dart';

/// One call to course-service as the signed-in student (Rule I4): a token it refuses is renewed once and the call
/// repeated; refused again, the session ends ("Please sign in again"). Throws the [CourseApiException] of the call, or
/// `Campus365Unavailable` when Campus365 can't be reached for the renewal.
/// [still]: asked once the token is read, for what belongs to one student: false (someone else signed in meanwhile) sends
/// nothing.
Future<T> courseCall<T>(
  SessionController session,
  String endpoint,
  Future<T> Function(String token) call, {
  bool Function()? still,
}) async {
  final held = await session.currentToken();
  if (held == null || !(still?.call() ?? true)) throw CourseApiUnauthorized(endpoint);
  try {
    return await call(held.token);
  } on CourseApiUnauthorized {
    final fresh = await session.renew(held);
    if (fresh == null) rethrow; // the refresh was refused: the session has ended
    try {
      return await call(fresh.token);
    } on CourseApiUnauthorized {
      await session.expireIf(fresh);
      rethrow;
    }
  }
}
