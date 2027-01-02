import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/course_api.dart';
import '../../../core/auth/token_store.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/exam_store.dart';
import '../../exam/domain/exam_paper.dart';
import '../../papers/data/catalog.dart' show Bundle, CatalogShapeError;
import '../domain/past_attempt.dart';
import 'attempt_sync.dart';

/// Keeps the phone's history as course-service has it (F132):
///
/// - mocks and drills that aren't here, taken on another phone or wiped at sign-out, are brought back: each is read with its
///   answers (`GET /attempts/{id}`) and the paper of its own release, and stored as synced. Once stored they are like any
///   other: results, reviews, mistakes, the streak and progress count them;
/// - one that is here on an older release of its paper (its answer key was corrected, and another phone of the student's
///   took the news first, as it is given once per account) is re-read and replaced, with the notice a correction gives.
///
/// Of the newest [HistorySync.looked] attempts, at most [HistorySync.mocks] mocks and [HistorySync.drills] drills, as each
/// keeps its paper on the phone. A paper comes from the phone when it has that release, and stays as a download when it had
/// none, so its mistakes can be practised. One waiting to be sent is never touched, and running it again does nothing.
///
/// Only with the signed-in student's token, read with the uid as in [AttemptSync]: a sign-out or someone else's sign-in stops
/// it, and one stored at that very moment is removed again. Offline or 401: the rest waits for the next launch or sign-in.
/// Never throws. A paper the app can't read, or served without its answers, is left out.
class HistorySync {
  HistorySync({
    required this._store,
    required this._db,
    required this._api,
    required this._tokens,
    required this._uids,
    required this._now,
    required this._onChanged,
  });

  final ExamStore _store;
  final AppDatabase _db;
  final CourseApi _api;
  final TokenStore _tokens;
  final TokenStore _uids;
  final DateTime Function() _now;
  final void Function() _onChanged;

  static const looked = 1000;
  static const mocks = 100;
  static const drills = 200;
  static const _page = 100;

  Future<void>? _running;
  bool _again = false;
  int _holds = 0;

  /// One run at a time; a run asked for during another (someone else signed in) runs once more after it.
  Future<void> run() {
    if (_running case final running?) {
      _again = true;
      return running;
    }
    if (_holds > 0) return Future.value(); // the next trigger
    return _running = _drain().whenComplete(() => _running = null);
  }

  /// Runs [work] with no history read back (the student is deleting their data): waits for what is on its way to stop.
  Future<T> hold<T>(Future<T> Function() work) async {
    _holds++;
    try {
      await _running;
      return await work();
    } finally {
      _holds--;
    }
  }

  Future<void> _drain() async {
    do {
      _again = false;
      await _pass();
    } while (_again && _holds == 0);
  }

  Future<void> _pass() async {
    var stored = 0;
    var told = 0;
    void tell() {
      if (stored == told) return;
      told = stored;
      _tell();
    }

    try {
      final who = await readSignedIn(_tokens, _uids);
      if (who == null) return;
      final wanted = await _wanted(who.token);
      for (final MapEntry(key: (noteCode, release), value: attempts) in _byPaper(wanted).entries) {
        Bundle? paper; // read once for all its attempts
        for (final attempt in attempts) {
          if (_holds > 0 || await readSignedIn(_tokens, _uids) != who) return;
          try {
            paper ??= await _paper(noteCode, release, who.token);
            if (paper == null) break;
            if (!await _take(attempt, who, paper)) continue;
          } on CourseApiUnauthorized {
            return;
          } on CourseApiUnavailable {
            return;
          } on CourseApiException {
            continue; // this one can't be had; the others may
          } on FormatException {
            continue;
          } on CatalogShapeError {
            break;
          } on ExamPaperError {
            break;
          }
          if (++stored == 10) tell(); // the newest show at once; the rest together, as each telling counts all again
        }
      }
    } on Object {
      // offline, refused or unreadable: the next launch or sign-in goes on
    } finally {
      tell();
    }
  }

  void _tell() {
    _store.restored();
    _onChanged();
  }

  /// The attempts to take, newest first: not on the phone, or on an older release of their paper.
  Future<List<PastAttempt>> _wanted(String token) async {
    final here = await _store.releases();
    final wanted = <PastAttempt>[];
    var (mocksLeft, drillsLeft) = (mocks, drills);
    for (var page = 1; (page - 1) * _page < looked; page++) {
      final (:items, :total) = await _api.attempts(page: page, perPage: _page, token: token);
      for (final a in items) {
        final drill = a.mode == 'drill';
        if (drill ? drillsLeft == 0 : mocksLeft == 0) continue;
        drill ? drillsLeft-- : mocksLeft--;
        final id = a.id.toLowerCase();
        final release = here[id];
        if (here.containsKey(id) && (release == null || release == a.release)) continue;
        wanted.add(a);
      }
      if (items.isEmpty || page * _page >= total || (mocksLeft == 0 && drillsLeft == 0)) break;
    }
    return wanted;
  }

