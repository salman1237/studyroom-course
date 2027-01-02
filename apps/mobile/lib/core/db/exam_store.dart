import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/exact.dart';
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

/// `running`: a mock being taken (one at a time). `drilling`: an open drill session (F041), any number, never timed.
/// `submitted`: handed in, waiting for course-service (or a demo attempt). `synced`: the server's result is stored.
enum ExamStatus { running, submitted, synced, drilling }

/// The modes that get a mark: a mock and a ranked mock (F050). Both count in the mark, readiness and coverage.
const scoredModes = ['mock', 'ranked'];

/// The exams kept on this phone (drift `exam_sessions`, `exam_answers`, `attempt_results`, `correction_notices`). Private data: [clear] is
/// part of the sign-out wipe. Every write to a running exam checks it is still running, in the same transaction.
class ExamStore {
  ExamStore(this._db);

  final AppDatabase _db;
  final _cleared = StreamController<void>.broadcast(sync: true);

  /// Fires after [clear]: whoever holds an exam in memory drops it.
  Stream<void> get cleared => _cleared.stream;

  final _answered = StreamController<void>.broadcast(sync: true);

  /// Fires after an answer is saved (a mock or a drill) and after [clear]: the study streak reads again (F059).
  Stream<void> get answered => _answered.stream;

  /// Tells [events]'s listeners, unless the store is already closed: an answer committed just as the store is
  /// disposed is still reported saved (Rule E).
  static void _changed(StreamController<void> events) {
    if (!events.isClosed) events.add(null);
  }

