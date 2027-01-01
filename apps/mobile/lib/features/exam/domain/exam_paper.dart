import 'dart:convert';

import '../../../core/content/rich_field.dart';
import '../../../domain/exact.dart';
import '../../../domain/grading.dart';
import '../../../domain/grading.dart' as engine show grade;

/// A bundle the exam can't run: refused before the timer starts, so a mock can never fail to grade at the end.
class ExamPaperError implements Exception {
  const ExamPaperError(this.message);

  final String message;

  @override
  String toString() => 'ExamPaperError: $message';
}

/// Every option letter a question may have, in order: A-D, and E on a five-option question (F105). A question's own
/// options are [ExamQuestion.options]; the index of a letter here is its place in the paper's letter list.
const choices = ['A', 'B', 'C', 'D', 'E'];

/// One question as the exam needs it. [json] is the bundle's question object, for the screen (stem, options, svg,
/// explanation), which RichQuestion renders.
final class ExamQuestion {
  const ExamQuestion({
    required this.id,
    required this.num,
    required this.subject,
    required this.answer,
    required this.held,
    required this.bonus,
    required this.json,
    this.accepted = const [],
    this.options = fourOptions,
    this.notScored,
  });

  final String id;
  final int num;
  final String subject;

  /// One of [options]; null only on a held or bonus question (D-018).
  final String? answer;
  final bool held;
  final bool bonus;
  final Map<String, Object?> json;

  /// Every right option when the key names several (F104; [answer] among them); empty when only [answer] is right.
  final List<String> accepted;

  /// A-D, or A-E on a five-option question (F105): the options the screens draw and a student may pick.
  final List<String> options;

  /// Why the question is shown but never scored (F106: `figure_missing`, `display_broken`, `blank_option`), or null.
  /// Such a question is [held] too, so marking, practice, drill and flash cards leave it out as a held one.
  final String? notScored;

  /// Whether [choice] is a right option (the grading engine's rule, for screens that mark options).
  bool isRight(String choice) => accepted.isEmpty ? choice == answer : accepted.contains(choice);

  /// The grading mapping of D-029: `bonus = bonus_reason != null`.
  GradedQuestion get graded => GradedQuestion(
    id: id,
    subject: subject,
    answer: answer,
    held: held,
    bonus: bonus,
    accepted: accepted,
    options: options,
  );
}

/// A `studyroom.bundle/1` paper, read for the exam (the grading mapping of D-029).
final class ExamPaper {
  const ExamPaper._({
    required this.noteCode,
    required this.release,
    required this.language,
    required this.durationMin,
    required this.negativeMarking,
    required this.markPerCorrect,
    required this.rulesSourceEn,
    required this.rulesSourceBn,
    required this.questions,
    required this.sourceEn,
    required this.sourceBn,
    required this.answersWithheld,
  });

  /// Reads the bundle text exactly as stored. Throws [ExamPaperError] for anything the exam can't run on.
  factory ExamPaper.parse(String text) {
    final Object? data;
    try {
      data = jsonDecode(text);
    } on FormatException {
      throw const ExamPaperError('not JSON');
    }
    if (data is! Map<String, Object?>) throw const ExamPaperError('not an object');
    final noteCode = _text(data['note_code'], 'note_code');
    final release = _text(data['release'], 'release');
    final language = data['language'];
    if (language != 'bn' && language != 'en') throw ExamPaperError('$noteCode: language');
    final duration = data['duration_min'];
    if (duration is! int || duration <= 0) throw ExamPaperError('$noteCode: duration_min');
    final source = data['source'];
    if (source is! Map || source['en'] is! String || source['bn'] is! String) {
      throw ExamPaperError('$noteCode: source'); // every screen of the paper shows it (FR-3.4, Rule A4)
    }
    final rules = data['rules_source'];
    if (rules != null && (rules is! Map || rules['en'] is! String || rules['bn'] is! String)) {
      throw ExamPaperError('$noteCode: rules_source');
    }
    final withheld = data['answers_withheld'];
    if (withheld != null && withheld is! bool) throw ExamPaperError('$noteCode: answers_withheld');
    final items = data['questions'];
    if (items is! List || items.isEmpty) throw ExamPaperError('$noteCode: questions');
    final questions = <ExamQuestion>[];
    final ids = <String>{};
    for (final item in items) {
      final q = _question(item, noteCode);
      if (!ids.add(q.id)) throw ExamPaperError('$noteCode: question ${q.id} twice');
      questions.add(q);
    }
    return ExamPaper._(
      noteCode: noteCode,
      release: release,
      language: language! as String,
      durationMin: duration,
      negativeMarking: _negativeMarking(data['negative_marking'], noteCode),
      markPerCorrect: _markPerCorrect(data['mark_per_correct'], noteCode),
      rulesSourceEn: (rules as Map?)?['en'] as String?,
      rulesSourceBn: rules?['bn'] as String?,
      questions: List.unmodifiable(questions),
      sourceEn: source['en'] as String,
      sourceBn: source['bn'] as String,
      answersWithheld: withheld == true,
    );
  }

  final String noteCode;
  final String release;

  /// `bn` (Bangla option letters) or `en` (A-D).
  final String language;
  final int durationMin;
  final Exact negativeMarking;

  /// The paper's own mark per right answer (RU: 1.25, F115); null: 1, as on most papers.
  final Exact? markPerCorrect;

  /// Where the time and the marking were found, when the paper itself doesn't print them (F115).
  final String? rulesSourceEn;
  final String? rulesSourceBn;
  final List<ExamQuestion> questions;

  /// Where the paper comes from, as the bundle words it (never "official", Rule A4).
  final String sourceEn;
  final String sourceBn;

