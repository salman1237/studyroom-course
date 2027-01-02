import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/course_api.dart';
import '../api/course_call.dart';
import '../db/app_database.dart';
import 'session.dart';

/// Keeps a signed-in student's choices with their account on course-service (F134, D-105), so they come back at the next
/// sign-in, here or on another phone: the target, saved papers, language, light or dark, sheet colour, reminders.
///
/// Only what this student changed while signed in is ever sent, name by name: what is on a shared phone from someone before
/// is never taken for theirs. Which names those are is kept on the phone until course-service has them, so a change made
/// offline survives the app closing and an expired session.
///
/// - At a sign-in the account's choices replace the phone's, and one at its default there is put back to it here; a change
///   of the same student that was still waiting wins. An account that never saved any leaves the phone as it is.
/// - When they can't be read at the sign-in, they are read at the next launch or return: a name changed meanwhile wins,
///   and saved papers are put together, so none is lost.
/// - A change is sent a moment later, one request at a time; offline, when the app comes back or opens. A sign-out sends what
///   is left first.
///
/// Best effort: nothing waits long for it, and a failure is never shown.
class AccountPreferences {
  AccountPreferences(this._ref) {
    _changes = _db.preferencesChanged.listen(_changed);
  }

  static const kept = [
    Preference.targetCourseId,
    Preference.savedPapers,
    Preference.language,
    Preference.theme,
    Preference.sheetColor,
    Preference.reminderFrequency,
    Preference.reminderTime,
  ];

  /// The longest a sign-in or sign-out waits for course-service.
  static const patience = Duration(seconds: 4);
  static const _pause = Duration(seconds: 1);

  final Ref _ref;
  late final StreamSubscription<Preference> _changes;
  Timer? _timer;

  /// Whose choices these are and what is still to send; null while nobody is signed in.
  _Record? _record;

  /// Changes waiting from before this sign-in, by the same student: name → value (null: the default).
  Map<Preference, String?> _waiting = const {};

  /// Goes up with every sign-in and sign-out: what was begun before it changes nothing after.
  int _round = 0;

  /// How often each name changed, so one changed again while it is on its way is sent again.
  final _times = <String, int>{};

  /// Requests go one after the other: an older one can't land last.
  Future<void> _last = Future.value();

  AppDatabase get _db => _ref.read(appDatabaseProvider);
  CourseApi get _api => _ref.read(courseApiProvider);

  void dispose() {
    _timer?.cancel();
    _changes.cancel();
  }

  /// [uid] is signing in, and the phone is about to drop the last student's target and saved papers: keeps what this same
  /// student changed and couldn't send (their session had expired).
  Future<void> signingIn(String uid) async {
    _end();
    _waiting = const {};
    try {
      final before = _Record.parse(await _db.preference(Preference.choicesKept));
      if (before?.who != _mark(uid)) return;
      _waiting = {
        for (final key in kept)
          if (before!.changed.contains(key.name)) key: await _db.preference(key),
      };
    } on Object {
      // nothing known to wait
    }
  }

  /// Their sign-in is through, with [token]; the app shows after this.
  Future<void> signedIn(String uid, String token) async {
    final round = _round;
    try {
      await _begin(uid, token, round).timeout(patience);
    } on Object {
      // [start] goes on
    }
  }

  Future<void> _begin(String uid, String token, int round) async {
    final record = _Record(_mark(uid), changed: {for (final key in _waiting.keys) key.name});
    _record = record;
    await _db.restorePreferences(_waiting);
    await _keep(record);
    final theirs = await _api.preferences(token: token);
    await _meet(record, theirs, round);
  }

  /// Signed in at a launch, or the app came back: reads what a sign-in couldn't, sends what still waits.
  Future<void> start() async {
    final round = _round;
    try {
      final session = _ref.read(sessionProvider).value;
      if (session is! SignedIn) return;
      var record = _record;
      if (record == null) {
        final uid = session.user?.uid;
        if (uid == null) return; // opened offline: whose they are isn't known yet
        final stored = _Record.parse(await _db.preference(Preference.choicesKept));
        if (round != _round || _record != null) return;
        // None: signed in since before the app kept choices. What sign-out wipes is surely theirs; the rest may be not.
        record = stored?.who == _mark(uid)
            ? stored!
            : _Record(
                _mark(uid),
                changed: {
                  for (final key in const [Preference.targetCourseId, Preference.savedPapers])
                    if (await _db.preference(key) != null) key.name,
                },
              );
        if (round != _round) return;
        _record = record;
        await _keep(record);
      }
      if (!record.met) {
        final theirs = await _call((token) => _api.preferences(token: token), round);
        await _meet(record, theirs, round);
      }
      await _send();
    } on Object {
      // next time
    }
  }