  /// When each question with a choice was last answered, in the demo's exams or the signed-in student's ([demo]),
  /// mocks and drills alike (F059: the streak). A skipped or cleared question has no choice and doesn't count.
  Future<List<DateTime>> answeredAt({required bool demo}) async {
    final query =
        _db.selectOnly(_db.examAnswers).join([
            innerJoin(_db.examSessions, _db.examSessions.attemptId.equalsExp(_db.examAnswers.attemptId)),
          ])
          ..addColumns([_db.examAnswers.updatedAt])
          ..where(_db.examAnswers.choice.isNotNull() & _db.examSessions.demo.equals(demo));
    return [for (final row in await query.get()) row.read(_db.examAnswers.updatedAt)!];
  }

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
  }) => _db
      .transaction(() async {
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
      })
      .then((_) => _changed(_answered));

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

  /// Opens a drill (F041): one `drilling` session per set it draws from, together.
  Future<void> createDrill(List<ExamSessionsCompanion> sessions) => _db.transaction(() async {
    for (final s in sessions) {
      await _db.into(_db.examSessions).insert(s.copyWith(status: Value(ExamStatus.drilling.name)));
    }
  });

  /// One drill answer ([choice] null: skipped), saved before the screen shows how it went. Throws [ExamNotRunning]
  /// when the drill session is no longer open (closed, or wiped at sign-out).
  Future<void> saveDrillAnswer({
    required String attemptId,
    required String questionId,
    required String? choice,
    required DateTime at,
  }) => _db
      .transaction(() async {
        final open = await (_db.select(
          _db.examSessions,
        )..where((e) => e.attemptId.equals(attemptId) & e.status.equals(ExamStatus.drilling.name))).getSingleOrNull();
        if (open == null) throw const ExamNotRunning();
        await _db
            .into(_db.examAnswers)
            .insertOnConflictUpdate(
              ExamAnswersCompanion.insert(
                attemptId: attemptId,
                questionId: questionId,
                choice: Value(choice),
                flagged: false,
                updatedAt: at,
              ),
            );
      })
      .then((_) => _changed(_answered));

  /// Closes the open sessions of one drill ([attemptIds]: one per set) with what was answered, together. Each set's
  /// attempt carries only the time spent on its own questions, so a drill across sets is never counted twice
  /// (course-service sums time taken per attempt): answers are taken in time order from the drill's start, each one's
  /// time is since the answer before it (never negative: a clock moved back adds nothing); a set's attempt is
  /// submitted at its last answer and started that much earlier. With [payload] (null in the demo) each is queued in
  /// the same transaction. A session with no answers is removed. Returns the ids kept.
  Future<List<String>> closeDrill(
    List<String> attemptIds, {
    required String Function(StoredExam exam, List<StoredAnswer> answers)? payload,
  }) => _db.transaction(() async {
    final open = await (_db.select(
      _db.examSessions,
    )..where((e) => e.attemptId.isIn(attemptIds) & e.status.equals(ExamStatus.drilling.name))).get();
    if (open.isEmpty) return const <String>[];
    final given = {for (final exam in open) exam.attemptId: await answers(exam.attemptId)};
    final timeline = [
      for (final MapEntry(key: id, value: list) in given.entries)
        for (final a in list) (id, a.updatedAt),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
    var previous = open.map((e) => e.startedAt).reduce((a, b) => a.isBefore(b) ? a : b);
    final spent = <String, Duration>{};
    final last = <String, DateTime>{};
    for (final (id, at) in timeline) {
      final t = at.isAfter(previous) ? at : previous;
      spent[id] = (spent[id] ?? Duration.zero) + t.difference(previous);
      last[id] = t;
      previous = t;
    }
    final kept = <String>[];
    for (final exam in open) {
      final submittedAt = last[exam.attemptId];
      if (submittedAt == null) {
        await (_db.delete(_db.examSessions)..where((e) => e.attemptId.equals(exam.attemptId))).go();
        continue;
      }
      final startedAt = submittedAt.subtract(spent[exam.attemptId]!);
      await (_db.update(_db.examSessions)..where((e) => e.attemptId.equals(exam.attemptId))).write(
        ExamSessionsCompanion(
          status: Value(ExamStatus.submitted.name),
          startedAt: Value(startedAt),
          submittedAt: Value(submittedAt),
        ),
      );
      if (payload != null) {
        final closed = exam.copyWith(startedAt: startedAt, submittedAt: Value(submittedAt));
        await _db
            .into(_db.syncQueue)
            .insert(
              SyncQueueCompanion.insert(
                kind: 'attempt',
                attemptId: exam.attemptId,
                payload: payload(closed, given[exam.attemptId]!),
                tries: 0,
                nextTryAt: submittedAt,
              ),
            );
      }
      kept.add(exam.attemptId);
    }
    return kept;
  });

  /// Every drill session still open (left by a closed app), whatever its course.
  Future<List<StoredExam>> openDrills() =>
      (_db.select(_db.examSessions)..where((e) => e.status.equals(ExamStatus.drilling.name))).get();

  /// Every submitted drill session in [courseId] ([demo] or not), oldest first.
  Future<List<StoredExam>> submittedDrills(String courseId, {required bool demo}) =>
      (_db.select(_db.examSessions)
            ..where(
              (e) =>
                  e.courseId.equals(courseId) &
                  e.mode.equals('drill') &
                  e.demo.equals(demo) &
                  e.status.isIn([ExamStatus.submitted.name, ExamStatus.synced.name]),
            )
            ..orderBy([(e) => OrderingTerm.asc(e.submittedAt), (e) => OrderingTerm.asc(e.attemptId)]))
          .get();

  /// Every submitted mock (and ranked mock) in [courseId] started in a demo session or not ([demo]), oldest first, with
  /// its result
  /// (null while it has none: handed in ungraded and not yet graded by course-service).
  Future<List<(StoredExam, StoredResult?)>> submittedMocks(String courseId, {required bool demo}) async {
    final rows =
        await (_db.select(_db.examSessions).join([
                leftOuterJoin(_db.attemptResults, _db.attemptResults.attemptId.equalsExp(_db.examSessions.attemptId)),
              ])
              ..where(
                _db.examSessions.courseId.equals(courseId) &
                    _db.examSessions.mode.isIn(scoredModes) &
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
  Future<int> queuedCount({List<String> modes = scoredModes}) async {
    final count = _db.syncQueue.id.count();
    final query =
        _db.selectOnly(_db.syncQueue).join([
            innerJoin(
              _db.examSessions,
              _db.examSessions.attemptId.equalsExp(_db.syncQueue.attemptId),
              useColumns: false,
            ),
          ])
          ..addColumns([count])
          ..where(_db.examSessions.mode.isIn(modes));
    return (await query.getSingle()).read(count) ?? 0;
  }

  /// Brings back an attempt course-service holds (F132): taken on another phone, or wiped here at sign-out. Stored as one
  /// it has answered: synced, with [exam]'s paper, [answers] and its result. False, and nothing written, when it is on the
  /// phone already.
  Future<bool> restore(ExamSessionsCompanion exam, List<ExamAnswersCompanion> answers, String resultJson) =>
      _db.transaction(() async {
        final id = exam.attemptId.value;
        if (await this.exam(id) != null) return false;
        await _db.into(_db.examSessions).insert(exam.copyWith(status: Value(ExamStatus.synced.name)));
        await _db.batch((b) => b.insertAll(_db.examAnswers, answers));
        await _db
            .into(_db.attemptResults)
            .insert(AttemptResultsCompanion.insert(attemptId: id, resultJson: resultJson, source: 'server'));
        return true;
      });

  /// Every exam on this phone: its id in lower case → the release of its paper when course-service graded it, else null.
  Future<Map<String, String?>> releases() async {
    final e = _db.examSessions;
    final query = _db.selectOnly(e)..addColumns([e.attemptId, e.release, e.status]);
    return {
      for (final row in await query.get())
        row.read(e.attemptId)!.toLowerCase(): row.read(e.status) == ExamStatus.synced.name ? row.read(e.release) : null,
    };
  }

  /// Removes one exam with its answers and result: brought back just as its student signed out.
  Future<void> remove(String attemptId) =>
      (_db.delete(_db.examSessions)..where((e) => e.attemptId.equals(attemptId))).go();

  /// Attempts came back: the study streak reads again.
  void restored() => _changed(_answered);

  /// Keeps a finished question-bank practice until course-service has it (F132).
  Future<void> addPractice(String payload, {required String? ownerUid}) => _db
      .into(_db.pendingPractices)
      .insert(PendingPracticesCompanion.insert(payload: payload, ownerUid: Value(ownerUid)));

  /// The oldest practice of [uid] still to hand in.
  Future<PendingPractice?> nextPractice(String uid) =>
      (_db.select(_db.pendingPractices)
            ..where((p) => p.ownerUid.equals(uid))
            ..orderBy([(p) => OrderingTerm.asc(p.id)])
            ..limit(1))
          .getSingleOrNull();

  Future<void> removePractice(int id) => (_db.delete(_db.pendingPractices)..where((p) => p.id.equals(id))).go();

  /// Whether a question-bank practice still has to be handed in.
  Future<bool> practicesWaiting() async => await (_db.select(_db.pendingPractices)..limit(1)).getSingleOrNull() != null;

  /// Practice answers a sign-out would lose: a drill attempt or a bank practice still to be sent, or a drill left open
  /// (not the demo's).
  Future<bool> unsentPractice() async {
    if (await practicesWaiting()) return true;
    if (await queuedCount(modes: const ['drill']) > 0) return true;
    final open = await (_db.select(
      _db.examSessions,
    )..where((e) => e.status.equals(ExamStatus.drilling.name) & e.demo.equals(false))).get();
    return open.isNotEmpty;
  }

  /// course-service's result for [attemptId] replaces the phone's, the exam is marked synced and leaves the queue,
  /// all together: an attempt is never sent again once its result is stored (NFR-R3). False, and nothing written,
  /// when it is no longer queued (signed out, or another student signed in, while it was being sent).
  Future<bool> storeServerResult(
    String attemptId,
    String resultJson, {
    String? bundleJson,
    String? release,
  }) => _db.transaction(() async {
    final still = await (_db.select(_db.syncQueue)..where((q) => q.attemptId.equals(attemptId))).getSingleOrNull();
    if (still == null) return false;
    if (bundleJson != null) {
      // A ranked mock (F050): its paper with the answers (of [release], the one course-service graded it on), released
      // with its result, replaces the one it ran without them, so review shows them.
      await (_db.update(_db.examSessions)..where((e) => e.attemptId.equals(attemptId))).write(
        ExamSessionsCompanion(bundle: Value(bundleJson), release: Value.absentIfNull(release)),
      );
    }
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

  /// course-service re-graded [attemptId] on a corrected release (F052): its result ([resultJson], read back from
  /// course-service) replaces the stored one, and the exam's paper becomes [release] ([bundleJson]), so review and
  /// the subject figures use the corrected key with the same answers. For a mock whose mark changed ([oldMark] →
  /// [newMark]) Course home says so: a notice already there keeps the mark the student saw first, and one whose
  /// marks end up equal is removed. All in one transaction. False, and nothing written, unless the exam is on this
  /// phone, handed in and synced (no longer queued), [uid]'s and not a demo's, and of [noteCode].
  Future<bool> applyCorrection({
    required String attemptId,
    required String uid,
    required String noteCode,
    required String release,
    required String bundleJson,
    required String resultJson,
    required DateTime at,
    String? oldMark,
    String? newMark,
  }) => _db.transaction(() async {
    final exam = await this.exam(attemptId);
    if (exam == null ||
        exam.demo ||
        exam.ownerUid != uid ||
        exam.noteCode != noteCode ||
        exam.status != ExamStatus.synced.name) {
      return false;
    }
    final stored = await result(attemptId);
    if (exam.release == release && stored?.source == 'server' && stored?.resultJson == resultJson) {
      return true; // already taken (a "seen" that failed): a notice the student dismissed stays dismissed
    }
    await _db
        .into(_db.attemptResults)
        .insertOnConflictUpdate(
          AttemptResultsCompanion.insert(attemptId: attemptId, resultJson: resultJson, source: 'server'),
        );
    await (_db.update(_db.examSessions)..where((e) => e.attemptId.equals(attemptId))).write(
      ExamSessionsCompanion(release: Value(release), bundle: Value(bundleJson)),
    );
    if (!scoredModes.contains(exam.mode) || oldMark == null || newMark == null) return true;
    final notices = _db.correctionNotices;
    final earlier = await (_db.select(notices)..where((n) => n.attemptId.equals(attemptId))).getSingleOrNull();
    final first = earlier?.oldMark ?? oldMark;
    if (Exact.tryParse(first) case final before? when before == Exact.tryParse(newMark)) {
      await (_db.delete(notices)..where((n) => n.attemptId.equals(attemptId))).go();
      return true;
    }
    await _db
        .into(notices)
        .insertOnConflictUpdate(
          CorrectionNoticesCompanion.insert(
            attemptId: attemptId,
            courseId: exam.courseId,
            noteCode: noteCode,
            oldMark: first,
            newMark: newMark,
            createdAt: earlier?.createdAt ?? at,
          ),
        );
    return true;
  });

  /// The mark-change notices of [courseId] on this phone, newest first.
  Future<List<StoredCorrectionNotice>> correctionNotices(String courseId) =>
      (_db.select(_db.correctionNotices)
            ..where((n) => n.courseId.equals(courseId))
            ..orderBy([(n) => OrderingTerm.desc(n.createdAt), (n) => OrderingTerm.asc(n.attemptId)]))
          .get();

  /// The student closed [attemptId]'s notice.
  Future<void> dismissCorrectionNotice(String attemptId) =>
      (_db.delete(_db.correctionNotices)..where((n) => n.attemptId.equals(attemptId))).go();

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
    await (_db.delete(_db.pendingPractices)..where((p) => p.ownerUid.isNull() | p.ownerUid.equals(uid).not())).go();
    _changed(_cleared);
    _changed(_answered);
  }

  /// A launch check that reached Campus365 with the stored token: exams started before the uid was known are this
  /// student's (no one else signed in since: a sign-in by someone else removes them).
  Future<void> claimUnowned(String uid) async {
    await (_db.update(
      _db.examSessions,
    )..where((e) => e.demo.equals(false) & e.ownerUid.isNull())).write(ExamSessionsCompanion(ownerUid: Value(uid)));
    await (_db.update(
      _db.pendingPractices,
    )..where((p) => p.ownerUid.isNull())).write(PendingPracticesCompanion(ownerUid: Value(uid)));
  }

  /// Sign-out (Rule B6): every exam, answer and result on the phone.
  Future<void> clear() async {
    await _db.transaction(() async {
      await _db.delete(_db.syncQueue).go();
      await _db.delete(_db.pendingPractices).go();
      await _db.delete(_db.correctionNotices).go();
      await _db.delete(_db.attemptResults).go();
      await _db.delete(_db.examAnswers).go();
      await _db.delete(_db.examSessions).go();
    });
    _changed(_cleared);
    _changed(_answered);
  }

  /// Closes [cleared] and [answered].
  void dispose() {
    _cleared.close();
    _answered.close();
  }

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
