import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/app_database.dart';
import '../../../core/db/exam_store.dart';
import '../../exam/domain/exam_paper.dart';
import '../domain/attempt_result.dart';
import 'attempt_sync.dart';

/// No submitted attempt with this id is on the phone (wiped at sign-out, or still running).
class ResultNotFound implements Exception {
  const ResultNotFound();
}

/// Where the shown result stands with course-service.
enum ResultStatus {
  /// course-service's result (the source of truth, Architecture §4).
  confirmed,

  /// The phone's result; the attempt is queued to be sent (offline, or not tried yet).
  waiting,

  /// Queued, but course-service refused the token: sent after the student signs in again.
  waitingSignIn,

  /// Queued, but course-service didn't accept it (a refusal or an answer that wasn't this attempt's): tried again
  /// later, at the longest wait.
  refused,

  /// A demo attempt: kept on the phone, never sent.
  demo,
}

/// Everything the result screen shows for one attempt (FR-5.1, Exam_Engine_Spec §5).
class ResultView {
  const ResultView({
    required this.exam,
    required this.paper,
    required this.result,
    required this.status,
    required this.timeUp,
    required this.previous,
    required this.previousOtherRelease,
  });

  final StoredExam exam;

  /// The paper as the attempt ran it; null when this build can't read it.
  final ExamPaper? paper;

  /// Null while there is none: handed in without the phone's grading, and course-service hasn't graded it yet.
  final AttemptResult? result;
  final ResultStatus status;

  /// Handed in by the timer (or reopened after its end).
  final bool timeUp;

  /// The last earlier attempt of the same paper (any release) with a result; null for the first.
  final AttemptResult? previous;

  /// [previous] was on another release: the paper was corrected in between ("Updated paper").
  final bool previousOtherRelease;
}

/// One submitted attempt's result, read again when course-service's result arrives ([syncRevisionProvider]).
final resultProvider = FutureProvider.autoDispose.family<ResultView, String>((ref, attemptId) async {
  ref.watch(syncRevisionProvider);
  final store = ref.watch(examStoreProvider);
  final exam = await store.exam(attemptId);
  if (exam == null || exam.status == ExamStatus.running.name || exam.submittedAt == null) {
    throw const ResultNotFound();
  }
  final stored = await store.result(attemptId);
  final queued = await store.queued(attemptId);
  // The last earlier attempt of this paper, by submit time then id, as course-service orders them.
  StoredExam? before;
  AttemptResult? previous;
  for (final (other, otherResult) in await store.submittedMocks(exam.courseId, demo: exam.demo)) {
    if (other.attemptId == attemptId) break;
    final read = _read(otherResult);
    if (other.noteCode == exam.noteCode && read != null) (before, previous) = (other, read);
  }
  return ResultView(
    exam: exam,
    paper: _paper(exam.bundle),
    result: _read(stored),
    status: exam.demo
        ? ResultStatus.demo
        : stored?.source == 'server'
        ? ResultStatus.confirmed
        : switch (queued?.$1.lastErrorCode) {
            null || 'unavailable' => ResultStatus.waiting,
            'unauthorized' => ResultStatus.waitingSignIn,
            _ => ResultStatus.refused,
          },
    timeUp: !exam.submittedAt!.isBefore(exam.endAt),
    previous: previous,
    previousOtherRelease: before != null && before.release != exam.release,
  );
}, retry: (_, _) => null);

ExamPaper? _paper(String bundle) {
  try {
    return ExamPaper.parse(bundle);
  } on ExamPaperError {
    return null;
  }
}

AttemptResult? _read(StoredResult? stored) {
  if (stored == null) return null;
  try {
    return AttemptResult.fromJson(jsonDecode(stored.resultJson));
  } on FormatException {
    return null;
  }
}
