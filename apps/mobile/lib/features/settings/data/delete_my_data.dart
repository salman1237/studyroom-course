import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../bank/data/bank_hand_in.dart';
import '../../../core/api/course_api.dart';
import '../../../core/auth/session.dart';
import '../../../core/db/exam_store.dart';
import '../../result/data/attempt_sync.dart';
import '../../result/data/history_sync.dart';

/// Delete my course data (FR-9.3, F060, D-050): on course-service first (`DELETE /api/v1/me`), then on this phone (every
/// exam, drill, answer, result, queued send and correction notice: [ExamStore.clear]). With the attempt sync held, so
/// nothing queued is sent in between and puts an attempt back on the server. The phone is wiped only after the server
/// said yes: a failure there leaves both sides as they were. A token course-service refuses is refreshed once and the
/// call retried; refused again, the session ends ("Please sign in again", Rule I4). The Campus365 account, the target
/// and downloaded papers stay.
class DeleteMyData {
  DeleteMyData({
    required this._api,
    required this._store,
    required this._sync,
    required this._session,
    required this._quietly,
    required this._onChanged,
  });

  final CourseApi _api;
  final ExamStore _store;
  final AttemptSync _sync;
  final SessionController _session;

  /// Runs the delete with no practice handed in and no history read back meanwhile (F132).
  final Future<void> Function(Future<void> Function() work) _quietly;
  final void Function() _onChanged;

  /// Throws [CourseApiUnauthorized] when the student isn't signed in, or the token is refused after a refresh (the
  /// session then ends); another [CourseApiException] when course-service can't be reached or refuses (nothing
  /// deleted); `Campus365Unavailable` when the refresh can't reach Campus365 (nothing deleted); the store's error when
  /// the phone can't be wiped after the server deleted.
  Future<void> run() => _sync.hold(() => _quietly(_delete));

  Future<void> _delete() async {
    final held = await _session.currentToken();
    if (held == null) throw const CourseApiUnauthorized('delete_me');
    try {
      await _api.deleteMyData(token: held.token);
    } on CourseApiUnauthorized {
      final fresh = await _session.renew(held);
      if (fresh == null) rethrow; // the refresh was refused: the session has ended
      try {
        await _api.deleteMyData(token: fresh.token);
      } on CourseApiUnauthorized {
        await _session.expireIf(fresh);
        rethrow;
      }
    }
    await _store.clear();
    _onChanged();
  }
}

final deleteMyDataProvider = Provider<DeleteMyData>(
  (ref) => DeleteMyData(
    api: ref.watch(courseApiProvider),
    store: ref.watch(examStoreProvider),
    sync: ref.watch(attemptSyncProvider),
    session: ref.read(sessionProvider.notifier),
    quietly: (work) => ref.read(historySyncProvider).hold(() => ref.read(bankHandInProvider.notifier).hold(work)),
    onChanged: () => ref.read(syncRevisionProvider.notifier).bump(),
  ),
);
