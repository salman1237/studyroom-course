// F041: which questions a subject drill draws and in what order (FR-6.1, Exam_Engine_Spec §7).
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/domain/grading.dart';
import 'package:studyroom_course/features/exam/domain/exam_paper.dart';
import 'package:studyroom_course/features/practice/domain/drill.dart';

import '../../helpers/exam_fakes.dart';

void main() {
  final rules = GradingRules.fromJson(
    jsonDecode(File('assets/grading/rules.json').readAsStringSync()) as Map<String, Object?>,
  );
  final demo = [
    for (final f in Directory('assets/demo').listSync().whereType<File>().where((f) => f.path.endsWith('.json')))
      ExamPaper.parse(f.readAsStringSync()),
  ];
  final t0 = DateTime.utc(2026, 12, 23, 9);

  // paperText(): q1 A, q2 B (physics); q3 C, q4 D held (chemistry); q5 bonus without a key (math).
  final paper = ExamPaper.parse(paperText());
  final physics = ExamPaper.parse(
    paperText(
      noteCode: 'P_2025-26',
      questions: [for (var i = 1; i <= 8; i++) ('p$i', 'physics', 'A', i == 8, false)], // p8 held
    ),
  );

  group('the pool', () {
    test('on the demo papers: every non-held question with a key, per subject, never a held one', () {
      final subjects = drillSubjects(demo);
      var total = 0;
      for (final p in demo) {
        total += p.questions.where((q) => !q.held && q.answer != null).length;
      }
      expect(subjects.values.fold(0, (a, b) => a + b), total);
      expect(total, 329 - 12); // 12 held questions in the 4 demo papers, all without a key
      for (final s in subjects.keys) {
        final drawn = drawDrill(papers: demo, subject: s, count: 1000, history: const {}, random: Random(1));
        expect(drawn, hasLength(subjects[s]), reason: s);
        expect(drawn.every((d) => d.question.subject == s && !d.question.held), isTrue, reason: s);
        expect({for (final d in drawn) (d.noteCode, d.question.id)}, hasLength(drawn.length), reason: s); // once each
      }
    });

    test('a held question and a bonus question without a key are never drawn', () {
      expect(drillSubjects([paper]), {'physics': 2, 'chemistry': 1});
      expect(drawDrill(papers: [paper], subject: 'math', count: 10, history: const {}, random: Random(1)), isEmpty);
      final chem = drawDrill(papers: [paper], subject: 'chemistry', count: 10, history: const {}, random: Random(1));
      expect([for (final d in chem) d.question.id], ['q3']);
    });

    test('a bonus question is never drawn, even with a key (no option is shown as correct for one, D-038)', () {
      final withBonus = ExamPaper.parse(
        paperText(questions: const [('b1', 'math', 'A', false, true), ('m1', 'math', 'B', false, false)]),
      );
      expect(drillSubjects([withBonus]), {'math': 1});
      final drawn = drawDrill(papers: [withBonus], subject: 'math', count: 10, history: const {}, random: Random(1));
      expect([for (final d in drawn) d.question.id], ['m1']);
    });

    test('at most the count asked for; fewer when the subject has fewer', () {
      expect(
        drawDrill(papers: [physics], subject: 'physics', count: 3, history: const {}, random: Random(1)),
        hasLength(3),
      );
      expect(
        drawDrill(papers: [physics], subject: 'physics', count: 30, history: const {}, random: Random(1)),
        hasLength(7),
      );
    });
  });

  group('the order', () {
    test('never answered, then last answered wrong, then last answered right; shuffled within each group', () {
      final history = {
        ('P_2025-26', 'p1'): LastOutcome.right,
        ('P_2025-26', 'p2'): LastOutcome.wrong,
        ('P_2025-26', 'p3'): LastOutcome.right,
        ('P_2025-26', 'p4'): LastOutcome.wrong,
      };
      for (var seed = 0; seed < 20; seed++) {
        final ids = [
          for (final d in drawDrill(
            papers: [physics],
            subject: 'physics',
            count: 30,
            history: history,
            random: Random(seed),
          ))
            d.question.id,
        ];
        expect(ids.sublist(0, 3).toSet(), {'p5', 'p6', 'p7'}, reason: 'seed $seed');
        expect(ids.sublist(3, 5).toSet(), {'p2', 'p4'}, reason: 'seed $seed');
        expect(ids.sublist(5).toSet(), {'p1', 'p3'}, reason: 'seed $seed');
      }
      final orders = {
        for (var seed = 0; seed < 20; seed++)
          [
            for (final d in drawDrill(
              papers: [physics],
              subject: 'physics',
              count: 3,
              history: const {},
              random: Random(seed),
            ))
              d.question.id,
          ].join(),
      };
      expect(orders.length, greaterThan(1)); // random within a group
      final a = drawDrill(papers: [physics], subject: 'physics', count: 7, history: history, random: Random(7));
      final b = drawDrill(papers: [physics], subject: 'physics', count: 7, history: history, random: Random(7));
      expect([for (final d in a) d.question.id], [for (final d in b) d.question.id]); // a seed gives one order
    });

    test('a short drill takes the never answered first', () {
      final history = {for (var i = 1; i <= 5; i++) ('P_2025-26', 'p$i'): LastOutcome.wrong};
      final drawn = drawDrill(papers: [physics], subject: 'physics', count: 2, history: history, random: Random(3));
      expect({for (final d in drawn) d.question.id}, {'p6', 'p7'});
    });

    test('the same question id in another paper is another question', () {
      final other = ExamPaper.parse(
        paperText(noteCode: 'Q_2025-26', questions: [('p1', 'physics', 'A', false, false)]),
      );
      final drawn = drawDrill(
        papers: [physics, other],
        subject: 'physics',
        count: 30,
        history: {('P_2025-26', 'p1'): LastOutcome.right},
        random: Random(1),
      );
      expect(drawn, hasLength(8));
      expect(drawn.last.noteCode, 'P_2025-26'); // only that paper's p1 was answered right
    });
  });

  group('what was last answered', () {
    test('the latest attempt that answered a question decides; a blank or skip never does', () {
      final last = lastOutcomes([
        PastAttempt(paper: paper, answers: const {'q1': 'B', 'q2': 'B'}, at: t0),
        PastAttempt(paper: paper, answers: const {'q1': 'A', 'q2': null}, at: t0.add(const Duration(days: 1))),
      ], rules);
      expect(last[('TEST_2025-26', 'q1')], LastOutcome.right); // wrong, then right
      expect(last[('TEST_2025-26', 'q2')], LastOutcome.right); // right, then skipped: still right
      expect(last.containsKey(('TEST_2025-26', 'q3')), isFalse);
    });

    test('in time order, whatever order they come in', () {
      final last = lastOutcomes([
        PastAttempt(paper: paper, answers: const {'q1': 'B'}, at: t0.add(const Duration(days: 2))),
        PastAttempt(paper: paper, answers: const {'q1': 'A'}, at: t0),
      ], rules);
      expect(last[('TEST_2025-26', 'q1')], LastOutcome.wrong);
    });

    test('a held question answered is neither right nor wrong', () {
      final last = lastOutcomes([
        PastAttempt(paper: paper, answers: const {'q4': 'D'}, at: t0),
      ], rules);
      expect(last, isEmpty);
    });
  });

  test("a drill answer's outcome is the engine's", () {
    final q1 = DrillQuestion(paper: paper, question: paper.questions.first);
    expect(drillOutcome(q1, 'A', rules), Outcome.right);
    expect(drillOutcome(q1, 'C', rules), Outcome.wrong);
    expect(drillOutcome(q1, null, rules), isNull);
  });

  group('one paper practised without a timer (F093)', () {
    test('every question a drill can ask, in the paper\'s order: never a held one or a bonus without a key', () {
      expect(paperDrill(paper).map((q) => q.question.id), ['q1', 'q2', 'q3']);
      expect(paperDrill(paper).every((q) => q.noteCode == paper.noteCode), isTrue);
    });

    test('a paper with nothing to ask: none (a ranked paper comes without answers)', () {
      final held = ExamPaper.parse(paperText(questions: [('q1', 'physics', 'A', true, false)]));
      expect(paperDrill(held), isEmpty);
    });

    test('the order is the paper\'s, not the subjects\'', () {
      final mixed = ExamPaper.parse(
        paperText(
          questions: [
            ('q1', 'math', 'A', false, false),
            ('q2', 'physics', 'B', false, false),
            ('q3', 'math', 'C', false, false),
          ],
        ),
      );
      expect(paperDrill(mixed).map((q) => q.question.id), ['q1', 'q2', 'q3']);
    });
  });

  test('a question shown but never scored is never drilled (F106)', () {
    final data = jsonDecode(paperText()) as Map<String, Object?>;
    ((data['questions']! as List).first as Map<String, Object?>)['not_scored'] = 'blank_option';
    final paper = ExamPaper.parse(jsonEncode(data));
    expect(drillable(paper.questions.first), isFalse);
    expect(drillable(paper.questions[1]), isTrue);
  });
}
