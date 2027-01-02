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
    final ways = [
      for (final way in _ref.read(appConfigProvider).studyRoomId.split(','))
        if (way.trim().isNotEmpty) way.trim(),
    ];
    if (ways.isEmpty) return; // the pages say nothing of a room
    try {
      final db = _ref.read(appDatabaseProvider);
      // One mark for each way in: a way added later is the same room, and who left it isn't put back. Another room is joined
      final me = [for (final way in ways) _mark('$way ${user.uid}')];
      if (_joined(await db.preference(Preference.joinedRoom)).any(me.contains)) return;
      final held = await _ref.read(sessionProvider.notifier).currentToken();
      final now = _ref.read(sessionProvider).value;
      if (held == null || now is! SignedIn || now.user?.uid != user.uid) return;
      if (!await _join(held.token, ways)) return;
      final all = [..._joined(await db.preference(Preference.joinedRoom)), ...me];
      await db.setPreference(
        Preference.joinedRoom,
        jsonEncode(all.skip(all.length > 40 ? all.length - 40 : 0).toList()),
      );
    } on Object {
      // next time
    }
  }

  /// Joins by the first of [ways] that works: the room's invite code and its id, one after the other (F136), so a reset
  /// invite doesn't keep everyone out. False: none did. Throws when Campus365 can't be reached or the sign-in is over.
  Future<bool> _join(String token, List<String> ways) async {
    for (final way in ways) {
      try {
        await _ref.read(campus365ApiProvider).joinStudyRoom(token, way);
        return true;
      } on Campus365RequestError catch (e) {
        if (e.status == 409) return true; // a member already
      } on Campus365Unauthorized catch (e) {
        if (e.status != 403) rethrow; // the token, not this way in
      }
    }
    return false;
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
