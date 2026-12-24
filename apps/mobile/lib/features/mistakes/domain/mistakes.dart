import '../../../domain/grading.dart';
import '../../exam/domain/exam_paper.dart';
import '../../practice/domain/drill.dart';

/// How many mistakes one "Fix my mistakes" session asks at most (Q-28).
const mistakesPerSession = 20;

/// The questions to fix (FR-6.2, Q-28): every (note code, question id) whose latest showing, in any mode, was answered
/// wrong or left blank, oldest mistake first. A mock showed its whole paper (a question without an answer was left
/// blank); a drill showed the questions it asked (a skipped one was left blank). Answering a question right in any
/// mode takes it off the list until it is got wrong or left blank again. Graded by the result's engine with [rules],
/// on each attempt's own paper (after a correction, the corrected one); held, bonus and keyless questions never count
/// ([drillable]). An attempt these rules can't grade is skipped.
List<(String, String)> mistakes(Iterable<PastAttempt> attempts, GradingRules rules) {
  final ordered = attempts.toList()..sort((a, b) => a.at.compareTo(b.at));
  // Insertion order = when the question was last got wrong or left blank.
  final open = <(String, String), void>{};
  for (final attempt in ordered) {
    final Map<String, Outcome> outcomes;
    try {
      outcomes = attempt.paper.grade({...attempt.answers}..removeWhere((_, c) => c == null), rules).outcomes;
    } on GradingError {
      continue;
    }
    final byId = {for (final q in attempt.paper.questions) q.id: q};
    final shown = attempt.wholePaper ? byId.keys : attempt.answers.keys.where(byId.containsKey);
    for (final id in shown) {
      final question = byId[id]!;
      if (!drillable(question)) continue;
      final key = (attempt.paper.noteCode, id);
      open.remove(key);
      if (outcomes[id] != Outcome.right) open[key] = null; // wrong, or blank
    }
  }
  return open.keys.toList();
}

/// The questions of a "Fix my mistakes" session: the first [limit] of [toFix] that the target's current [papers] still
/// have and can drill (a question since held, or a set no longer on the phone, is left out), as they read now.
List<DrillQuestion> mistakeQuestions(
  List<(String, String)> toFix,
  Iterable<ExamPaper> papers, {
  int limit = mistakesPerSession,
}) {
  final current = {
    for (final paper in papers)
      for (final q in paper.questions) (paper.noteCode, q.id): DrillQuestion(paper: paper, question: q),
  };
  return [
    for (final key in toFix)
      if (current[key] case final q? when drillable(q.question)) q,
  ].take(limit).toList();
}
