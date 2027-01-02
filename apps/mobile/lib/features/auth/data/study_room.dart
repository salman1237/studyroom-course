import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/campus365_api.dart';
import '../../../core/auth/session.dart';
import '../../../core/config/app_config.dart';
import '../../../core/db/app_database.dart';

/// The Admission Aid StudyRoom on Campus365 (F128, F132): whoever signs in to this app joins it, as the sign-in and
/// sign-up pages say. In the background: nothing is shown and nothing waits for it. Once per account on this phone, so a
/// student who leaves the room there isn't put back at every launch; a join that fails is tried again at the next
/// launch or sign-in.
class StudyRoom {
  const StudyRoom(this._ref);

  final Ref _ref;

  /// [user] is signed in.
  Future<void> signedIn(Campus365User user) async {
    final room = _ref.read(appConfigProvider).studyRoomId;
    if (room.isEmpty) return; // the pages say nothing of a room
    try {
      final db = _ref.read(appDatabaseProvider);
      final me = _mark('$room ${user.uid}'); // another room is joined too
      if (_joined(await db.preference(Preference.joinedRoom)).contains(me)) return;
      final held = await _ref.read(sessionProvider.notifier).currentToken();
      final now = _ref.read(sessionProvider).value;
      if (held == null || now is! SignedIn || now.user?.uid != user.uid) return;
      try {
        await _ref.read(campus365ApiProvider).joinStudyRoom(held.token, room);
      } on Campus365RequestError catch (e) {
        if (e.status != 409) rethrow; // 409: a member already
      }
      final all = [..._joined(await db.preference(Preference.joinedRoom)), me];
      await db.setPreference(
        Preference.joinedRoom,
        jsonEncode(all.skip(all.length > 20 ? all.length - 20 : 0).toList()),
      );
    } on Object {
      // next time
    }
  }

  static List<String> _joined(String? stored) {
    try {
      return [for (final m in jsonDecode(stored ?? '[]') as List) m as String];
    } on Object {
      return const [];
    }
  }

  /// A short one-way mark (FNV-1a, 32 bits): which accounts joined is remembered without naming them (Rule B3).
  static String _mark(String text) {
    var hash = 0x811c9dc5;
    for (final byte in utf8.encode(text)) {
      hash = ((hash ^ byte) * 0x01000193) & 0xffffffff;
    }
    return hash.toRadixString(16);
  }
}

final studyRoomProvider = Provider<StudyRoom>(StudyRoom.new);
