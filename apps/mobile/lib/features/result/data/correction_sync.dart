import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/course_api.dart';
import '../../../core/auth/token_store.dart';
import '../../../core/db/exam_store.dart';
import '../../exam/domain/exam_paper.dart';
import '../domain/correction.dart';
import 'attempt_sync.dart';

/// Brings re-graded attempts onto the phone (F052, D-047). course-service re-grades a stored attempt when a corrected
/// release of its paper is imported, and lists it under `GET /me/corrections` until the app marks it seen:
///
/// - For each attempt listed (its corrections oldest first) the attempt is read back (`GET /attempts/{id}`) and the
///   bundle of the release it is now graded on fetched (`?release=`, current or not). The result and the paper
///   replace the phone's in one transaction
///   ([ExamStore.applyCorrection]); a mock whose mark changed gets a Course home notice. Then each of its corrections
///   is marked seen.
/// - An attempt that isn't on this phone (wiped at sign-out, or taken on another phone) has nothing to update: its
///   corrections are marked seen. One still queued, a demo's or another student's is left for later.
/// - Only the signed-in student's token is used, read with the uid as in [AttemptSync]; a sign-in by someone else
///   during a run stops it. Offline or 401: nothing more until the next trigger. Never throws.
/// - One run at a time; a run asked for during another runs once more after it.
class CorrectionSync {
  CorrectionSync({
    required this._store,
    required this._api,
    required this._tokens,
    required this._uids,
    required this._now,
    required this._onChanged,
  });

  final ExamStore _store;
  final CourseApi _api;
  final TokenStore _tokens;
  final TokenStore _uids;
  final DateTime Function() _now;
  final void Function() _onChanged;

  Future<void>? _running;
  bool _again = false;
  bool _disposed = false;

  Future<void> run() {
    if (_disposed) return Future.value();
    if (_running case final running?) {
      _again = true;
      return running;
    }
    final running = _drain().whenComplete(() => _running = null);
    _running = running;
    return running;
  }

  void dispose() => _disposed = true;

  Future<void> _drain() async {
    do {
      _again = false;
      try {
        await _pass();
      } on Object {
        // offline, refused or unreadable: the next trigger tries again
      }
    } while (_again && !_disposed);
  }

  Future<void> _pass() async {
    final who = await readSignedIn(_tokens, _uids);
    if (who == null) return;
    final List<Correction> items;
    try {
      items = await _api.corrections(token: who.token);
    } on CourseApiException {
      return;
    }
    final byAttempt = <String, List<Correction>>{};
    for (final c in items.reversed) {
      byAttempt.putIfAbsent(c.attemptId, () => []).add(c); // oldest first: the first mark is the one the phone showed
    }
    for (final MapEntry(key: attemptId, value: corrections) in byAttempt.entries) {
      if (_disposed) return;
      final now = await readSignedIn(_tokens, _uids);
      if (now == null || now != who) return; // signed out, or someone else signed in
      try {
        if (!await _apply(attemptId, corrections, who)) continue;
        for (final c in corrections) {
          await _api.correctionSeen(c.id, token: who.token);
        }
      } on CourseApiUnauthorized {
        return;
      } on CourseApiUnavailable {
        return;
      } on CourseApiException {
        continue; // this one waits; the others may still go
      } on FormatException {
        continue;
      } on ExamPaperError {
        continue;
      }
    }
  }

  /// True when the phone now holds what course-service holds (or holds nothing of it to update).
  Future<bool> _apply(String attemptId, List<Correction> corrections, ({String token, String uid}) who) async {
    final exam = await _store.exam(attemptId);
    if (exam == null) return true;
    if (exam.demo || exam.ownerUid != who.uid || exam.status != ExamStatus.synced.name) return false;
    final text = await _api.attempt(attemptId, token: who.token);
    final json = jsonDecode(text);
    checkServerResult(json);
    if (json is! Map || '${json['attempt_id']}'.toLowerCase() != attemptId.toLowerCase()) return false;
    final release = json['release'];
    if (release is! String || json['note_code'] != exam.noteCode) return false;
    // The attempt's own release, current or not: a later release that corrected nothing leaves it where it is.
    final response = await _api.bundle(exam.noteCode, release: release, token: who.token);
    if (response is! BundleBody || response.bundle.release != release) return false;
    final bundle = response.bundle;
    ExamPaper.parse(bundle.json); // a paper the exam screens can't open is not stored (throws ExamPaperError)
    final applied = await _store.applyCorrection(
      attemptId: attemptId,
      uid: who.uid,
      noteCode: exam.noteCode,
      release: release,
      bundleJson: bundle.json,
      resultJson: text,
      at: _now(),
      oldMark: corrections.first.oldMark,
      newMark: corrections.last.newMark,
    );
    if (applied) _onChanged();
    return applied;
  }
}

final correctionSyncProvider = Provider<CorrectionSync>((ref) {
  final sync = CorrectionSync(
    store: ref.watch(examStoreProvider),
    api: ref.watch(courseApiProvider),
    tokens: ref.watch(tokenStoreProvider),
    uids: ref.watch(uidStoreProvider),
    now: ref.watch(syncClockProvider),
    onChanged: () => ref.read(syncRevisionProvider.notifier).bump(),
  );
  ref.onDispose(sync.dispose);
  return sync;
});
