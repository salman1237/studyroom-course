// F053: which questions "Fix my mistakes" offers (FR-6.2, Q-28). Graded by the result's engine; no Flutter.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/domain/grading.dart';
import 'package:studyroom_course/features/exam/domain/exam_paper.dart';
import 'package:studyroom_course/features/mistakes/domain/mistakes.dart';
import 'package:studyroom_course/features/practice/domain/drill.dart';

import '../../helpers/exam_fakes.dart';

void main() {
  final rules = GradingRules.fromJson(
    jsonDecode(File('assets/grading/rules.json').readAsStringSync()) as Map<String, Object?>,
  );
  // paperText(): q1 A, q2 B (physics); q3 C, q4 D held (chemistry); q5 bonus without a key (math).
  final paper = ExamPaper.parse(paperText(noteCode: 'P1'));
  final other = ExamPaper.parse(paperText(noteCode: 'P2'));
  final t0 = DateTime.utc(2026, 12, 24, 9);

  PastAttempt mock(Map<String, String?> answers, int minute, {ExamPaper? on}) => PastAttempt(
    paper: on ?? paper,
    answers: answers,
    at: t0.add(Duration(minutes: minute)),
    wholePaper: true,
  );
  PastAttempt drill(Map<String, String?> answers, int minute, {ExamPaper? on}) => PastAttempt(
    paper: on ?? paper,
    answers: answers,
    at: t0.add(Duration(minutes: minute)),
  );

  test('a mock: wrong and blank questions are mistakes, right ones are not; held and bonus never count', () {
    final list = mistakes([
      mock({'q1': 'B', 'q3': 'C', 'q4': 'A', 'q5': 'A'}, 0),
    ], rules); // q1 wrong, q2 blank, q3 right, q4 held, q5 bonus
    expect(list, [('P1', 'q1'), ('P1', 'q2')]);
  });

  test('an attempt the rules cannot grade neither adds nor clears a mistake', () {
    expect(
      mistakes([
        drill({'q1': 'E'}, 0),
      ], rules),
      isEmpty,
      reason: 'E is not one of A-D: a GradingError',
    );
    final list = mistakes([
      mock({'q1': 'B', 'q3': 'C'}, 0), // q1 wrong, q2 blank
      drill({'q1': 'A', 'q2': 'E'}, 10), // can't be graded: skipped, so q1 is not fixed
    ], rules);
    expect(list, [('P1', 'q1'), ('P1', 'q2')]);
  });

  test('a drill counts only the questions it asked; a skipped one is blank', () {
    final list = mistakes([
      drill({'q1': 'A', 'q2': null}, 0),
    ], rules);
    expect(list, [('P1', 'q2')], reason: 'q3 was not asked, so it is not a mistake');
  });

  test('answered right later, in any mode, a question leaves the list; got wrong again, it comes back last', () {
    final list = mistakes([
      mock({'q1': 'B', 'q3': 'A'}, 0), // q1, q2, q3 mistakes
      drill({'q1': 'A'}, 10), // q1 fixed
      drill({'q2': 'A'}, 20), // q2 wrong again: now the newest
      mock({'q1': 'A', 'q2': 'B', 'q3': 'C'}, 30, on: other), // another paper: separate questions
    ], rules);
    expect(list, [('P1', 'q3'), ('P1', 'q2')]);
    final fixed = mistakes([
      mock({'q1': 'B'}, 0),
      mock({'q1': 'A', 'q2': 'B', 'q3': 'C'}, 5),
    ], rules);
    expect(fixed, isEmpty);
  });

  test('the order is by time, whatever order the attempts are read in', () {
    final list = mistakes([
      drill({'q2': 'A'}, 20),
      drill({'q1': 'B'}, 10),
    ], rules);
    expect(list, [('P1', 'q1'), ('P1', 'q2')]);
  });

  test("each attempt is graded on its own paper: after a correction, the corrected key decides", () {
    final corrected = ExamPaper.parse(
      paperText(
        noteCode: 'P1',
        release: 'v2-test',
        questions: [
          ('q1', 'physics', 'B', false, false), // the key changed from A to B
          ('q2', 'physics', 'B', false, false),
          ('q3', 'chemistry', 'C', false, false),
          ('q4', 'chemistry', 'D', true, false),
          ('q5', 'math', null, false, true),
        ],
      ),
    );
    expect(
      mistakes([
        drill({'q1': 'B'}, 0, on: corrected),
      ], rules),
      isEmpty,
    );
    expect(
      mistakes([
        drill({'q1': 'B'}, 0),
      ], rules),
      [('P1', 'q1')],
    );
  });

  group('a session of them', () {
    test('as the papers read now: a question since held, or a set not on the phone, is left out', () {
      final nowHeld = ExamPaper.parse(
        paperText(
          noteCode: 'P1',
          release: 'v2-test',
          questions: [
            ('q1', 'physics', 'A', true, false), // held since
            ('q2', 'physics', 'B', false, false),
            ('q3', 'chemistry', 'C', false, false),
          ],
        ),
      );
      final session = mistakeQuestions([('P1', 'q1'), ('P1', 'q2'), ('GONE', 'q1')], [nowHeld]);
      expect([for (final q in session) (q.noteCode, q.question.id)], [('P1', 'q2')]);
      expect(session.single.paper.release, 'v2-test');
    });

    test('at most $mistakesPerSession, oldest first', () {
      final many = [for (var i = 0; i < 25; i++) ('P$i', 'q1')];
      final papers = [for (var i = 0; i < 25; i++) ExamPaper.parse(paperText(noteCode: 'P$i'))];
      final session = mistakeQuestions(many, papers);
      expect(session, hasLength(mistakesPerSession));
      expect(session.first.noteCode, 'P0');
      expect(mistakeQuestions(many, papers, limit: 3).map((q) => q.noteCode), ['P0', 'P1', 'P2']);
    });
  });
}
