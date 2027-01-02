import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/campus365_api.dart';
import '../../../core/api/course_api.dart';
import '../../../core/api/course_call.dart';
import '../../../core/auth/session.dart';
import '../../onboarding/data/target_controller.dart';
import '../../result/data/attempt_sync.dart';
import '../domain/xp_board.dart';

/// The tabs (FR-8.3). Weeks start on Sunday, in Bangladesh time: course-service decides.
enum LeaderboardTimeframe {
  weekly('weekly'),
  monthly('monthly'),
  allTime('all');

  const LeaderboardTimeframe(this.query);

  final String query;
}

/// Which board: its period, and everyone's or only the student's own unit.
typedef BoardKey = ({LeaderboardTimeframe timeframe, bool unit});

/// Why there is no leaderboard to show.
sealed class LeaderboardProblem implements Exception {
  const LeaderboardProblem();
}

/// Not signed in (demo mode, or the session ended): "Sign in to see this".
final class LeaderboardSignedOut extends LeaderboardProblem {
  const LeaderboardSignedOut();
}

/// course-service can't be reached (no internet, timeout, 5xx): try again later.
final class LeaderboardOffline extends LeaderboardProblem {
  const LeaderboardOffline();
}

/// An answer the app doesn't read, or a 4xx: "Not available".
final class LeaderboardUnavailable extends LeaderboardProblem {
  const LeaderboardUnavailable();
}

/// How many rows one tab shows (the first page).
const leaderboardRows = 50;

/// Admission Aid's own leaderboard (F130, D-100), for a signed-in student; in demo mode nothing is called. Asked again
/// when a hand-in reached course-service. Throws a [LeaderboardProblem].
final leaderboardProvider = FutureProvider.autoDispose.family<XpBoard, BoardKey>((ref, key) async {
  ref.watch(syncRevisionProvider); // a mock or drill was graded there: the XP may have changed
  final target = key.unit ? ref.watch(targetProvider).value : null;
  final session = await ref.watch(sessionProvider.future);
  if (session is! SignedIn) throw const LeaderboardSignedOut();
  final api = ref.read(courseApiProvider);
  return _problems(
    () => courseCall(
      ref.read(sessionProvider.notifier),
      'leaderboard',
      (token) =>
          api.leaderboard(timeframe: key.timeframe.query, courseId: target, perPage: leaderboardRows, token: token),
    ),
  );
}, retry: (_, _) => null);

/// What earns how much, for "How do I earn XP?".
final myXpProvider = FutureProvider.autoDispose<MyXp>((ref) async {
  final session = await ref.watch(sessionProvider.future);
  if (session is! SignedIn) throw const LeaderboardSignedOut();
  final api = ref.read(courseApiProvider);
  return _problems(() => courseCall(ref.read(sessionProvider.notifier), 'my_xp', (token) => api.myXp(token: token)));
}, retry: (_, _) => null);

/// Shows the student on the boards, or not. Throws a [LeaderboardProblem]. Finishes, and has the boards asked again, also
/// when the page that asked is gone.
final showOnBoardsProvider = Provider<Future<void> Function({required bool visible})>(
  (ref) => ({required visible}) async {
    final api = ref.read(courseApiProvider);
    await _problems(
      () => courseCall(
        ref.read(sessionProvider.notifier),
        'show_me',
        (token) => api.showOnLeaderboard(visible: visible, token: token),
      ),
    );
    ref.invalidate(leaderboardProvider);
  },
);

Future<T> _problems<T>(Future<T> Function() call) async {
  try {
    return await call();
  } on CourseApiUnauthorized {
    throw const LeaderboardSignedOut();
  } on CourseApiUnavailable {
    throw const LeaderboardOffline();
  } on Campus365Unavailable {
    throw const LeaderboardOffline();
  } on Exception {
    throw const LeaderboardUnavailable();
  }
}
