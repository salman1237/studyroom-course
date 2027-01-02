// F037: reading a bundle for the exam (the grading mapping of D-029).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/domain/grading.dart';
import 'package:studyroom_course/features/exam/domain/exam_paper.dart';

import '../../helpers/exam_fakes.dart';

void main() {
  final rules = GradingRules.fromJson(
    jsonDecode(File('assets/grading/rules.json').readAsStringSync()) as Map<String, Object?>,
  );

  group('the real demo bundles', () {
    final files = Directory('assets/demo').listSync().whereType<File>().where((f) => f.path.endsWith('.json')).toList()
      ..sort((a, b) => a.path.compareTo(b.path));

    test('there are four', () => expect(files, hasLength(4)));

    for (final f in files) {
      test('${f.uri.pathSegments.last}: every question read as the bundle says, and gradable', () {
        final text = f.readAsStringSync();
        final json = jsonDecode(text) as Map<String, Object?>;
        final items = (json['questions']! as List).cast<Map<String, Object?>>();
        final paper = ExamPaper.parse(text)..checkGradable(rules);
        expect((paper.noteCode, paper.release, paper.language), (json['note_code'], json['release'], json['language']));
        expect(paper.durationMin, json['duration_min']);
        expect(paper.negativeMarking.format(2), (json['negative_marking']! as num).toStringAsFixed(2));
        expect(paper.questions, hasLength(items.length));
        for (var i = 0; i < items.length; i++) {
          final q = paper.questions[i];
          final j = items[i];
          expect((q.id, q.num, q.subject, q.answer, q.held), (j['id'], j['num'], j['subject'], j['answer'], j['held']));
          expect(q.bonus, j['bonus_reason'] != null);
          expect(q.json, j);
        }
        expect(paper.heldCount, items.where((j) => j['held'] == true).length);
      });
    }

    test('the test is named by university, unit and session, whatever set or language follows', () {
      for (final (code, name) in [
        ('DU_A_2025-26', 'DU A 2025-26'),
        ('DU_A_2025-26_EN', 'DU A 2025-26'),
        ('JU_A_2024-25_S2', 'JU A 2024-25'),
        ('RU_B_2020-21_G1', 'RU B 2020-21'),
        ('DU_C_2024-25_CANCELLED', 'DU C 2024-25'),
      ]) {
        expect(ExamPaper.parse(paperText(noteCode: code)).testName, name);
      }
    });

    test('DU_A_2025-26 has 6 held questions and −0.25', () {
      final paper = ExamPaper.parse(File('assets/demo/DU_A_2025-26@v2-2026-12-13.json').readAsStringSync());
      expect(paper.questions.where((q) => q.held), hasLength(6));
      expect(paper.negativeMarking.format(2), '0.25');
      expect(paper.durationMin, 45);
    });
  });

  group('refused', () {
    void refuses(String text, String why) =>
        expect(() => ExamPaper.parse(text), throwsA(isA<ExamPaperError>()), reason: why);

    Map<String, Object?> base() => jsonDecode(paperText()) as Map<String, Object?>;
    String edit(void Function(Map<String, Object?> j) change) {
      final j = base();
      change(j);
      return jsonEncode(j);
    }

    String editQ(void Function(Map<String, Object?> q) change) =>
        edit((j) => change((j['questions']! as List).first as Map<String, Object?>));

    test('not JSON, not an object', () {
      refuses('{', 'not JSON');
      refuses('[]', 'not an object');
    });

    test('paper fields', () {
      refuses(edit((j) => j.remove('note_code')), 'note_code');
      refuses(edit((j) => j['release'] = ''), 'release');
      refuses(edit((j) => j['language'] = 'fr'), 'language');
      refuses(edit((j) => j['duration_min'] = 0), 'duration 0');
      refuses(edit((j) => j['duration_min'] = '45'), 'duration as text');
      refuses(edit((j) => j['questions'] = []), 'no questions');
      refuses(edit((j) => j['negative_marking'] = -0.25), 'negative marking below 0');
      refuses(edit((j) => j['negative_marking'] = '0.25'), 'negative marking as text');
      refuses(edit((j) => j['negative_marking'] = 1e-7), 'a number with no plain decimal text');
    });

    test('question fields', () {
      refuses(editQ((q) => q['id'] = 7), 'id');
      refuses(editQ((q) => q['num'] = '1'), 'num');
      refuses(editQ((q) => q['subject'] = ''), 'subject');
      refuses(editQ((q) => q.remove('held')), 'held missing');
      refuses(editQ((q) => q['answer'] = 'E'), 'answer outside A-D');
      // F104: several right options must be two or more distinct A-D with the answer among them
      refuses(editQ((q) => q['accepted'] = [q['answer']]), 'accepted with one option');
      refuses(editQ((q) => q['accepted'] = [q['answer'], q['answer']]), 'accepted repeating an option');
      refuses(editQ((q) => q['accepted'] = [q['answer'], 'E']), 'accepted outside A-D');
      refuses(editQ((q) => q['accepted'] = ['A', 'B', 'C', 'D']..remove(q['answer'])), 'accepted without the answer');
      refuses(editQ((q) => q['accepted'] = 'A,B'), 'accepted not a list');
      refuses(editQ((q) => (q['options']! as Map).remove('D')), 'an option missing');
      // F105: A-D or A-E only, and E is a key only on a five-option question
      refuses(editQ((q) => (q['options']! as Map)['F'] = (q['options']! as Map)['A']), 'an option F');
      refuses(editQ((q) => (q['options']! as Map)['E'] = (q['options']! as Map).remove('D')), 'option E without D');
      refuses(editQ((q) => q['answer'] = 'E'), 'key E on a four-option question');
      refuses(editQ((q) => q['not_scored'] = 'because'), 'an unknown not-scored reason (F106)');
      refuses(editQ((q) => q.remove('stem')), 'no stem');
      refuses(editQ((q) => q['stem'] = 'plain text'), 'a stem that is not a rich field');
      refuses(editQ((q) => (q['options']! as Map)['B'] = {'html': 'B'}), 'an option without latex_ok');
      refuses(editQ((q) => (q['options']! as Map)['C'] = null), 'a blank option');
      refuses(
        paperText(questions: [('q1', 'physics', 'A', false, false), ('q1', 'math', 'B', false, false)]),
        'the same id twice',
      );
    });

    test('a scorable question without a key, or marks finer than the rules, cannot be graded', () {
      final noKey = ExamPaper.parse(paperText(questions: [('q1', 'physics', null, false, false)]));
      expect(() => noKey.checkGradable(rules), throwsA(isA<ExamPaperError>()));
      final fine = ExamPaper.parse(paperText(negativeMarking: 0.125));
      expect(() => fine.checkGradable(rules), throwsA(isA<ExamPaperError>()));
      ExamPaper.parse(paperText(questions: [('q1', 'physics', null, true, false)])).checkGradable(rules); // held
      ExamPaper.parse(paperText(questions: [('q1', 'physics', null, false, true)])).checkGradable(rules); // bonus
      ExamPaper.parse(paperText(negativeMarking: 0)).checkGradable(rules);
    });
  });

  group('several right options (F104)', () {
    Map<String, Object?> j() => jsonDecode(paperText()) as Map<String, Object?>;

    test('accepted is read, graded and asked by isRight', () {
      final data = j();
      final first = (data['questions']! as List).first as Map<String, Object?>;
      final answer = first['answer']! as String;
      final other = ['A', 'B', 'C', 'D'].firstWhere((c) => c != answer);
      final wrong = ['A', 'B', 'C', 'D'].firstWhere((c) => c != answer && c != other);
      first['accepted'] = [answer, other];
      final paper = ExamPaper.parse(jsonEncode(data))..checkGradable(rules);
      final q = paper.questions.first;
      expect(q.accepted, [answer, other]);
      expect((q.isRight(answer), q.isRight(other), q.isRight(wrong)), (true, true, false));
      expect(q.graded.accepted, [answer, other]);
      expect(paper.grade({q.id: other}, rules).outcomes[q.id], Outcome.right);
      expect(paper.grade({q.id: wrong}, rules).outcomes[q.id], Outcome.wrong);
      expect(paper.questions.skip(1).every((x) => x.accepted.isEmpty), isTrue);
    });
  });

  group('five options (F105)', () {
    test('a question with option E is read with its five options and grades E', () {
      final data = jsonDecode(paperText()) as Map<String, Object?>;
      final first = (data['questions']! as List).first as Map<String, Object?>;
      final options = first['options']! as Map<String, Object?>;
      options['E'] = options['A'];
      first['answer'] = 'E';
      final paper = ExamPaper.parse(jsonEncode(data))..checkGradable(rules);
      final q = paper.questions.first;
      expect(q.options, ['A', 'B', 'C', 'D', 'E']);
      expect(q.graded.options, ['A', 'B', 'C', 'D', 'E']);
      expect(paper.grade({q.id: 'E'}, rules).outcomes[q.id], Outcome.right);
      expect(paper.questions.skip(1).every((x) => x.options.length == 4), isTrue);
      expect(() => paper.grade({paper.questions[1].id: 'E'}, rules), throwsA(isA<GradingError>()));
    });
  });

  group('shown but never scored (F106)', () {
    test('a not-scored question is held for marking and keeps its reason; the source key is kept', () {
      final data = jsonDecode(paperText()) as Map<String, Object?>;
      final first = (data['questions']! as List).first as Map<String, Object?>;
      first['not_scored'] = 'figure_missing';
      final paper = ExamPaper.parse(jsonEncode(data))..checkGradable(rules);
      final q = paper.questions.first;
      expect((q.held, q.notScored, q.answer), (true, 'figure_missing', first['answer']));
      final graded = paper.grade({q.id: q.answer}, rules);
      expect(graded.outcomes[q.id], Outcome.held);
      expect(graded.scoredTotal, paper.questions.length - paper.heldCount);
      expect(paper.questions.skip(1).every((x) => x.notScored == null), isTrue);
    });
  });
}
