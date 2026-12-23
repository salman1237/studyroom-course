import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/timer.dart';
import 'app_database.dart';

/// A second exam was started while one is running (one running mock at a time, Data_Model §2).
class ExamAlreadyRunning implements Exception {
  const ExamAlreadyRunning();
}

/// The exam is no longer running (submitted, or wiped at sign-out): nothing was written.
class ExamNotRunning implements Exception {
  const ExamNotRunning();
}

enum ExamStatus { running, submitted, synced }

/// The exams kept on this phone (drift `exam_sessions`, `exam_answers`, `attempt_results`). Private data: [clear] is
/// part of the sign-out wipe. Every write to a running exam checks it is still running, in the same transaction.
class ExamStore {
  ExamStore(this._db);

  final AppDatabase _db;
  final _cleared = StreamController<void>.broadcast(sync: true);

  /// Fires after [clear]: whoever holds an exam in memory drops it.
  Stream<void> get cleared => _cleared.stream;

  /// The phone's running exam, whatever its course.
  Future<StoredExam?> running() =>
      (_db.select(_db.examSessions)..where((e) => e.status.equals(ExamStatus.running.name))).getSingleOrNull();

  Future<StoredExam?> exam(String attemptId) =>
      (_db.select(_db.examSessions)..where((e) => e.attemptId.equals(attemptId))).getSingleOrNull();

  Future<List<StoredAnswer>> answers(String attemptId) =>
      (_db.select(_db.examAnswers)..where((a) => a.attemptId.equals(attemptId))).get();

  Future<StoredResult?> result(String attemptId) =>
      (_db.select(_db.attemptResults)..where((r) => r.attemptId.equals(attemptId))).getSingleOrNull();

  /// Saves a new running exam (its end time and paper) before question 1 is shown. Throws [ExamAlreadyRunning].
  Future<void> create(ExamSessionsCompanion exam) => _db.transaction(() async {
    if (await running() != null) throw const ExamAlreadyRunning();
    await _db.into(_db.examSessions).insert(exam.copyWith(status: Value(ExamStatus.running.name)));
  });

  /// One question's choice and flag, with the elapsed time read at the tap. Throws [ExamNotRunning].
  Future<void> saveAnswer({
    required String attemptId,
    required String questionId,
    required String? choice,
    required bool flagged,
    required DateTime at,
    required Duration seen,
    required BootReading? boot,
  }) => _db.transaction(() async {
    await _touch(attemptId, seen, boot);
    await _db
        .into(_db.examAnswers)
        .insertOnConflictUpdate(
          ExamAnswersCompanion.insert(
            attemptId: attemptId,
            questionId: questionId,
            choice: Value(choice),
            flagged: flagged,
            updatedAt: at,
          ),
        );
  });

  /// The elapsed time (and the boot clock with it) read at a tick. Throws [ExamNotRunning].
  Future<void> saveSeen(String attemptId, Duration seen, BootReading? boot) => _touch(attemptId, seen, boot);

  /// Marks the exam submitted and stores its local result, together; [resultJson] null when the phone couldn't grade
  /// it (course-service will). [payload], the `POST /attempts` body, is queued in the same transaction (null for a demo
  /// exam, which is never sent). Throws [ExamNotRunning] (then nothing is written: an exam is submitted once).
  Future<void> submit({
    required String attemptId,
    required DateTime submittedAt,
    required Duration seen,
    required String? resultJson,
    String? payload,
  }) => _db.transaction(() async {
    final changed =
        await (_db.update(
          _db.examSessions,
        )..where((e) => e.attemptId.equals(attemptId) & e.status.equals(ExamStatus.running.name))).write(
          ExamSessionsCompanion(
            status: Value(ExamStatus.submitted.name),
            submittedAt: Value(submittedAt),
            seenMs: Value(seen.inMilliseconds),
          ),
        );
    if (changed != 1) throw const ExamNotRunning();
    if (payload != null) {
      await _db
          .into(_db.syncQueue)
          .insert(
            SyncQueueCompanion.insert(
              kind: 'attempt',
              attemptId: attemptId,
              payload: payload,
              tries: 0,
              nextTryAt: submittedAt,
            ),
          );
    }
    if (resultJson == null) return;
    await _db
        .into(_db.attemptResults)
        .insert(AttemptResultsCompanion.insert(attemptId: attemptId, resultJson: resultJson, source: 'local'));
  });

  /// Every submitted mock in [courseId] started in a demo session or not ([demo]), oldest first, with its result
  /// (null while it has none: handed in ungraded and not yet graded by course-service).
  Future<List<(StoredExam, StoredResult?)>> submittedMocks(String courseId, {required bool demo}) async {
    final rows =
        await (_db.select(_db.examSessions).join([
                leftOuterJoin(_db.attemptResults, _db.attemptResults.attemptId.equalsExp(_db.examSessions.attemptId)),
              ])
              ..where(
                _db.examSessions.courseId.equals(courseId) &
                    _db.examSessions.mode.equals('mock') &
                    _db.examSessions.demo.equals(demo) &
                    _db.examSessions.status.isIn([ExamStatus.submitted.name, ExamStatus.synced.name]),
              )
              ..orderBy([OrderingTerm.asc(_db.examSessions.submittedAt), OrderingTerm.asc(_db.examSessions.attemptId)]))
            .get();
    return [for (final r in rows) (r.readTable(_db.examSessions), r.readTableOrNull(_db.attemptResults))];
  }

  /// No wait is longer than this; a try planned further ahead means the wall clock was set back since.
  static const longestWait = Duration(hours: 6);

