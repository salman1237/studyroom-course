/// Mock grading (docs/Exam_Engine_Spec.md §2): the same rules, refusals and outputs as course-service's
/// `app/domain/grading.py`. Both pass `assets/grading/golden_cases.json` (a synced copy of `content/grading/`).
/// Course-service's result is the source of truth; this one shows the result offline.
///
/// Per question, first match wins (rules `precedence`): held → not scored (held wins over bonus); bonus → `bonus_mark`
/// whatever the choice; blank → `blank_mark`; right → `mark_per_correct`; wrong → -negative marking (from the bundle).
/// Counts: right/wrong/blank by the student's choice for every non-held question that has an answer key (a bonus
/// question with a key too, and also in `bonus`); a bonus question without a key (rules `bonus_without_key` =
/// `bonus_only`, Q-14, F078) is only in `bonus` and its outcome is [Outcome.bonus], since no choice can be compared
/// with it; held separately. So right + wrong + blank + held + (bonus questions without a key) == number of questions.
///
/// Arithmetic is exact ([Exact]): marks are sums of values with at most `mark_decimals` places (anything more precise
/// is refused), so a mark is never rounded; percent is clamped at `percent_floor`, then rounded half-up.
library;

import 'exact.dart';

const gradingSchema = 'studyroom.grading/1';
const fourOptions = ['A', 'B', 'C', 'D'];
const fiveOptions = ['A', 'B', 'C', 'D', 'E']; // a five-option question (F105)
const _precedence = ['held', 'bonus', 'blank', 'right', 'wrong'];
const _ruleKeys = {
  'schema', r'$note', 'mark_per_correct', 'bonus_mark', 'blank_mark', 'negative_marking', 'precedence', //
  'mark_decimals', 'percent_decimals', 'rounding', 'percent_floor', 'readiness', 'bonus_without_key',
  'multiple_keys', 'paper_mark_per_correct',
};

/// The input can't be graded as given (unknown question, bad choice, missing answer key, bad rules).
final class GradingError implements Exception {
  const GradingError(this.message);

  final String message;

  @override
  String toString() => 'GradingError: $message';
}

/// A decimal string from rules.json (decimals are strings there: no float drift).
Exact parseDecimal(Object? value, String what) {
  if (value is! String) throw GradingError('$what must be a decimal string, got $value');
  return Exact.tryParse(value) ?? (throw GradingError('$what is not a decimal: $value'));
}

int _places(Object? value, String what) {
  if (value is! int || value < 0 || value > 6) throw GradingError('$what must be an integer 0-6, got $value');
  return value;
}

final class GradingRules {
  const GradingRules._({
    required this.markPerCorrect,
    required this.bonusMark,
    required this.blankMark,
    required this.markDecimals,
    required this.percentDecimals,
    required this.percentFloor,
  });

  /// Parse rules.json. Anything this engine does not implement is refused, never ignored: a rule change must reach the
  /// code through the grading-rules skill.
  factory GradingRules.fromJson(Map<String, Object?> data) {
    final unknown = data.keys.where((k) => !_ruleKeys.contains(k)).toList()..sort();
    if (unknown.isNotEmpty) throw GradingError('rules has keys this engine does not implement: $unknown');
    if (data['schema'] != gradingSchema) {
      throw GradingError('rules schema must be $gradingSchema, got ${data['schema']}');
    }
    final precedence = data['precedence'];
    if (precedence is! List ||
        precedence.length != _precedence.length ||
        !Iterable<int>.generate(_precedence.length).every((i) => precedence[i] == _precedence[i])) {
      throw GradingError('rules precedence must be $_precedence, got $precedence');
    }
    if (data['bonus_without_key'] != 'bonus_only') {
      throw GradingError("rules bonus_without_key must be 'bonus_only', got ${data['bonus_without_key']}");
    }
    if (data['multiple_keys'] != 'any_listed_is_right') {
      throw GradingError("rules multiple_keys must be 'any_listed_is_right', got ${data['multiple_keys']}");
    }
    if (data['paper_mark_per_correct'] != 'from_bundle_if_given') {
      throw GradingError(
        "rules paper_mark_per_correct must be 'from_bundle_if_given', got ${data['paper_mark_per_correct']}",
      );
    }
    if (data['rounding'] != 'half_up') throw GradingError("rules rounding must be 'half_up', got ${data['rounding']}");
    if (data['negative_marking'] != 'from_bundle') {
      throw GradingError("rules negative_marking must be 'from_bundle', got ${data['negative_marking']}");
    }
    final percentFloor = parseDecimal(data['percent_floor'], 'percent_floor');
    if (percentFloor.isNegative) throw GradingError('percent_floor must be >= 0, got $percentFloor');
    final rules = GradingRules._(
      markPerCorrect: parseDecimal(data['mark_per_correct'], 'mark_per_correct'),
      bonusMark: parseDecimal(data['bonus_mark'], 'bonus_mark'),
      blankMark: parseDecimal(data['blank_mark'], 'blank_mark'),
      markDecimals: _places(data['mark_decimals'], 'mark_decimals'),
      percentDecimals: _places(data['percent_decimals'], 'percent_decimals'),
      percentFloor: percentFloor,
    );
    for (final (name, value) in [
      ('mark_per_correct', rules.markPerCorrect),
      ('bonus_mark', rules.bonusMark),
      ('blank_mark', rules.blankMark),
    ]) {
      if (!rules.fits(value)) throw GradingError('$name has more decimal places than mark_decimals');
    }
    return rules;
  }