  static Map<(String, String), List<PastAttempt>> _byPaper(List<PastAttempt> attempts) {
    final out = <(String, String), List<PastAttempt>>{};
    for (final a in attempts) {
      out.putIfAbsent((a.noteCode, a.release), () => []).add(a);
    }
    return out;
  }

  /// The paper of [noteCode] at [release], the phone's when it has it; null when its answers are withheld (F050). Throws for
  /// one the screens can't open.
  Future<Bundle?> _paper(String noteCode, String release, String token) async {
    final stored = await _db.bundle(noteCode);
    if (stored != null && stored.release == release) {
      try {
        return _readable(Bundle.parse(noteCode, stored.json));
      } on Exception {
        // a damaged copy: course-service's is used
      }
    }
    final response = await _api.bundle(noteCode, release: release, token: token);
    if (response is! BundleBody || response.bundle.release != release) return null;
    final paper = _readable(response.bundle);
    if (paper != null && stored == null) {
      // practice fetches the current release by itself when this is an older one
      await _db.saveBundle(noteCode: noteCode, release: release, etag: response.etag, json: paper.json, at: _now());
    }
    return paper;
  }

  static Bundle? _readable(Bundle bundle) => ExamPaper.parse(bundle.json).answersWithheld ? null : bundle;

  Future<bool> _take(PastAttempt past, ({String token, String uid}) who, Bundle paper) async {
    final text = await _api.attempt(past.id, token: who.token);
    final Object? json = jsonDecode(text);
    checkServerResult(json);
    final answers = answersOf(json, past);
    final there = await _store.exam(past.id);
    if (there != null) return _refresh(there, past, who.uid, paper, text, json);
    final drill = past.mode == 'drill';
    final minutes = paper.decode()['duration_min'];
    if (minutes is! int) return false;
    final restored = await _store.restore(
      ExamSessionsCompanion.insert(
        attemptId: past.id,
        courseId: past.courseId,
        noteCode: past.noteCode,
        release: past.release,
        mode: past.mode,
        demo: false,
        ownerUid: Value(who.uid),
        startedAt: past.startedAt,
        endAt: drill ? past.startedAt : past.startedAt.add(Duration(minutes: minutes)),
        seenMs: past.seconds * 1000,
        submittedAt: Value(past.submittedAt),
        status: ExamStatus.synced.name,
        bundle: paper.json,
      ),
      [
        for (final a in answers)
          // as the phone keeps them: a mock's blank question has no row, a drill's skipped one has
          if (drill || a.choice != null || a.flagged)
            ExamAnswersCompanion.insert(
              attemptId: past.id,
              questionId: a.questionId,
              choice: Value(a.choice),
              flagged: a.flagged,
              updatedAt: past.submittedAt,
            ),
      ],
      text,
    );
    if (restored && await readSignedIn(_tokens, _uids) != who) {
      await _store.remove(past.id);
      return false;
    }
    return restored;
  }

  /// [there] was graded on another release than [past]: course-service's result and paper replace it.
  Future<bool> _refresh(StoredExam there, PastAttempt past, String uid, Bundle paper, String text, Object? json) async {
    String? mark(Object? result) => result is Map && result['mark'] is String ? result['mark'] as String : null;
    final before = await _store.result(past.id);
    return _store.applyCorrection(
      attemptId: there.attemptId,
      uid: uid,
      noteCode: past.noteCode,
      release: past.release,
      bundleJson: paper.json,
      resultJson: text,
      at: _now(),
      oldMark: before == null ? null : mark(jsonDecode(before.resultJson)),
      newMark: mark(json),
    );
  }
}

final historySyncProvider = Provider<HistorySync>(
  (ref) => HistorySync(
    store: ref.watch(examStoreProvider),
    db: ref.watch(appDatabaseProvider),
    api: ref.watch(courseApiProvider),
    tokens: ref.watch(tokenStoreProvider),
    uids: ref.watch(uidStoreProvider),
    now: ref.watch(syncClockProvider),
    onChanged: () => ref.read(syncRevisionProvider.notifier).bump(),
  ),
);