  /// Queued attempts due at [now], oldest first, with their exam. One planned more than [longestWait] ahead is due
  /// too: the clock went back (it would otherwise wait until the clock caught up, maybe days).
  Future<List<(QueuedAttempt, StoredExam)>> due(DateTime now) async {
    final rows =
        await (_db.select(_db.syncQueue).join([
                innerJoin(_db.examSessions, _db.examSessions.attemptId.equalsExp(_db.syncQueue.attemptId)),
              ])
              ..where(
                _db.syncQueue.nextTryAt.isSmallerOrEqualValue(now) |
                    _db.syncQueue.nextTryAt.isBiggerThanValue(now.add(longestWait + const Duration(minutes: 1))),
              )
              ..orderBy([OrderingTerm.asc(_db.syncQueue.id)]))
            .get();
    return [for (final r in rows) (r.readTable(_db.syncQueue), r.readTable(_db.examSessions))];
  }

  /// [attemptId]'s queued send with its exam as stored now, or null when it is no longer queued.
  Future<(QueuedAttempt, StoredExam)?> queued(String attemptId) async {
    final row = await (_db.select(_db.syncQueue).join([
      innerJoin(_db.examSessions, _db.examSessions.attemptId.equalsExp(_db.syncQueue.attemptId)),
    ])..where(_db.syncQueue.attemptId.equals(attemptId))).getSingleOrNull();
    return row == null ? null : (row.readTable(_db.syncQueue), row.readTable(_db.examSessions));
  }

  /// When [uid]'s next queued attempt is due, or null when none of theirs is queued. Rows no one can send now
  /// (another owner's, a demo's) don't hide it.
  Future<DateTime?> nextDueFor(String uid) async {
    final first = _db.syncQueue.nextTryAt.min();
    final query =
        _db.selectOnly(_db.syncQueue).join([
            innerJoin(
              _db.examSessions,
              _db.examSessions.attemptId.equalsExp(_db.syncQueue.attemptId),
              useColumns: false,
            ),
          ])
          ..addColumns([first])
          ..where(_db.examSessions.ownerUid.equals(uid) & _db.examSessions.demo.equals(false));
    return (await query.getSingle()).read(first);
  }

  /// How many submitted attempts haven't reached course-service yet (sign-out says they would be lost).
  Future<int> queuedCount() async {
    final count = _db.syncQueue.id.count();
    return (await (_db.selectOnly(_db.syncQueue)..addColumns([count])).getSingle()).read(count) ?? 0;
  }

  /// course-service's result for [attemptId] replaces the phone's, the exam is marked synced and leaves the queue,
  /// all together: an attempt is never sent again once its result is stored (NFR-R3). False, and nothing written,
  /// when it is no longer queued (signed out, or another student signed in, while it was being sent).
  Future<bool> storeServerResult(String attemptId, String resultJson) => _db.transaction(() async {
    final still = await (_db.select(_db.syncQueue)..where((q) => q.attemptId.equals(attemptId))).getSingleOrNull();
    if (still == null) return false;
    await _db
        .into(_db.attemptResults)
        .insertOnConflictUpdate(
          AttemptResultsCompanion.insert(attemptId: attemptId, resultJson: resultJson, source: 'server'),
        );
    await (_db.update(
      _db.examSessions,
    )..where((e) => e.attemptId.equals(attemptId))).write(ExamSessionsCompanion(status: Value(ExamStatus.synced.name)));
    await (_db.delete(_db.syncQueue)..where((q) => q.attemptId.equals(attemptId))).go();
    return true;
  });

  /// A send that failed: try again at [next]. [code] is an error code, never a body (Rule B2).
  Future<void> retryLater(String attemptId, {required int tries, required DateTime next, required String code}) =>
      (_db.update(_db.syncQueue)..where((q) => q.attemptId.equals(attemptId))).write(
        SyncQueueCompanion(tries: Value(tries), nextTryAt: Value(next), lastErrorCode: Value(code)),
      );

  /// A sign-in by [uid] (D-037): every exam of another student, or of no known student, leaves the phone (with its
  /// answers, result and queued send). Demo exams stay: they are never sent.
  Future<void> keepOnlyOwner(String uid) async {
    await (_db.delete(
      _db.examSessions,
    )..where((e) => e.demo.equals(false) & (e.ownerUid.isNull() | e.ownerUid.equals(uid).not()))).go();
    _cleared.add(null);
  }

  /// A launch check that reached Campus365 with the stored token: exams started before the uid was known are this
  /// student's (no one else signed in since: a sign-in by someone else removes them).
  Future<void> claimUnowned(String uid) => (_db.update(
    _db.examSessions,
  )..where((e) => e.demo.equals(false) & e.ownerUid.isNull())).write(ExamSessionsCompanion(ownerUid: Value(uid)));

  /// Sign-out (Rule B6): every exam, answer and result on the phone.
  Future<void> clear() async {
    await _db.transaction(() async {
      await _db.delete(_db.syncQueue).go();
      await _db.delete(_db.attemptResults).go();
      await _db.delete(_db.examAnswers).go();
      await _db.delete(_db.examSessions).go();
    });
    _cleared.add(null);
  }

  /// Closes [cleared].
  void dispose() => _cleared.close();

  Future<void> _touch(String attemptId, Duration seen, BootReading? boot) async {
    final changed =
        await (_db.update(
          _db.examSessions,
        )..where((e) => e.attemptId.equals(attemptId) & e.status.equals(ExamStatus.running.name))).write(
          ExamSessionsCompanion(
            seenMs: Value(seen.inMilliseconds),
            bootCount: Value(boot?.boot),
            bootMs: Value(boot?.elapsed.inMilliseconds),
          ),
        );
    if (changed != 1) throw const ExamNotRunning();
  }
}

final examStoreProvider = Provider<ExamStore>((ref) {
  final store = ExamStore(ref.watch(appDatabaseProvider));
  ref.onDispose(store.dispose);
  return store;
});
