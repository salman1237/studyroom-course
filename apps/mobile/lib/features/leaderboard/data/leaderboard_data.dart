import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/campus365_api.dart';
import '../../../core/auth/session.dart';
import '../../../core/telemetry/event_log.dart';

/// The tabs (FR-8.1). The query values are Q-04's default: the spec types `timeframe` as a free string (default
/// `weekly`); one the server doesn't know answers 4xx and that tab shows "Not available".
enum LeaderboardTimeframe {
  weekly('weekly'),
  monthly('monthly'),
  allTime('all');

  const LeaderboardTimeframe(this.query);

  final String query;
}

/// Why there is no leaderboard to show.
sealed class LeaderboardProblem implements Exception {
  const LeaderboardProblem();
}

/// Not signed in (demo mode, or the session ended): "Sign in to see this".
final class LeaderboardSignedOut extends LeaderboardProblem {
  const LeaderboardSignedOut();
}

/// Campus365 can't be reached (no internet, timeout, 5xx): try again later.
final class LeaderboardOffline extends LeaderboardProblem {
  const LeaderboardOffline();
}

/// A response the app doesn't read (unknown shape, Q-04) or a 4xx: "Not available".
final class LeaderboardUnavailable extends LeaderboardProblem {
  const LeaderboardUnavailable();
}

/// How many rows one tab shows (the first page).
const leaderboardRows = 20;

/// One tab of the Campus365 Study Room leaderboard, read-only. Signed in only: in demo mode nothing is called. A
/// refused token is refreshed once and the call retried once; refused again, the session ends ("Please sign in
/// again", Rule I4). Throws a [LeaderboardProblem].
final leaderboardProvider = FutureProvider.autoDispose.family<Leaderboard, LeaderboardTimeframe>((
  ref,
  timeframe,
) async {
  final session = await ref.watch(sessionProvider.future);
  if (session is! SignedIn) throw const LeaderboardSignedOut();
  final api = ref.read(campus365ApiProvider);
  final controller = ref.read(sessionProvider.notifier);
  final log = ref.read(eventLogProvider); // read now: the tab may be gone when the answer arrives
  Future<Leaderboard> fetch(String token) =>
      api.studyRoomLeaderboard(token, timeframe: timeframe.query, perPage: leaderboardRows);
  try {
    final token = await controller.currentToken();
    if (token == null) throw const LeaderboardSignedOut();
    try {
      return await fetch(token.token);
    } on Campus365Unauthorized {
      final fresh = await controller.renew(token);
      if (fresh == null) throw const LeaderboardSignedOut();
      try {
        return await fetch(fresh.token);
      } on Campus365Unauthorized {
        await controller.expireIf(fresh);
        throw const LeaderboardSignedOut();
      }
    }
  } on Campus365ShapeError {
    log.event('c365_shape_error', const {'endpoint': 'leaderboard'});
    throw const LeaderboardUnavailable(); // Q-04: an answer the app doesn't read
  } on LeaderboardProblem {
    rethrow;
  } on Campus365Unavailable {
    throw const LeaderboardOffline();
  } on Campus365Exception {
    throw const LeaderboardUnavailable(); // shape error or another 4xx
  } on Exception {
    throw const LeaderboardUnavailable(); // the token store can't be read
  }
}, retry: (_, _) => null);
