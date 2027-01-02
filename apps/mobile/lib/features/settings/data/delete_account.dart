import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../bank/data/bank_hand_in.dart';
import '../../../core/api/course_api.dart';
import '../../../core/auth/session.dart';
import '../../result/data/attempt_sync.dart';

/// The request is in, but this phone couldn't be cleared.
class PhoneNotCleared implements Exception {
  const PhoneNotCleared();
}

/// Delete my account (F119, D-090): ask course-service (`POST /api/v1/me/account-deletion`), which deletes the course data
/// at once and passes the request to staff, as Campus365 has no endpoint for it; then sign out, which clears this phone.
/// The attempt sync is held meanwhile, so nothing queued is sent after the deletion. A refused token is refreshed once
/// (Rule I4). Asking twice is harmless: the first request stays.
class DeleteAccount {
  DeleteAccount({required this._api, required this._sync, required this._session, required this._dropPractices});

  final CourseApi _api;
  final AttemptSync _sync;
  final SessionController _session;
  final Future<void> Function() _dropPractices;

  /// Throws [CourseApiUnauthorized] when the session has ended, another [CourseApiException] or `Campus365Unavailable`
  /// when it wasn't asked (the student stays signed in and the phone keeps everything), [PhoneNotCleared] after it was.
  Future<void> run() => _sync.hold(() async {
    await _dropPractices(); // none that waits is stored again after the delete (F130)
    final held = await _session.currentToken();
    if (held == null) throw const CourseApiUnauthorized('delete_account');
    try {
      await _api.requestAccountDeletion(token: held.token);
    } on CourseApiUnauthorized {
      final fresh = await _session.renew(held);
      if (fresh == null) rethrow; // the refresh was refused: the session has ended
      try {
        await _api.requestAccountDeletion(token: fresh.token);
      } on CourseApiUnauthorized {
        await _session.expireIf(fresh);
        rethrow;
      }
    }
    try {
      await _session.signOut();
    } on Object {
      throw const PhoneNotCleared(); // an Error from the store too: the request is in, and the student must hear so
    }
  });
}

final deleteAccountProvider = Provider<DeleteAccount>(
  (ref) => DeleteAccount(
    api: ref.watch(courseApiProvider),
    sync: ref.watch(attemptSyncProvider),
    session: ref.read(sessionProvider.notifier),
    dropPractices: () => ref.read(bankHandInProvider.notifier).drop(),
  ),
);
