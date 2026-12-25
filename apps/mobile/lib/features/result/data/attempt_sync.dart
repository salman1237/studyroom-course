import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/course_api.dart';
import '../../../core/auth/token_store.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/exam_store.dart';
import '../../../core/telemetry/event_log.dart';
import '../../exam/domain/exam_paper.dart';
import '../domain/attempt_result.dart';

/// Now, for the queue's retry times (a fake in tests).
final syncClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Goes up each time course-service's result for an attempt is stored, or the reason it waits changes, so what shows
/// results reads them again.
class SyncRevision extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final syncRevisionProvider = NotifierProvider<SyncRevision, int>(SyncRevision.new);

/// The wait before retry number [tries] (1, 2, …): 30 s doubling to at most 6 h (NFR-R3: backoff).
Duration retryDelay(int tries) {
  const first = Duration(seconds: 30);
  const longest = Duration(hours: 6);
  if (tries >= 20) return longest;
  final wait = first * pow(2, max(0, tries - 1)).toInt();
  return wait > longest ? longest : wait;
}

/// Sends queued attempts to course-service, each exactly once (FR-5.4, NFR-R3, Architecture §4):
///
/// - The queued body is resent unchanged; course-service keys on `attempt_id`, so a resend after a lost answer gets
///   the stored result (200), never a second attempt. A 409 means it holds a different body under this id: the stored
///   attempt is read back and kept only when it is this one (same paper, release, times and answers).
/// - Its result replaces the phone's, the exam is marked synced and leaves the queue in one transaction, so nothing is
///   sent once its result is stored. A `grade_mismatch` is logged (ids only) and the server's mark stands.
/// - Only the exam's owner sends it (D-037): never a demo exam, never one whose owner isn't the signed-in uid. Before
///   each send the token and uid are read together and the row is read again, and that token is the one sent, so a
///   sign-out or another student's sign-in during a run can't put an attempt in the wrong account.
/// - Offline or a server error: retried with [retryDelay]. 401: nothing more until the student signs in again.
/// - One run at a time; a run asked for during another runs once more after it.
class AttemptSync {
  AttemptSync({
    required this._store,
    required this._api,
    required this._tokens,
    required this._uids,
    required this._now,
    required this._log,
    required this._onChanged,
  });

  final ExamStore _store;
  final CourseApi _api;
  final TokenStore _tokens;
  final TokenStore _uids;
  final DateTime Function() _now;
  final EventLog _log;
  final void Function() _onChanged;

  Future<void>? _running;
  int _holds = 0;
  bool _wanted = false;
  bool _again = false;
  bool _disposed = false;
  Timer? _timer;

  /// Sends what is due now. Never throws: a failure stays queued.
  Future<void> run() {
    if (_disposed) return Future.value();
    if (_holds > 0) {
      _wanted = true; // runs once the hold ends
      return Future.value();
    }
    if (_running case final running?) {
      _again = true;
      return running;
    }
    _timer?.cancel();
    final running = _drain().whenComplete(() => _running = null);
    _running = running;
    return running;
  }

  /// Runs [work] with nothing being sent (F060): waits for a run in progress, and a run asked for meanwhile waits for
  /// [work] to end. So nothing queued reaches course-service between deleting the student's data there and on the phone.
  Future<T> hold<T>(Future<T> Function() work) async {
    _holds++;
    try {
      for (var running = _running; running != null; running = _running) {
        await running;
      }
      return await work();
    } finally {
      _holds--;
      if (_holds == 0 && _wanted) {
        _wanted = false;
        unawaited(run());
      }
    }
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
  }

  Future<void> _drain() async {
    do {
      _again = false;
      try {
        await _pass();
      } on Object {
        // the store can't be read: the next trigger tries again
      }
    } while (_again && !_disposed && _holds == 0);
    if (_again) _wanted = true; // asked for during a hold: after it
    await _schedule();
  }

