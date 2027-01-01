// F034: the Dart grading engine passes every case in assets/grading/golden_cases.json with the same outputs as the
// Python engine (apps/backend/app/domain/grading.py), refuses the same inputs, and reads every rule value.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/domain/exact.dart';
import 'package:studyroom_course/domain/grading.dart';
import 'package:studyroom_course/domain/readiness.dart';

Map<String, Object?> readJson(String path) => jsonDecode(File(path).readAsStringSync()) as Map<String, Object?>;

final rulesData = readJson('assets/grading/rules.json');
final golden = readJson('assets/grading/golden_cases.json');
final rules = GradingRules.fromJson(rulesData);
final readinessRules = ReadinessRules.fromJson(rulesData);

Exact d(String text) => Exact.tryParse(text)!;

GradedQuestion q(
  String id, {
  String subject = 'physics',
  String? answer = 'A',
  bool held = false,
  bool bonus = false,
}) => GradedQuestion(id: id, subject: subject, answer: answer, held: held, bonus: bonus);

GradedQuestion fromJson(Map<String, Object?> j) => GradedQuestion(
  id: j['id']! as String,
  subject: j['subject']! as String,
  answer: j['answer'] as String?,
  held: j['held']! as bool,
  bonus: j['bonus']! as bool,
  accepted: [...?(j['accepted'] as List?)?.cast<String>()],
  options: (j['options'] as List?)?.cast<String>() ?? fourOptions,
);

Matcher refused(String containing) =>
    throwsA(isA<GradingError>().having((e) => e.message, 'message', contains(containing)));