  final Exact markPerCorrect;
  final Exact bonusMark;
  final Exact blankMark;
  final int markDecimals;
  final int percentDecimals;
  final Exact percentFloor;

  /// True when [value] has at most `mark_decimals` places, so every mark is exact at the reported precision.
  bool fits(Exact value) => value.fits(markDecimals);
}

/// What grading needs from a bundle question. `answer` may be null only for a held or bonus question (D-018).
final class GradedQuestion {
  const GradedQuestion({
    required this.id,
    required this.subject,
    required this.answer,
    required this.held,
    required this.bonus,
    this.accepted = const [],
    this.options = fourOptions,
  });

  final String id;
  final String subject;
  final String? answer;
  final bool held;
  final bool bonus;

  /// Every right option when the key lists several (F104, rules `multiple_keys`; [answer] among them), else empty.
  final List<String> accepted;

  /// A-D, or A-E on a five-option question (F105).
  final List<String> options;

  bool isRight(String choice) => accepted.isEmpty ? choice == answer : accepted.contains(choice);
}

/// What a question came to. [bonus]: a bonus question without an answer key (Q-14), +1 whatever the choice.
enum Outcome { held, right, wrong, blank, bonus }

final class Counts {
  const Counts({this.right = 0, this.wrong = 0, this.blank = 0, this.bonus = 0, this.held = 0});

  final int right;
  final int wrong;
  final int blank;
  final int bonus;
  final int held;

  Map<String, int> toJson() => {'right': right, 'wrong': wrong, 'blank': blank, 'bonus': bonus, 'held': held};
}

final class SubjectResult {
  const SubjectResult({
    required this.mark,
    required this.markText,
    required this.percentText,
    required this.scoredTotal,
    required this.right,
    required this.wrong,
    required this.blank,
  });

  final Exact mark;
  final String markText;
  final String percentText;
  final int scoredTotal;
  final int right;
  final int wrong;
  final int blank;

  Map<String, Object> toJson() => {
    'mark': markText,
    'percent': percentText,
    'right': right,
    'wrong': wrong,
    'blank': blank,
  };
}

final class GradeResult {
  const GradeResult({
    required this.mark,
    required this.markText,
    required this.percentText,
    required this.scoredTotal,
    required this.counts,
    required this.bySubject,
    required this.outcomes,
    this.fullMarksText,
  });

  final Exact mark; // exact; markText is the reported string
  final String markText;
  final String percentText;
  final int scoredTotal;
  final Counts counts;
  final Map<String, SubjectResult> bySubject; // in order of first appearance
  final Map<String, Outcome> outcomes; // per question id, for review and coverage

  /// The marks of every scored question together, on a paper with its own mark per right answer (F115); null: 1 each.
  final String? fullMarksText;

  /// The golden-case shape (`expected` in golden_cases.json).
  Map<String, Object> toJson() => {
    'mark': markText,
    'percent': percentText,
    'scored_total': scoredTotal,
    'full_marks': ?fullMarksText,
    'counts': counts.toJson(),
    'by_subject': {for (final entry in bySubject.entries) entry.key: entry.value.toJson()},
  };
}

String _percent(Exact mark, int scored, Exact worth, GradingRules rules) {
  if (scored == 0) return Exact.zero.format(rules.percentDecimals); // every question held: no division (G07)
  var exact = mark * Exact.hundred / (Exact.integer(scored) * worth);
  if (exact < rules.percentFloor) exact = rules.percentFloor;
  return exact.halfUp(rules.percentDecimals).format(rules.percentDecimals);
}

bool _sameList(List<String> a, List<String> b) =>
    a.length == b.length && Iterable<int>.generate(a.length).every((i) => a[i] == b[i]);

/// "A-D", or "A-E" for a five-option question, as the error messages say.
String _span(List<String> options) => '${options.first}-${options.last}';

