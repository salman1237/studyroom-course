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

const choices = ['A', 'B', 'C', 'D'];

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
  });

  final String id;
  final int num;
  final String subject;

  /// A-D; null only on a held or bonus question (D-018).
  final String? answer;
  final bool held;
  final bool bonus;
  final Map<String, Object?> json;

  /// Every right option when the key names several (F104; [answer] among them); empty when only [answer] is right.
  final List<String> accepted;

  /// Whether [choice] is a right option (the grading engine's rule, for screens that mark options).
  bool isRight(String choice) => accepted.isEmpty ? choice == answer : accepted.contains(choice);

  /// The grading mapping of D-029: `bonus = bonus_reason != null`.
  GradedQuestion get graded =>
      GradedQuestion(id: id, subject: subject, answer: answer, held: held, bonus: bonus, accepted: accepted);
}

/// A `studyroom.bundle/1` paper, read for the exam (the grading mapping of D-029).
final class ExamPaper {
  const ExamPaper._({
    required this.noteCode,
    required this.release,
    required this.language,
    required this.durationMin,
    required this.negativeMarking,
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
  final List<ExamQuestion> questions;

  /// Where the paper comes from, as the bundle words it (never "official", Rule A4).
  final String sourceEn;
  final String sourceBn;

  /// A ranked-only paper as served before its student hands in (F050): no answers, explanations or bonus reasons. It
  /// is only ever run as a ranked mock, never graded, reviewed or drilled on the phone.
  final bool answersWithheld;

  /// The source line in [languageCode] (`bn` or anything else → English).
  String sourceIn(String languageCode) => languageCode == 'bn' ? sourceBn : sourceEn;

  /// Questions under review: shown and answerable, never scored (the start sheet gives their count).
  int get heldCount => questions.where((q) => q.held).length;

  List<GradedQuestion> get graded => [for (final q in questions) q.graded];

  ExamQuestion? question(String id) {
    for (final q in questions) {
      if (q.id == id) return q;
    }
    return null;
  }

  /// Grades [answers] (question id → A-D; a missing question is blank) with the paper's own negative marking.
  GradeResult grade(Map<String, String?> answers, GradingRules rules) =>
      engine.grade(graded, answers, negativeMarking, rules);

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
  if (answer != null && !choices.contains(answer)) throw ExamPaperError('$noteCode $id: answer');
  final accepted = item['accepted'];
  if (accepted != null &&
      (accepted is! List ||
          accepted.length < 2 ||
          accepted.toSet().length != accepted.length ||
          !accepted.every(choices.contains) ||
          !accepted.contains(answer))) {
    throw ExamPaperError('$noteCode $id: accepted'); // F104: two or more distinct A-D, the answer among them
  }
  if (options is! Map || !choices.every(options.containsKey)) throw ExamPaperError('$noteCode $id: options A-D');
  // The stem and every option must be a field the screen can show, or a student could choose a blank option.
  for (final (what, field) in [('stem', item['stem']), for (final c in choices) ('option $c', options[c])]) {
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
    held: held,
    bonus: item['bonus_reason'] != null,
    json: _frozen(item) as Map<String, Object?>,
    accepted: accepted == null ? const [] : List.unmodifiable((accepted as List).cast<String>()),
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