  Future<void> _pass() async {
    for (final (due, _) in await _store.due(_now())) {
      if (_disposed) return;
      final who = await _signedIn();
      if (who == null) return; // signed out: nothing is sent
      final queued = await _store.queued(due.attemptId); // as stored now, not when the run began
      if (queued == null) continue;
      final (row, exam) = queued;
      if (exam.demo || exam.ownerUid != who.uid) continue; // never sent with someone else's token
      if (!await _send(row, exam, who.token)) return; // signed out on the server: wait for a sign-in
    }
  }

  Future<({String token, String uid})?> _signedIn() => readSignedIn(_tokens, _uids);

  /// False when course-service refused the token (stop until the next sign-in).
  Future<bool> _send(QueuedAttempt row, StoredExam exam, String token) async {
    final ranked = exam.mode == 'ranked';
    String text;
    try {
      if (ranked) {
        // F050: graded only by course-service; a 409 (another hand-in under this id) is a refusal, as below.
        text = await _api.submitRanked(exam.noteCode, row.payload, token: token);
      } else {
        try {
          text = await _api.submitAttempt(row.payload, token: token);
        } on CourseApiConflict {
          text = await _api.attempt(row.attemptId, token: token);
          if (!sameAttempt(text, row.payload)) {
            await _later(row, 'conflict', refused: true);
            return true;
          }
        }
      }
    } on CourseApiUnauthorized {
      // Kept as it was (not a try), with the reason, so the result screen can say a sign-in is needed.
      await _store.retryLater(row.attemptId, tries: row.tries, next: row.nextTryAt, code: 'unauthorized');
      _onChanged();
      return false;
    } on CourseApiUnavailable {
      await _later(row, 'unavailable');
      return true;
    } on CourseApiException catch (e) {
      await _later(row, 'http_${e.status ?? 0}', refused: true);
      return true;
    }
    final Object? json;
    try {
      json = jsonDecode(text);
      checkServerResult(json);
    } on FormatException {
      await _later(row, 'bad_response', refused: true);
      return true;
    }
    if (json is! Map || '${json['attempt_id']}'.toLowerCase() != row.attemptId.toLowerCase()) {
      await _later(row, 'bad_response', refused: true);
      return true;
    }
    String? paper;
    if (ranked) {
      // The release it was graded on: a correction imported meanwhile moves it to the new one (F052).
      paper = releasedPaper(json, noteCode: exam.noteCode, release: '${json['release']}');
      if (paper == null || json['mode'] != 'ranked' || json['on_time'] is! bool) {
        await _later(row, 'bad_response', refused: true); // the same answer comes again: course-service stored it
        return true;
      }
      text = jsonEncode({...json}..remove('bundle')); // the paper is stored with the exam, not with its result
    }
    final release = paper == null ? null : '${json['release']}';
    if (!await _store.storeServerResult(row.attemptId, text, bundleJson: paper, release: release)) return true;
    if (json['grade_matches_client'] == false) {
      _log.event('grade_mismatch', {'attempt_id': row.attemptId, 'note_code': exam.noteCode, 'release': exam.release});
    }
    _onChanged();
    return true;
  }

  /// Retried later; an answer that won't change by itself (4xx, a bad body) waits the longest.
  Future<void> _later(QueuedAttempt row, String code, {bool refused = false}) async {
    final tries = row.tries + 1;
    final wait = refused ? retryDelay(20) : retryDelay(tries);
    await _store.retryLater(row.attemptId, tries: tries, next: _now().add(wait), code: code);
    if (code != row.lastErrorCode) _onChanged(); // what the result screen says changes with the reason
  }