void _check(List<GradedQuestion> questions, Map<String, String?> answers, Exact negativeMarking, GradingRules rules) {
  if (negativeMarking.isNegative) throw GradingError('negative_marking must be >= 0, got $negativeMarking');
  if (!rules.fits(negativeMarking)) {
    // build it with Exact.tryParse from the bundle value's text, never from a double's binary value
    throw GradingError('negative_marking $negativeMarking has more than ${rules.markDecimals} decimal places');
  }
  final ids = <String>{};
  for (final q in questions) {
    if (!ids.add(q.id)) throw GradingError('question ${q.id} appears twice');
    if (q.answer == null && !(q.held || q.bonus)) {
      throw GradingError('question ${q.id} has no answer key and is neither held nor bonus');
    }
    if (!_sameList(q.options, fourOptions) && !_sameList(q.options, fiveOptions)) {
      throw GradingError('question ${q.id}: options must be A-D or A-E, got ${q.options}');
    }
    if (q.answer != null && !q.options.contains(q.answer)) {
      throw GradingError('question ${q.id} has answer key ${q.answer}, not one of ${_span(q.options)}');
    }
    if (q.accepted.isNotEmpty) {
      if (q.accepted.length < 2) {
        throw GradingError('question ${q.id}: accepted must list at least two options, got ${q.accepted}');
      }
      if (q.accepted.toSet().length != q.accepted.length) {
        throw GradingError('question ${q.id}: accepted repeats an option: ${q.accepted}');
      }
      if (!q.accepted.every(q.options.contains)) {
        throw GradingError('question ${q.id}: accepted ${q.accepted} has an option not one of ${_span(q.options)}');
      }
      if (!q.accepted.contains(q.answer)) {
        throw GradingError('question ${q.id}: accepted ${q.accepted} does not list its answer ${q.answer}');
      }
    }
  }
  final options = {for (final q in questions) q.id: q.options};
  for (final MapEntry(key: qid, value: choice) in answers.entries) {
    if (!ids.contains(qid)) throw GradingError('answer for unknown question $qid');
    if (choice != null && !options[qid]!.contains(choice)) {
      throw GradingError('answer $choice for $qid is not one of ${_span(options[qid]!)} or null');
    }
  }
}

/// Grade one mock. A question missing from [answers] is blank. Throws [GradingError] on input it cannot grade.
/// [markPerCorrect]: the paper's own mark per right answer, a bonus question's too (F115); null: the rules' marks.
GradeResult grade(
  List<GradedQuestion> questions,
  Map<String, String?> answers,
  Exact negativeMarking,
  GradingRules rules, {
  Exact? markPerCorrect,
}) {
  _check(questions, answers, negativeMarking, rules);
  if (markPerCorrect != null) {
    if (markPerCorrect.isNegative || markPerCorrect == Exact.zero) {
      throw GradingError('mark_per_correct must be > 0, got $markPerCorrect');
    }
    if (!rules.fits(markPerCorrect)) {
      throw GradingError('mark_per_correct $markPerCorrect has more than ${rules.markDecimals} decimal places');
    }
  }
  final worth = markPerCorrect ?? Exact.integer(1); // what one scored question adds to the full marks
  final rightMark = markPerCorrect ?? rules.markPerCorrect;
  final bonusMark = markPerCorrect ?? rules.bonusMark;
  var total = Exact.zero;
  var right = 0, wrong = 0, blank = 0, bonus = 0, held = 0;
  final subjects = <String, _SubjectTally>{};
  final outcomes = <String, Outcome>{};
  for (final q in questions) {
    final s = subjects.putIfAbsent(q.subject, _SubjectTally.new);
    if (q.held) {
      held++; // held wins over bonus: never scored, not in scored_total
      outcomes[q.id] = Outcome.held;
      continue;
    }
    final choice = answers[q.id];
    if (q.bonus && q.answer == null) {
      bonus++; // bonus only (Q-14): +1 for everyone, never right, wrong or blank
      outcomes[q.id] = Outcome.bonus;
      total += bonusMark;
      s.mark += bonusMark;
      s.scored++;
      continue;
    }
    final outcome = choice == null ? Outcome.blank : (q.isRight(choice) ? Outcome.right : Outcome.wrong);
    final Exact mark;
    if (q.bonus) {
      bonus++;
      mark = bonusMark;
    } else {
      mark = switch (outcome) {
        Outcome.blank => rules.blankMark,
        Outcome.right => rightMark,
        Outcome.wrong => -negativeMarking,
        Outcome.held || Outcome.bonus => throw StateError('unreachable'),
      };
    }
    switch (outcome) {
      case Outcome.right:
        right++;
        s.right++;
      case Outcome.wrong:
        wrong++;
        s.wrong++;
      case Outcome.blank:
        blank++;
        s.blank++;
      case Outcome.held || Outcome.bonus:
        throw StateError('unreachable');
    }
    outcomes[q.id] = outcome;
    total += mark;
    s.mark += mark;
    s.scored++;
  }
  final scored = subjects.values.fold(0, (sum, s) => sum + s.scored);
  return GradeResult(
    mark: total,
    markText: total.format(rules.markDecimals),
    percentText: _percent(total, scored, worth, rules),
    scoredTotal: scored,
    counts: Counts(right: right, wrong: wrong, blank: blank, bonus: bonus, held: held),
    bySubject: {
      for (final MapEntry(key: name, value: s) in subjects.entries)
        name: SubjectResult(
          mark: s.mark,
          markText: s.mark.format(rules.markDecimals),
          percentText: _percent(s.mark, s.scored, worth, rules),
          scoredTotal: s.scored,
          right: s.right,
          wrong: s.wrong,
          blank: s.blank,
        ),
    },
    outcomes: outcomes,
    fullMarksText: markPerCorrect == null ? null : (Exact.integer(scored) * worth).format(rules.markDecimals),
  );
}

class _SubjectTally {
  Exact mark = Exact.zero;
  int scored = 0;
  int right = 0;
  int wrong = 0;
  int blank = 0;
}
