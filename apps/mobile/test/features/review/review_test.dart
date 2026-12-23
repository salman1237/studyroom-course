// F040: what the review lists and filters, on the four real demo papers (FR-5.2, FR-5.3).
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/domain/grading.dart';
import 'package:studyroom_course/features/exam/domain/exam_paper.dart';
import 'package:studyroom_course/features/review/domain/review.dart';

import '../../helpers/exam_fakes.dart';

void main() {
  final rules = GradingRules.fromJson(
    jsonDecode(File('assets/grading/rules.json').readAsStringSync()) as Map<String, Object?>,
  );
  final papers = [
    for (final f in Directory('assets/demo').listSync().whereType<File>().where((f) => f.path.endsWith('.json')))
      ExamPaper.parse(f.readAsStringSync()),
  ];

  test('the four demo papers are there', () => expect(papers, hasLength(4)));

  test("on every demo paper and random answer sheets, the review's counts are the mark's counts: wrong and not "
      'answered as graded, held never either, every question once, in paper order', () {
    final random = Random(39);
    for (final paper in papers) {
      for (var sheet = 0; sheet < 20; sheet++) {
        final answers = <String, String?>{
          for (final q in paper.questions)
            if (random.nextInt(4) > 0) q.id: choices[random.nextInt(4)],
        };
        final flags = {
          for (final q in paper.questions)
            if (random.nextInt(10) == 0) q.id,
        };
        final items = reviewItems(paper, answers, flags, rules);
        final counts = paper.grade(answers, rules).counts;
        final why = '${paper.noteCode} sheet $sheet';
        expect([for (final i in items) i.question.id], [for (final q in paper.questions) q.id], reason: why);
        final n = filterCounts(items, null);
        expect(n[ReviewFilter.all], paper.questions.length, reason: why);
        expect(n[ReviewFilter.wrong], counts.wrong, reason: why);
        expect(n[ReviewFilter.blank], counts.blank, reason: why);
        expect(n[ReviewFilter.flagged], flags.length, reason: why);
        for (final i in items.where((i) => i.question.held)) {
          expect(i.outcome, Outcome.held, reason: why);
          expect(i.correct, isNull, reason: why); // a held question's key is never shown
        }
        for (final i in items.where((i) => !i.question.held && !i.question.bonus)) {
          expect(i.correct, i.question.answer, reason: why);
          expect(i.outcome == Outcome.right, i.choice == i.question.answer, reason: why);
        }
      }
    }
  });

  test('a subject keeps only its questions; the filters count within it; subjects in paper order', () {
    final paper = papers.firstWhere((p) => p.noteCode == 'DU_A_2025-26');
    final items = reviewItems(paper, const {}, const {}, rules);
    final subjects = subjectsOf(items);
    expect(subjects.first, paper.questions.first.subject);
    expect(subjects.toSet(), {for (final q in paper.questions) q.subject});
    var total = 0;
    for (final s in subjects) {
      final kept = filtered(items, ReviewFilter.all, s);
      expect(kept.every((i) => i.question.subject == s), isTrue);
      total += kept.length;
      final blank = filterCounts(items, s)[ReviewFilter.blank]!;
      expect(blank, kept.where((i) => !i.question.held).length, reason: s); // all blank, held excepted
    }
    expect(total, items.length);
  });

  test('a bonus question that still has a key shows no option as correct (D-018)', () {
    final paper = ExamPaper.parse(
      paperText(questions: [('b1', 'math', 'B', false, true), ('q1', 'math', 'A', false, false)]),
    );
    final items = reviewItems(paper, const {'b1': 'C'}, const {}, rules);
    expect(items.first.correct, isNull);
    expect(items.last.correct, 'A');
  });
}