void main() {
  group('golden cases (the same file as the Python engine)', () {
    final cases = (golden['grading']! as List).cast<Map<String, Object?>>();
    test('there are 24 grading and 4 readiness cases', () {
      expect(cases, hasLength(24));
      expect(golden['readiness'], hasLength(4));
    });

    for (final c in cases) {
      test('${c['id']}: ${c['description']}', () {
        final input = c['input']! as Map<String, Object?>;
        final questions = [for (final j in (input['questions']! as List).cast<Map<String, Object?>>()) fromJson(j)];
        final answers = (input['answers']! as Map<String, Object?>).cast<String, String?>();
        final own = input['mark_per_correct'] as String?;
        final result = grade(
          questions,
          answers,
          d(input['negative_marking']! as String),
          rules,
          markPerCorrect: own == null ? null : d(own),
        );
        final expected = c['expected']! as Map<String, Object?>;
        expect(result.toJson(), expected);
        final keyless = input['questions']! as List;
        final bonusOnly = keyless
            .cast<Map<String, Object?>>()
            .where((j) => j['bonus'] == true && j['answer'] == null && j['held'] != true)
            .length;
        final n = result.counts;
        expect(n.right + n.wrong + n.blank + n.held + bonusOnly, questions.length);
        // and the subjects in the same order (first appearance), which Map equality ignores
        expect(result.bySubject.keys, (expected['by_subject']! as Map).keys);
      });
    }

    test("a paper's own mark per right answer that can't be marked exactly is refused (F115)", () {
      for (final bad in ['0', '-1', '1.255']) {
        expect(() => grade([q('a')], const {}, d('0.25'), rules, markPerCorrect: d(bad)), refused('mark_per_correct'));
      }
    });

    for (final c in (golden['readiness']! as List).cast<Map<String, Object?>>()) {
      test('${c['id']}: ${c['description']}', () {
        final input = c['input']! as Map<String, Object?>;
        final mocks = [for (final p in (input['mock_percents_oldest_first']! as List).cast<String>()) d(p)];
        final got = readiness(
          mocks,
          d(input['coverage_percent']! as String),
          input['minutes_last_7_days']! as int,
          readinessRules,
        );
        expect(got, c['expected']);
      });
    }
  });

  group('per question', () {
    test('outcomes per id, and right + wrong + blank + held + bonus only == questions', () {
      final qs = [q('a'), q('b'), q('c'), q('d', held: true), q('e', bonus: true), q('f', bonus: true, answer: null)];
      final r = grade(qs, {'a': 'A', 'b': 'C', 'd': 'A', 'e': 'B', 'f': 'A'}, d('0.25'), rules);
      expect(r.outcomes, {
        'a': Outcome.right,
        'b': Outcome.wrong,
        'c': Outcome.blank,
        'd': Outcome.held,
        'e': Outcome.wrong, // a bonus question with a key counts by the student's choice, marked bonus_mark
        'f': Outcome.bonus, // no key: bonus only, never right, wrong or blank (Q-14, F078)
      });
      final c = r.counts;
      expect((c.right, c.wrong, c.blank, c.bonus, c.held), (1, 2, 1, 2, 1));
      expect(c.right + c.wrong + c.blank + c.held + 1, qs.length); // + the bonus-only question
      expect(r.markText, '2.75'); // 1 - 0.25 + 0 + 1 + 1
    });

    test('a question missing from the answers is blank; null is blank', () {
      final r = grade([q('a'), q('b')], {'a': null}, d('0.25'), rules);
      expect(r.counts.blank, 2);
      expect(r.markText, '0.00');
    });

    test('a mark is never "-0.00" and percent is clamped at the floor', () {
      final r = grade([q('a'), q('b')], {'a': 'B'}, d('0.25'), rules);
      expect((r.markText, r.percentText), ('-0.25', '0.0'));
      expect(Exact.zero.format(2), '0.00');
      expect((-Exact.zero).format(2), '0.00');
      expect(() => d('0.125').format(2), throwsArgumentError); // format never rounds silently
    });

    test('no questions grades to zero', () {
      final r = grade([], {}, d('0.25'), rules);
      expect((r.markText, r.percentText, r.scoredTotal), ('0.00', '0.0', 0));
      expect(r.bySubject, isEmpty);
    });

    test('percent is exact and rounds half-up (the Python table)', () {
      for (final (right, total, percent) in [
        (1, 8, '12.5'),
        (1, 3, '33.3'),
        (2, 3, '66.7'),
        (1, 6, '16.7'),
        (5, 7, '71.4'),
        (1, 16, '6.3'),
        (3, 16, '18.8'),
      ]) {
        final qs = [for (var i = 0; i < total; i++) q('q$i')];
        final answers = {for (var i = 0; i < right; i++) 'q$i': 'A'};
        expect(grade(qs, answers, d('0.25'), rules).percentText, percent, reason: '$right/$total');
      }
    });

    test('a subject with only held questions is listed with nothing scored', () {
      final r = grade([q('a', subject: 'math', held: true), q('b')], {'b': 'A'}, d('0.25'), rules);
      expect(r.bySubject.keys, ['math', 'physics']);
      expect(r.bySubject['math']!.toJson(), {'mark': '0.00', 'percent': '0.0', 'right': 0, 'wrong': 0, 'blank': 0});
    });
  });

  group('refuses what it cannot grade', () {
    test('bad questions and answers', () {
      expect(() => grade([q('a'), q('a')], {}, d('0.25'), rules), refused('appears twice'));
      expect(() => grade([q('a', answer: null)], {}, d('0.25'), rules), refused('no answer key'));
      expect(() => grade([q('a', answer: 'E')], {}, d('0.25'), rules), refused('not one of A-D'));
      expect(() => grade([q('a')], {'z': 'A'}, d('0.25'), rules), refused('unknown question'));
      expect(() => grade([q('a')], {'a': 'a'}, d('0.25'), rules), refused('not one of A-D or null'));
    });

    test('negative marking below zero or more precise than mark_decimals', () {
      expect(() => grade([q('a')], {}, d('-0.25'), rules), refused('>= 0'));
      expect(() => grade([q('a')], {}, d('0.125'), rules), refused('decimal places'));
      expect(grade([q('a')], {'a': 'B'}, d('0.250'), rules).markText, '-0.25'); // trailing zeros are fine
    });

    test('a negative marking from a double is never trusted: only its text', () {
      expect(Exact.tryParse(0.2), isNull);
      expect(Exact.tryParse('0.2'), d('0.2'));
      // Only plain ASCII decimals: strings that only Python's Decimal accepts are refused here, never mis-read.
      for (final bad in ['', '.5', '5.', '1e-1', '1E-1', '1_0', '১', 'NaN', '0.2.1', ' 0.2', '0,2']) {
        expect(Exact.tryParse(bad), isNull, reason: bad);
      }
    });

    Map<String, Object?> rulesWith(Map<String, Object?> changes) => {...rulesData, ...changes};

    test('rules the engine does not implement', () {
      expect(() => GradingRules.fromJson(rulesWith({'new_rule': '1'})), refused('does not implement'));
      expect(() => GradingRules.fromJson(rulesWith({'schema': 'studyroom.grading/2'})), refused('schema'));
      expect(
        () => GradingRules.fromJson(
          rulesWith({
            'precedence': ['bonus', 'held', 'blank', 'right', 'wrong'],
          }),
        ),
        refused('precedence'),
      );
      expect(() => GradingRules.fromJson(rulesWith({'precedence': 'held'})), refused('precedence'));
      expect(
        () => GradingRules.fromJson(
          rulesWith({
            'precedence': ['held', 'bonus', 'blank', 'right', 'wrong', 'extra'],
          }),
        ),
        refused('precedence'),
      );
      expect(() => GradingRules.fromJson(rulesWith({'rounding': 'half_even'})), refused('rounding'));
      expect(() => GradingRules.fromJson(rulesWith({'bonus_without_key': 'by_choice'})), refused('bonus_without_key'));
      expect(() => GradingRules.fromJson(rulesWith({'bonus_without_key': null})), refused('bonus_without_key'));
      expect(() => GradingRules.fromJson(rulesWith({'negative_marking': '0.25'})), refused('from_bundle'));
    });

    test('rule values that are not exact decimals, out of range, or too precise', () {
      expect(() => GradingRules.fromJson(rulesWith({'mark_per_correct': 1})), refused('decimal string'));
      expect(() => GradingRules.fromJson(rulesWith({'mark_per_correct': 1.0})), refused('decimal string'));
      expect(() => GradingRules.fromJson(rulesWith({'bonus_mark': 'one'})), refused('not a decimal'));
      expect(() => GradingRules.fromJson(rulesWith({'blank_mark': '0.001'})), refused('decimal places'));
      expect(() => GradingRules.fromJson(rulesWith({'percent_floor': '-1'})), refused('percent_floor'));
      expect(() => GradingRules.fromJson(rulesWith({'mark_decimals': 7})), refused('0-6'));
      expect(() => GradingRules.fromJson(rulesWith({'percent_decimals': 1.0})), refused('0-6'));
      expect(() => GradingRules.fromJson(rulesWith({'mark_decimals': true})), refused('0-6'));
    });

    Map<String, Object?> readinessWith(Map<String, Object?> changes) => {
      'readiness': {...(rulesData['readiness']! as Map<String, Object?>), ...changes},
    };

    test('readiness rules', () {
      expect(() => ReadinessRules.fromJson({}), refused("no 'readiness'"));
      expect(() => ReadinessRules.fromJson(readinessWith({'extra': 1})), refused('does not implement'));
      expect(() => ReadinessRules.fromJson(readinessWith({'rounding': 'down'})), refused('rounding'));
      expect(
        () => ReadinessRules.fromJson(
          readinessWith({
            'weights': {'accuracy': '0.6', 'coverage': '0.4'},
          }),
        ),
        refused('exactly'),
      );
      expect(
        () => ReadinessRules.fromJson(
          readinessWith({
            'weights': {'accuracy': '0.6', 'coverage': '0.3', 'consistency': '0.2'},
          }),
        ),
        refused('sum to 1'),
      );
      expect(
        () => ReadinessRules.fromJson(
          readinessWith({
            'weights': {'accuracy': '1.1', 'coverage': '-0.1', 'consistency': '0'},
          }),
        ),
        refused('>= 0'),
      );
      expect(() => ReadinessRules.fromJson(readinessWith({'last_mocks': 0})), refused('positive integer'));
      expect(() => ReadinessRules.fromJson(readinessWith({'last_mocks': 3.0})), refused('positive integer'));
      expect(() => ReadinessRules.fromJson(readinessWith({'null_until_first_mock': 1})), refused('true or false'));
    });

    test('readiness inputs out of range', () {
      expect(() => readiness([d('101')], d('0'), 0, readinessRules), refused('0-100'));
      expect(() => readiness([d('50')], d('-1'), 0, readinessRules), refused('0-100'));
      expect(() => readiness([d('50')], d('0'), -1, readinessRules), refused('>= 0'));
    });
  });

  group('every rule value is read from rules.json', () {
    final other = GradingRules.fromJson({
      ...rulesData,
      'mark_per_correct': '1.5',
      'bonus_mark': '2',
      'blank_mark': '0.5',
      'percent_floor': '10',
      'mark_decimals': 3,
      'percent_decimals': 0,
    });

    test('marks, places and percent (same numbers as the Python test)', () {
      final qs = [q('a'), q('b'), q('c'), q('d', bonus: true), q('e', held: true)];
      final r = grade(qs, {'a': 'A', 'b': 'B', 'd': 'C', 'e': 'A'}, d('0.25'), other);
      // a right +1.5, b wrong -0.25, c blank +0.5, d bonus +2, e held: 3.75 over 4 scored → 93.75% → "94"
      expect((r.markText, r.percentText, r.scoredTotal), ('3.750', '94', 4));
      expect(r.bySubject['physics']!.markText, '3.750');
    });

    test('the percent floor and places', () {
      final low = grade([q('a')], {'a': 'B'}, d('0.25'), other);
      expect((low.markText, low.percentText), ('-0.250', '10'));
      final allHeld = grade([q('a', held: true)], {}, d('0.25'), other);
      expect((allHeld.markText, allHeld.percentText), ('0.000', '0'));
    });

    test('readiness weights, last_mocks, minutes and null_until_first_mock', () {
      final otherReadiness = ReadinessRules.fromJson({
        'readiness': {
          'weights': {'accuracy': '0.5', 'coverage': '0.25', 'consistency': '0.25'},
          'last_mocks': 2,
          'minutes_for_full_consistency': 600,
          'rounding': 'half_up',
          'null_until_first_mock': false,
        },
      });
      // last 2 of [10, 60, 80] → A=70; C=40; S=300/600 → 50: 35 + 10 + 12.5 = 57.5 → 58
      expect(readiness([d('10'), d('60'), d('80')], d('40'), 300, otherReadiness), 58);
      // no mocks → A=0: 0 + 10 + 12.5 = 22.5 → 23, not null
      expect(readiness([], d('40'), 300, otherReadiness), 23);
    });
  });

  group('half-up on exact values (no float)', () {
    test('x.x5 rounds up where a double would round down', () {
      // 1.005 is 1.00499999… as a double; exact half-up gives 1.01
      expect(d('1.005').halfUp(2).format(2), '1.01');
      expect(d('2.675').halfUp(2).format(2), '2.68');
      expect((Exact.integer(2) / Exact.integer(3) * Exact.hundred).halfUp(1).format(1), '66.7');
      expect(d('0.05').halfUp(1).format(1), '0.1');
    });

    test('readiness 70.25… → 70 (the API_Design example); 0.5 → 1', () {
      // A 63.2, C 100, 70 minutes: 37.92 + 30 + 2.333… = 70.25…
      expect(readiness([d('63.2')], d('100'), 70, readinessRules), 70);
      // 0.6*0.5 + 0.3*0 + 0.1*2 = 0.5 → 1 (banker's rounding would give 0)
      expect(readiness([d('0.5')], Exact.zero, 6, readinessRules), 1);
    });
  });

  group('the real demo bundles', () {
    final files = Directory('assets/demo').listSync().whereType<File>().where((f) => f.path.endsWith('.json')).toList();

    test('there are demo bundles to grade', () => expect(files, isNotEmpty));

    for (final file in files) {
      test('${file.uri.pathSegments.last}: all right = number scored; all blank = 0; held never scored', () {
        final bundle = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
        final items = (bundle['questions']! as List).cast<Map<String, Object?>>();
        final qs = [
          for (final j in items)
            GradedQuestion(
              id: j['id']! as String,
              subject: j['subject']! as String,
              answer: j['answer'] as String?,
              held: j['held']! as bool,
              bonus: j['bonus_reason'] != null,
              accepted: [...?(j['accepted'] as List?)?.cast<String>()],
              options: (j['options']! as Map).keys.cast<String>().toList(),
            ),
        ];
        final negative = d('${bundle['negative_marking']}'); // the JSON number's text, never its binary value
        final scorable = qs.where((x) => !x.held).length;
        final allRight = grade(qs, {for (final x in qs) x.id: x.answer ?? 'A'}, negative, rules);
        expect(allRight.markText, Exact.integer(scorable).format(2));
        expect(allRight.percentText, '100.0');
        expect(allRight.counts.held, qs.where((x) => x.held).length);
        final allBlank = grade(qs, {}, negative, rules);
        expect(allBlank.markText, Exact.integer(qs.where((x) => !x.held && x.bonus).length).format(2));
      });
    }
  });

  group('several listed options (F104)', () {
    GradedQuestion several(List<String> accepted, {String? answer = 'A', bool bonus = false}) =>
        GradedQuestion(id: 'a', subject: 'physics', answer: answer, held: false, bonus: bonus, accepted: accepted);

    for (final (choice, outcome) in [
      ('A', Outcome.right),
      ('B', Outcome.right),
      ('D', Outcome.right),
      ('C', Outcome.wrong),
      (null, Outcome.blank),
    ]) {
      test('$choice → $outcome', () {
        final result = grade(
          [
            several(['A', 'B', 'D']),
          ],
          {'a': choice},
          d('0.25'),
          rules,
        );
        expect(result.outcomes['a'], outcome);
      });
    }

    for (final (accepted, answer, bonus, problem) in [
      (['A'], 'A', false, 'at least two'),
      (['A', 'A'], 'A', false, 'repeats'),
      (['A', 'E'], 'A', false, 'not one of A-D'),
      (['B', 'C'], 'A', false, 'does not list its answer'),
      (['A', 'B'], null, true, 'does not list its answer'),
    ]) {
      test('refuses accepted $accepted with answer $answer: $problem', () {
        expect(() => grade([several(accepted, answer: answer, bonus: bonus)], {}, d('0.25'), rules), refused(problem));
      });
    }

    test('rules without multiple_keys are refused', () {
      final data = Map<String, Object?>.of(rulesData)..remove('multiple_keys');
      expect(() => GradingRules.fromJson(data), refused('multiple_keys'));
    });
  });

  group('five options (F105)', () {
    test('E is a choice on a five-option question only', () {
      final five = GradedQuestion(
        id: 'a',
        subject: 'math',
        answer: 'E',
        held: false,
        bonus: false,
        options: fiveOptions,
      );
      expect(grade([five], {'a': 'E'}, d('0.25'), rules).outcomes['a'], Outcome.right);
      expect(() => grade([q('b')], {'b': 'E'}, d('0.25'), rules), refused('E for b is not one of A-D'));
    });

    for (final (options, answer, accepted, problem) in [
      (['A', 'B', 'C'], 'A', <String>[], 'options must be A-D or A-E'),
      (['A', 'B', 'C', 'D', 'F'], 'A', <String>[], 'options must be A-D or A-E'),
      (fourOptions, 'E', <String>[], 'not one of A-D'),
      (fourOptions, 'A', ['A', 'E'], 'not one of'),
    ]) {
      test('refuses options $options, answer $answer, accepted $accepted', () {
        final bad = GradedQuestion(
          id: 'a',
          subject: 'math',
          answer: answer,
          held: false,
          bonus: false,
          accepted: accepted,
          options: options,
        );
        expect(() => grade([bad], {}, d('0.25'), rules), refused(problem));
      });
    }

    test('several keys may include E on a five-option question', () {
      final five = GradedQuestion(
        id: 'a',
        subject: 'math',
        answer: 'D',
        held: false,
        bonus: false,
        accepted: ['D', 'E'],
        options: fiveOptions,
      );
      expect(grade([five], {'a': 'E'}, d('0.25'), rules).outcomes['a'], Outcome.right);
    });
  });
}
