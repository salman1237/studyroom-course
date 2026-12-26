import 'dart:math';

import '../../../domain/grading.dart';
import '../../exam/domain/exam_paper.dart';

/// The question counts a subject drill offers (FR-6.1).
const drillCounts = [10, 20, 30];

/// One question of a drill with the paper it comes from (its source line is shown with it, Rule A4).
final class DrillQuestion {
  const DrillQuestion({required this.paper, required this.question});

  final ExamPaper paper;
  final ExamQuestion question;

  String get noteCode => paper.noteCode;
}

/// What the student last did with a question in any mode (Exam_Engine_Spec §7): drills ask the never answered first,
/// then the ones last answered wrong, then the ones last answered right.
enum LastOutcome { wrong, right }

/// One submitted or open attempt as the drill order reads it: its paper, its answers (null = blank or skipped) and
/// when it happened. [wholePaper]: a mock, which showed every question of its paper (one without an answer was left
/// blank); a drill showed only the questions in [answers].
final class PastAttempt {
  const PastAttempt({required this.paper, required this.answers, required this.at, this.wholePaper = false});

  final ExamPaper paper;
  final Map<String, String?> answers;
  final DateTime at;
  final bool wholePaper;
}

/// (note code, question id) → the outcome of the latest attempt that answered it, by grading each attempt's answers
/// with [rules] (the result's engine, so a drill never disagrees with a mark). Blank and held answers don't count; an
/// attempt these rules can't grade is skipped.
Map<(String, String), LastOutcome> lastOutcomes(Iterable<PastAttempt> attempts, GradingRules rules) {
  final ordered = attempts.toList()..sort((a, b) => a.at.compareTo(b.at));
  final last = <(String, String), LastOutcome>{};
  for (final attempt in ordered) {
    final Map<String, Outcome> outcomes;
    try {
      outcomes = attempt.paper.grade(attempt.answers, rules).outcomes;
    } on GradingError {
      continue;
    }
    for (final MapEntry(key: id, value: outcome) in outcomes.entries) {
      if (attempt.answers[id] == null) continue;
      if (outcome == Outcome.right) last[(attempt.paper.noteCode, id)] = LastOutcome.right;
      if (outcome == Outcome.wrong) last[(attempt.paper.noteCode, id)] = LastOutcome.wrong;
    }
  }
  return last;
}

/// Whether a question can be drilled: not held (never scored, its key never shown), not a bonus question (no option is
/// shown as correct for one, D-018/D-038; without a key it can never be answered right, Q-14) and with a key.
bool drillable(ExamQuestion q) => !q.held && !q.bonus && q.answer != null;

/// subject → how many questions of [papers] a drill in it can draw from, in the order subjects first appear.
Map<String, int> drillSubjects(Iterable<ExamPaper> papers) {
  final counts = <String, int>{};
  for (final paper in papers) {
    for (final q in paper.questions) {
      if (drillable(q)) counts.update(q.subject, (n) => n + 1, ifAbsent: () => 1);
    }
  }
  return counts;
}

/// One paper practised without a timer (F093): every question of [paper] a drill can ask, in the paper's order.
List<DrillQuestion> paperDrill(ExamPaper paper) => [
  for (final q in paper.questions)
    if (drillable(q)) DrillQuestion(paper: paper, question: q),
];

/// A drill of at most [count] questions in [subject] (null: every subject, the quick quiz, F096) from [papers]
/// (Exam_Engine_Spec §7): never answered first, then last answered wrong, then last answered right ([history]);
/// [random] shuffles within each group.
List<DrillQuestion> drawDrill({
  required Iterable<ExamPaper> papers,
  required String? subject,
  required int count,
  required Map<(String, String), LastOutcome> history,
  required Random random,
}) {
  final groups = [<DrillQuestion>[], <DrillQuestion>[], <DrillQuestion>[]]; // never, wrong, right
  final seen = <(String, String)>{};
  for (final paper in papers) {
    for (final q in paper.questions) {
      if ((subject != null && q.subject != subject) || !drillable(q) || !seen.add((paper.noteCode, q.id))) continue;
      final group = switch (history[(paper.noteCode, q.id)]) {
        null => 0,
        LastOutcome.wrong => 1,
        LastOutcome.right => 2,
      };
      groups[group].add(DrillQuestion(paper: paper, question: q));
    }
  }
  return [for (final group in groups) ...(group..shuffle(random))].take(count).toList();
}

/// How a drill answer went, by the result's engine on that one question (null: skipped).
Outcome? drillOutcome(DrillQuestion q, String? choice, GradingRules rules) {
  if (choice == null) return null;
  return q.paper.grade({q.question.id: choice}, rules).outcomes[q.question.id];
}
