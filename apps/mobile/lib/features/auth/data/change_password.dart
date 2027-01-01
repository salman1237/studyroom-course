import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/campus365_api.dart';
import '../../../core/auth/session.dart';

/// Campus365 refused the change, and then couldn't be reached to tell whether it was the password or the sign-in: nothing
/// was changed.
class PasswordNotChecked implements Exception {
  const PasswordNotChecked();
}

/// Change the Campus365 password (F117, `PUT /api/v1/auth/change-password`). Campus365 may answer 401 both for a wrong
/// current password and for a sign-in that has ended, so a 401 or 403 is checked with `GET /auth/me`: if the token is
/// still good, it was the password. Else the token is refreshed once and the change sent once more (Rule I4).
class ChangePassword {
  ChangePassword({required this._api, required this._session});

  final Campus365Api _api;
  final SessionController _session;

  /// Throws [Campus365InvalidCredentials] for a wrong current password, [Campus365Unauthorized] when the session has
  /// ended (the router is then back at sign-in), [PasswordNotChecked] when a refusal couldn't be explained, else the
  /// change's own [Campus365Exception]: only that one can mean "it may have changed".
  Future<void> run({required String current, required String next}) async {
    final held = await _session.currentToken();
    if (held == null) throw const Campus365Unauthorized('change_password');
    try {
      await _api.changePassword(held.token, current: current, next: next);
    } on Campus365Unauthorized {
      if (await _accepted(held.token)) throw const Campus365InvalidCredentials('change_password');
      final fresh = await _renewed(held);
      if (fresh == null) rethrow; // the refresh was refused: the session has ended
      try {
        await _api.changePassword(fresh.token, current: current, next: next);
      } on Campus365Unauthorized {
        if (await _accepted(fresh.token)) throw const Campus365InvalidCredentials('change_password');
        await _session.expireIf(fresh);
        rethrow;
      }
    }
  }

  /// Whether Campus365 still takes [token]: any 2xx says so, an unknown body included.
  Future<bool> _accepted(String token) async {
    try {
      await _api.me(token);
      return true;
    } on Campus365ShapeError {
      return true;
    } on Campus365Unauthorized {
      return false;
    } on Campus365Exception {
      throw const PasswordNotChecked();
    }
  }

  Future<SessionToken?> _renewed(SessionToken held) async {
    try {
      return await _session.renew(held);
    } on Campus365Unavailable {
      throw const PasswordNotChecked();
    }
  }
}

final changePasswordProvider = Provider<ChangePassword>(
  (ref) => ChangePassword(api: ref.watch(campus365ApiProvider), session: ref.read(sessionProvider.notifier)),
);
