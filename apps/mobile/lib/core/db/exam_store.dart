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
  /// it (course-service will). Throws [ExamNotRunning] (then nothing is written: an exam is submitted once).
  Future<void> submit({
    required String attemptId,
    required DateTime submittedAt,
    required Duration seen,
    required String? resultJson,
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
    if (resultJson == null) return;
    await _db
        .into(_db.attemptResults)
        .insert(AttemptResultsCompanion.insert(attemptId: attemptId, resultJson: resultJson, source: 'local'));
  });

  /// Sign-out (Rule B6): every exam, answer and result on the phone.
  Future<void> clear() async {
    await _db.transaction(() async {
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
