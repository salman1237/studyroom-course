import '../../../domain/grading.dart';
import '../../exam/domain/exam_paper.dart';

/// One question as the review shows it (FR-5.2): the student's choice and flag, and its outcome as the grading engine
/// gives it (the same engine and rules as the result, so the review never disagrees with the mark).
final class ReviewItem {
  const ReviewItem({required this.question, required this.choice, required this.flagged, required this.outcome});

  final ExamQuestion question;

  /// One of the question's options (A-D, or A-E, F105), or null when left blank.
  final String? choice;
  final bool flagged;
  final Outcome outcome;

  /// How it is marked to the eye: a bonus question gave everyone the mark, so it is never shown as right or wrong, also
  /// when it has a key (the engine's [outcome] then still says which, for the counts).
  Outcome get shown => question.bonus && outcome != Outcome.held ? Outcome.bonus : outcome;

  /// The options shown as correct: the key, or every one it names (F104); none on a held or bonus question (D-018,
  /// Q-14).
  List<String> get correctOptions => question.held || question.bonus
      ? const []
      : [
          for (final c in question.options)
            if (question.isRight(c)) c,
        ];
}

/// The review's filters (FR-5.3). [wrong] and [blank] follow the engine's outcomes; a held question is neither, nor is
/// a bonus question without an answer key (its outcome is [Outcome.bonus], Q-14).
enum ReviewFilter { all, wrong, blank, flagged }

bool _matches(ReviewItem item, ReviewFilter filter) => switch (filter) {
  ReviewFilter.all => true,
  ReviewFilter.wrong => item.outcome == Outcome.wrong,
  ReviewFilter.blank => item.outcome == Outcome.blank,
  ReviewFilter.flagged => item.flagged,
};

/// The items [filter] and [subject] (null: every subject) keep, in paper order.
List<ReviewItem> filtered(List<ReviewItem> items, ReviewFilter filter, String? subject) => [
  for (final item in items)
    if (_matches(item, filter) && (subject == null || item.question.subject == subject)) item,
];

/// How many items each filter keeps within [subject] (null: every subject), for the filter labels.
Map<ReviewFilter, int> filterCounts(List<ReviewItem> items, String? subject) => {
  for (final f in ReviewFilter.values) f: filtered(items, f, subject).length,
};

/// The paper's subjects in the order they first appear.
List<String> subjectsOf(List<ReviewItem> items) => [
  ...{for (final item in items) item.question.subject},
];

/// [paper]'s questions with [answers] and [flags] graded by [rules]: an item per question, in paper order.
List<ReviewItem> reviewItems(ExamPaper paper, Map<String, String?> answers, Set<String> flags, GradingRules rules) {
  final outcomes = paper.grade(answers, rules).outcomes;
  return [
    for (final q in paper.questions)
      ReviewItem(question: q, choice: answers[q.id], flagged: flags.contains(q.id), outcome: outcomes[q.id]!),
  ];
}