  /// Sends what is left before the phone is cleared, and forgets whose it was.
  Future<void> signingOut() async {
    try {
      await _send().timeout(patience);
    } on Object {
      // the last change is lost; the ones before are with the account
    }
    await forget();
  }

  /// Nothing more is sent for this student: their account is being deleted.
  Future<void> forget() async {
    _end();
    try {
      await _db.clearPreference(Preference.choicesKept).timeout(patience);
    } on Object {
      // another student's sign-in starts over anyway: it isn't theirs
    }
  }

  void _end() {
    _timer?.cancel();
    _record = null;
    _round++;
  }

  /// The account's choices ([theirs]) and the phone's become one.
  Future<void> _meet(_Record record, AccountChoices theirs, int round) async {
    bool over() => round != _round || !identical(_record, record);
    if (over()) return;
    final take = <Preference, String?>{};
    for (final key in kept) {
      final value = theirs.choices[key.name];
      if (!record.changed.contains(key.name)) {
        if (value != null || theirs.saved) take[key] = value;
      } else if (key == Preference.savedPapers && value != null) {
        take[key] = _together(value, await _db.preference(key));
      }
    }
    if (over()) return;
    await _db.restorePreferences(take);
    if (over()) return;
    record.met = true;
    await _keep(record);
    if (record.changed.isNotEmpty) _later();
  }

  static String _together(String theirs, String? here) {
    List<Object?> list(String? text) => text == null ? const [] : jsonDecode(text) as List;
    try {
      return jsonEncode({...list(theirs), ...list(here)}.toList());
    } on Object {
      return here ?? theirs;
    }
  }

  void _changed(Preference key) {
    final record = _record;
    if (record == null || !kept.contains(key) || _ref.read(sessionProvider).value is! SignedIn) return;
    record.changed.add(key.name);
    _times[key.name] = (_times[key.name] ?? 0) + 1;
    unawaited(_keep(record).then((_) {}, onError: (Object _) {}));
    if (record.met) _later();
  }

  Future<void> _keep(_Record record) => _db.setPreference(Preference.choicesKept, record.text);

  void _later() {
    _timer?.cancel();
    _timer = Timer(_pause, () => unawaited(_send().then((_) {}, onError: (Object _) {})));
  }

  Future<void> _send() {
    _timer?.cancel();
    final sent = _last.then((_) => _sendNow());
    _last = sent.then((_) {}, onError: (Object _) {});
    return sent;
  }

  Future<void> _sendNow() async {
    final round = _round;
    final record = _record;
    while (record != null && record.met && record.changed.isNotEmpty && round == _round) {
      final names = {...record.changed};
      final times = {for (final name in names) name: _times[name]};
      final values = {
        for (final key in kept)
          if (names.contains(key.name)) key.name: await _db.preference(key),
      };
      await _call((token) => _api.changePreferences(values, token: token), round);
      if (round != _round) return;
      record.changed.removeWhere((name) => names.contains(name) && times[name] == _times[name]);
      await _keep(record);
    }
  }

  Future<T> _call<T>(Future<T> Function(String token) call, int round) =>
      courseCall(_ref.read(sessionProvider.notifier), 'preferences', call, still: () => round == _round);

  /// A short one-way mark (FNV-1a, 32 bits) of a uid, which is never kept in the plain preferences (Rule B3).
  static String _mark(String uid) {
    var hash = 0x811c9dc5;
    for (final byte in utf8.encode('choices $uid')) {
      hash = ((hash ^ byte) * 0x01000193) & 0xffffffff;
    }
    return hash.toRadixString(16);
  }
}

/// What [Preference.choicesKept] holds.
class _Record {
  _Record(this.who, {required this.changed, this.met = false});

  static _Record? parse(String? text) {
    try {
      return switch (jsonDecode(text ?? 'null')) {
        {'who': final String who, 'met': final bool met, 'changed': final List<Object?> changed} => _Record(
          who,
          met: met,
          changed: {...changed.whereType<String>()},
        ),
        _ => null,
      };
    } on FormatException {
      return null;
    }
  }

  /// A mark of the student.
  final String who;

  /// The account's choices were read since they signed in: changes may be sent.
  bool met;

  /// The names this student changed that course-service doesn't have yet.
  final Set<String> changed;

  String get text => jsonEncode({'who': who, 'met': met, 'changed': changed.toList()..sort()});
}

final accountPreferencesProvider = Provider<AccountPreferences>((ref) {
  final kept = AccountPreferences(ref);
  ref.onDispose(kept.dispose);
  return kept;
});