  Future<void> _schedule() async {
    if (_disposed) return;
    final DateTime? next;
    try {
      final uid = await _uids.read();
      if (uid == null) return;
      next = await _store.nextDueFor(uid);
    } on Object {
      return;
    }
    final now = _now();
    // One of theirs already due here was refused with the token (or the clock went back): the next trigger sends it.
    if (next == null || !next.isAfter(now)) return;
    if (next.isAfter(now.add(ExamStore.longestWait + const Duration(minutes: 1)))) return; // the clock went back
    _timer?.cancel();
    _timer = Timer(next.difference(now), () => unawaited(run()));
  }
}

/// The signed-in student's token and uid, read as one: the token is read on both sides of the uid, so a sign-in or
/// sign-out between the reads is seen and they are read again (a few times; then null, and the next trigger tries).
Future<({String token, String uid})?> readSignedIn(TokenStore tokens, TokenStore uids) async {
  try {
    for (var i = 0; i < 3; i++) {
      final token = await tokens.read();
      final uid = await uids.read();
      if (token == null || uid == null) return null;
      if (await tokens.read() == token) return (token: token, uid: uid);
    }
  } on Object {
    // unreadable: as signed out
  }
  return null;
}

/// Throws [FormatException] unless [json] is a result course-service would send: a mock's as the result screen reads
/// it ([AttemptResult]); a drill's or practice's has no mark (accuracy only, API_Design §3), only its counts.
void checkServerResult(Object? json) {
  if (json is Map && (json['mode'] == 'drill' || json['mode'] == 'practice')) {
    final counts = json['counts'];
    if (counts is! Map || ['right', 'wrong', 'blank'].any((k) => counts[k] is! int)) {
      throw const FormatException('result: counts');
    }
    return;
  }
  AttemptResult.fromJson(json);
}

/// The paper a ranked mock's result releases (F050): its `bundle`, as text, when it is [noteCode] at [release] with
/// its answers and the exam screens can read it; otherwise null.
String? releasedPaper(Map<Object?, Object?> result, {required String noteCode, required String release}) {
  final bundle = result['bundle'];
  if (bundle is! Map) return null;
  final text = jsonEncode(bundle);
  try {
    final paper = ExamPaper.parse(text);
    if (paper.answersWithheld || paper.noteCode != noteCode || paper.release != release) return null;
  } on ExamPaperError {
    return null;
  }
  return text;
}

/// Whether course-service's stored attempt [resultText] (GET /attempts/{id}, with its answers) is the one in
/// [payload]: same paper, release, start and hand-in times, and the same choice for every question.
bool sameAttempt(String resultText, String payload) {
  try {
    final stored = jsonDecode(resultText);
    final sent = jsonDecode(payload);
    if (stored is! Map || sent is! Map) return false;
    DateTime? at(Object? v) => v is String ? DateTime.tryParse(v)?.toUtc() : null;
    for (final key in ['note_code', 'release']) {
      if (stored[key] != sent[key]) return false;
    }
    for (final key in ['started_at', 'submitted_at']) {
      final (a, b) = (at(stored[key]), at(sent[key]));
      if (a == null || a != b) return false;
    }
    final answers = stored['answers'];
    final chosen = sent['answers'];
    if (answers is! List || chosen is! Map) return false;
    final seen = <String>{};
    for (final a in answers) {
      if (a is! Map) return false;
      final id = '${a['question_id']}';
      seen.add(id);
      if (a['choice'] != chosen[id]) return false;
    }
    return chosen.keys.every(seen.contains); // nothing chosen that the server doesn't have
  } on FormatException {
    return false;
  }
}

final attemptSyncProvider = Provider<AttemptSync>((ref) {
  final sync = AttemptSync(
    store: ref.watch(examStoreProvider),
    api: ref.watch(courseApiProvider),
    tokens: ref.watch(tokenStoreProvider),
    uids: ref.watch(uidStoreProvider),
    now: ref.watch(syncClockProvider),
    log: ref.watch(eventLogProvider),
    onChanged: () => ref.read(syncRevisionProvider.notifier).bump(),
  );
  ref.onDispose(sync.dispose);
  return sync;
});
