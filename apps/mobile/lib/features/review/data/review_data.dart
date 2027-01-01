import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/content/rules_asset.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/exam_store.dart';
import '../../../domain/grading.dart' show GradingError;
import '../../exam/domain/exam_paper.dart';
import '../../result/data/attempt_sync.dart' show syncRevisionProvider;
import '../../result/data/result_data.dart' show ResultNotFound;
import '../domain/review.dart';

/// The paper this attempt ran can't be read or graded by this build: nothing can be reviewed (its answers stay
/// stored), and trying again won't change that.
class ReviewPaperUnreadable implements Exception {
  const ReviewPaperUnreadable();
}

/// A ranked mock that course-service hasn't marked yet (F050): its paper has no answers until then. Trying again after
/// its result arrives works.
class ReviewAnswersWithheld implements Exception {
  const ReviewAnswersWithheld();
}

/// One submitted attempt for review: its stored paper (the release it ran on, or the corrected release course-service
/// re-graded it onto, F052: the same questions word for word), the stored answers and flags, graded with the shipped
/// rules.
class ReviewView {
  const ReviewView({required this.exam, required this.paper, required this.items});

  final StoredExam exam;
  final ExamPaper paper;
  final List<ReviewItem> items;
}

final reviewProvider = FutureProvider.autoDispose.family<ReviewView, String>((ref, attemptId) async {
  // Read again when course-service's result or a correction (F052) arrives: an open result or review must never keep the
  // old key beside the new mark.
  ref.watch(syncRevisionProvider);
  final store = ref.watch(examStoreProvider);
  final exam = await store.exam(attemptId);
  if (exam == null || exam.status == ExamStatus.running.name || exam.submittedAt == null) {
    throw const ResultNotFound(); // wiped at sign-out, or still running: no review
  }
  final ExamPaper paper;
  try {
    paper = ExamPaper.parse(exam.bundle);
  } on ExamPaperError {
    throw const ReviewPaperUnreadable();
  }
  if (paper.answersWithheld) throw const ReviewAnswersWithheld();
  final stored = await store.answers(attemptId);
  final answers = {for (final a in stored) a.questionId: a.choice};
  final flags = {
    for (final a in stored)
      if (a.flagged) a.questionId,
  };
  try {
    final rules = await ref.watch(gradingRulesProvider.future);
    return ReviewView(exam: exam, paper: paper, items: reviewItems(paper, answers, flags, rules));
  } on GradingError {
    throw const ReviewPaperUnreadable(); // the shipped rules or this paper can't be graded by this build: retrying won't help
  }
}, retry: (_, _) => null);