  /// A ranked-only paper as served before its student hands in (F050): no answers, explanations or bonus reasons. It
  /// is only ever run as a ranked mock, never graded, reviewed or drilled on the phone.
  final bool answersWithheld;

  /// The source line in [languageCode] (`bn` or anything else → English).
  String sourceIn(String languageCode) => languageCode == 'bn' ? sourceBn : sourceEn;

  String? rulesSourceIn(String languageCode) => languageCode == 'bn' ? rulesSourceBn : rulesSourceEn;

  /// Questions under review: shown and answerable, never scored (the start sheet gives their count).
  int get heldCount => questions.where((q) => q.held).length;

  List<GradedQuestion> get graded => [for (final q in questions) q.graded];

  ExamQuestion? question(String id) {
    for (final q in questions) {
      if (q.id == id) return q;
    }
    return null;
  }

  /// Grades [answers] (question id → one of its options; a missing question is blank) with the paper's own negative marking.
  GradeResult grade(Map<String, String?> answers, GradingRules rules) =>
      engine.grade(graded, answers, negativeMarking, rules, markPerCorrect: markPerCorrect);

  /// Throws [ExamPaperError] unless the paper can be graded under [rules] (keys, negative marking places).
  void checkGradable(GradingRules rules) {
    if (answersWithheld) throw ExamPaperError('$noteCode: answers withheld (a ranked mock)');
    try {
      grade(const {}, rules);
    } on GradingError catch (e) {
      throw ExamPaperError('$noteCode: ${e.message}');
    }
  }
}

String _text(Object? value, String what) {
  if (value is! String || value.isEmpty) throw ExamPaperError(what);
  return value;
}

/// A read-only copy, so no screen can change what the exam shows or reviews.
Object? _frozen(Object? value) => switch (value) {
  final Map<String, Object?> map => Map<String, Object?>.unmodifiable({
    for (final e in map.entries) e.key: _frozen(e.value),
  }),
  final List<Object?> list => List<Object?>.unmodifiable(list.map(_frozen)),
  _ => value,
};

/// Whether [keys] are exactly [letters] in any order (a JSON object's key order is not meaningful).
bool _sameLetters(List<Object?> keys, List<String> letters) =>
    keys.length == letters.length && letters.every(keys.contains);

ExamQuestion _question(Object? item, String noteCode) {
  if (item is! Map<String, Object?>) throw ExamPaperError('$noteCode: a question is not an object');
  final id = item['id'];
  if (id is! String || id.isEmpty) throw ExamPaperError('$noteCode: question id');
  final num = item['num'];
  final subject = item['subject'];
  final held = item['held'];
  final answer = item['answer'];
  final options = item['options'];
  if (num is! int) throw ExamPaperError('$noteCode $id: num');
  if (subject is! String || subject.isEmpty) throw ExamPaperError('$noteCode $id: subject');
  if (held is! bool) throw ExamPaperError('$noteCode $id: held');
  final notScored = item['not_scored'];
  if (notScored != null && !const {'figure_missing', 'display_broken', 'blank_option'}.contains(notScored)) {
    throw ExamPaperError('$noteCode $id: not_scored');
  }
  if (options is! Map) throw ExamPaperError('$noteCode $id: options A-D');
  final letters = options.keys.toList();
  final own = _sameLetters(letters, fiveOptions) ? fiveOptions : fourOptions;
  if (!_sameLetters(letters, own)) throw ExamPaperError('$noteCode $id: options A-D (or A-E)');
  if (answer != null && !own.contains(answer)) throw ExamPaperError('$noteCode $id: answer');
  final accepted = item['accepted'];
  if (accepted != null &&
      (accepted is! List ||
          accepted.length < 2 ||
          accepted.toSet().length != accepted.length ||
          !accepted.every(own.contains) ||
          !accepted.contains(answer))) {
    throw ExamPaperError('$noteCode $id: accepted'); // F104: two or more distinct options, the answer among them
  }

  // The stem and every option must be a field the screen can show, or a student could choose a blank option.
  for (final (what, field) in [('stem', item['stem']), for (final c in own) ('option $c', options[c])]) {
    try {
      RichField.fromJson(field);
    } on FormatException {
      throw ExamPaperError('$noteCode $id: $what');
    }
  }
  return ExamQuestion(
    id: id,
    num: num,
    subject: subject,
    answer: answer as String?,
    held: held || notScored != null, // F106: never scored, as a held question
    bonus: item['bonus_reason'] != null,
    json: _frozen(item) as Map<String, Object?>,
    accepted: accepted == null ? const [] : List.unmodifiable((accepted as List).cast<String>()),
    options: own,
    notScored: notScored as String?,
  );
}

/// The number's shortest decimal text (Dart's round trip of the parsed JSON number; the same digits for any value of
/// at most 2 places), never its binary value (D-029). Places are checked against the rules by [ExamPaper.checkGradable].
Exact _negativeMarking(Object? value, String noteCode) {
  if (value is! num) throw ExamPaperError('$noteCode: negative_marking');
  final exact = Exact.tryParse('$value');
  if (exact == null || exact.isNegative) throw ExamPaperError('$noteCode: negative_marking $value');
  return exact;
}

/// As [_negativeMarking]: the number's own digits. Above 0; null when the paper says nothing (1 per right answer).
Exact? _markPerCorrect(Object? value, String noteCode) {
  if (value == null) return null;
  final exact = value is num ? Exact.tryParse('$value') : null;
  if (exact == null || exact.isNegative || exact == Exact.zero) throw ExamPaperError('$noteCode: mark_per_correct');
  return exact;
}
