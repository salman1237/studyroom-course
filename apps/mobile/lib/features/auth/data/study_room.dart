import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/campus365_api.dart';
import '../../../core/auth/session.dart';
import '../../../core/config/app_config.dart';
import '../../../core/db/app_database.dart';

/// The Admission Aid StudyRoom on Campus365 (F128): an account made in this app joins it at its first sign-in here, as
/// the sign-up page says. An account that was there before never joins by itself. Nothing is shown and nothing waits
/// for it: a join that fails is tried again at the next launch or sign-in.
class StudyRoom {
  const StudyRoom(this._ref);

  final Ref _ref;

  String get _roomId => _ref.read(appConfigProvider).studyRoomId;

  /// An account was just made here with [username]; it signs in once its email is confirmed.
  Future<void> accountMade(String username) async {
    if (_roomId.isEmpty) return; // the page said nothing of a room
    try {
      await _ref.read(appDatabaseProvider).setPreference(Preference.joinRoomAs, username.trim().toLowerCase());
    } on Object {
      // the student can still join on Campus365
    }
  }

  /// [user] is signed in: joins if their account was made here and hasn't yet.
  Future<void> signedIn(Campus365User user) async {
    final roomId = _roomId;
    if (roomId.isEmpty) return;
    try {
      final db = _ref.read(appDatabaseProvider);
      if (await db.preference(Preference.joinRoomAs) != user.username.trim().toLowerCase()) return;
      final held = await _ref.read(sessionProvider.notifier).currentToken();
      final now = _ref.read(sessionProvider).value;
      if (held == null || now is! SignedIn || now.user?.uid != user.uid) return;
      try {
        await _ref.read(campus365ApiProvider).joinStudyRoom(held.token, roomId);
      } on Campus365RequestError catch (e) {
        if (e.status != 409) rethrow; // 409: a member already
      }
      await db.clearPreference(Preference.joinRoomAs);
    } on Object {
      // next time
    }
  }
}

final studyRoomProvider = Provider<StudyRoom>(StudyRoom.new);
