// F115: the RU and GST papers of our own file, as the app will download them: each opens, is marked as its exam was
// (RU 1.25 per right answer, 100 marks), and shows nothing unreadable as a scored question.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/domain/exact.dart';
import 'package:studyroom_course/domain/grading.dart';
import 'package:studyroom_course/features/exam/domain/exam_paper.dart';
import 'package:studyroom_course/features/result/domain/attempt_result.dart';

import '../../helpers/exam_fakes.dart';

void main() {
  final rules = GradingRules.fromJson(
    jsonDecode(File('assets/grading/rules.json').readAsStringSync()) as Map<String, Object?>,
  );
  final files = Directory('../../content/file_papers').listSync().whereType<File>().toList()
    ..sort((a, b) => a.path.compareTo(b.path));

  test('there are twelve', () => expect(files, hasLength(12)));

  for (final file in files) {
    final name = file.uri.pathSegments.last;
    test('$name opens and is marked as its exam was', () {
      final paper = ExamPaper.parse(file.readAsStringSync())..checkGradable(rules);
      final ru = paper.noteCode.startsWith('RU_');
      expect(paper.markPerCorrect, ru ? Exact.tryParse('1.25') : isNull);
      expect(paper.rulesSourceIn('bn'), ru ? isNotEmpty : isNull);
      expect(paper.questions.length * (ru ? 1.25 : 1), 100);
      final scored = [
        for (final q in paper.questions)
          if (!q.held) q,
      ];
      final result = paper.grade({for (final q in scored) q.id: q.answer}, rules);
      expect(result.percentText, '100.0');
      final shown = AttemptResult.fromJson({...result.toJson(), 'time_taken_seconds': 60});
      expect(shown.markValue, shown.outOf);
      // Per wrong answer: RU took off 0.20 in 2020-21, every other paper here 0.25 (F122).
      final off = Exact.tryParse(name.startsWith('RU_') && name.contains('_2020-21_') ? '0.20' : '0.25');
      expect(paper.negativeMarking, off);
      for (final q in scored) {
        expect(jsonEncode([q.json['stem'], q.json['options']]), isNot(contains('[?]')), reason: '$name ${q.num}');
      }
    });
  }

  test("a paper's own mark that can't be read refuses the paper", () {
    final json = jsonDecode(paperText()) as Map<String, Object?>;
    expect(ExamPaper.parse(jsonEncode(json)).markPerCorrect, isNull);
    for (final bad in <Object>['1.25', 0, -1, true]) {
      expect(() => ExamPaper.parse(jsonEncode({...json, 'mark_per_correct': bad})), throwsA(isA<ExamPaperError>()));
    }
  });
}
