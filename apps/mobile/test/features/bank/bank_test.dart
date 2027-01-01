// F112: the question bank as the app reads it: nothing broken or guessed is shown, an unknown "verified" is "not yet".
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/features/bank/domain/bank.dart';

import '../../helpers/bank_fakes.dart';

void main() {
  group('a question', () {
    test('read whole: options in order, the right one, where it was asked', () {
      final q = BankQuestion.tryParse(
        bankQuestionJson(
          'q1',
          language: 'bn',
          passage: 'A passage',
          asked: [
            {'university': 'DU', 'unit': 'A', 'session': '2021-22'},
            {'university': 'JU', 'unit': '', 'session': '2019-20'},
          ],
        ),
      )!;
      expect(q.options.keys, ['A', 'B', 'C', 'D']);
      expect(q.right, {'B'});
      expect((q.verified, q.language, q.passage?.html), (true, 'bn', 'A passage'));
      expect([for (final a in q.asked) '$a'], ['DU A 2021-22', 'JU 2019-20']);
    });

    test('several accepted options are all right; five options are read', () {
      expect(BankQuestion.tryParse(bankQuestionJson('q', accepted: ['B', 'D']))!.right, {'B', 'D'});
      final five = {
        for (final l in ['A', 'B', 'C', 'D', 'E']) l: rich(l),
      };
      expect(BankQuestion.tryParse(bankQuestionJson('q', answer: 'E', options: five))!.options, hasLength(5));
    });

    test('verified only when the server says true: missing or anything else is "not verified yet"', () {
      for (final value in [false, null, 'true', 1]) {
        final json = bankQuestionJson('q')..['verified'] = value;
        expect(BankQuestion.tryParse(json)!.verified, isFalse, reason: '$value');
      }
      expect(BankQuestion.tryParse(bankQuestionJson('q')..remove('verified'))!.verified, isFalse);
    });

    test('left out, never shown broken or with a guessed answer', () {
      final cases = <String, Map<String, Object?>>{
        'a key that is no option': bankQuestionJson('q', answer: 'E'),
        'an accepted one that is no option': bankQuestionJson('q', accepted: ['B', 'E']),
        'no key': bankQuestionJson('q')..['answer'] = null,
        'three options': bankQuestionJson(
          'q',
          options: {
            for (final l in ['A', 'B', 'C']) l: rich(l),
          },
        ),
        'an unknown option letter': bankQuestionJson(
          'q',
          options: {
            for (final l in ['A', 'B', 'C', 'D', 'F']) l: rich(l),
          },
        ),
        'a gap in the letters': bankQuestionJson(
          'q',
          options: {
            for (final l in ['A', 'B', 'C', 'E']) l: rich(l),
          },
        ),
        'an option that is not rich text': bankQuestionJson('q')
          ..['options'] = {'A': 'x', 'B': rich('b'), 'C': rich('c'), 'D': rich('d')},
        'no stem': bankQuestionJson('q')..['stem'] = null,
        'an unknown language': bankQuestionJson('q')..['language'] = 'hi',
      };
      for (final MapEntry(key: what, value: json) in cases.entries) {
        expect(BankQuestion.tryParse(json), isNull, reason: what);
      }
      final page = BankPage.fromJson({
        'items': [bankQuestionJson('q1'), cases['no key'], bankQuestionJson('q2')],
        'total': 40,
      });
      expect([for (final q in page.questions) q.id], ['q1', 'q2']);
      expect((page.served, page.total), (3, 40));
    });
  });

  test('a list that is not one is an error, not an empty bank', () {
    expect(() => BankUniversities.fromJson({'questions': 1}), throwsA(isA<BankShapeError>()));
    expect(() => subjectsFromJson({'items': 'x'}), throwsA(isA<BankShapeError>()));
    expect(() => BankPage.fromJson({'items': <Object?>[]}), throwsA(isA<BankShapeError>()));
  });

  test("a chapter's name: Bangla or English where the bank writes both, as it is where it writes one", () {
    for (final (name, bn, en) in [
      ('তরঙ্গ (Waves)', 'তরঙ্গ', 'Waves'),
      (
        'বাংলা সাহিত্য ও পাঠ্যবই (Bangla Literature & HSC Text)',
        'বাংলা সাহিত্য ও পাঠ্যবই',
        'Bangla Literature & HSC Text',
      ),
      (
        'English Literature & Comprehension',
        'English Literature & Comprehension',
        'English Literature & Comprehension',
      ),
      ('হিসাববিজ্ঞান: জাবেদা, খতিয়ান', 'হিসাববিজ্ঞান: জাবেদা, খতিয়ান', 'হিসাববিজ্ঞান: জাবেদা, খতিয়ান'),
      ('Vectors (2D)', 'Vectors (2D)', 'Vectors (2D)'),
    ]) {
      expect((chapterName(name, 'bn'), chapterName(name, 'en')), (bn, en), reason: name);
    }
  });

  test("every university of the bank that the admission guide has is found there, by the guide's own id", () {
    Map<String, Object?> read(File f) => jsonDecode(f.readAsStringSync()) as Map<String, Object?>;
    final bank = read(File('assets/catalog/bank_universities.json'))['universities']! as Map<String, Object?>;
    final guide = {
      for (final f in Directory('../../content/universities').listSync().whereType<File>())
        if (f.path.endsWith('.json')) read(f)['id']! as String: read(f),
    };
    // Tests of several universities, colleges and schools the guide has no page of.
    const none = {
      'ACAS', 'AFMC', 'Agri_Cluster', 'BMA', 'BSc_Nursing', 'CKRUET', 'DU_7_Colleges', 'Dental_BDS', //
      'Diploma_Nursing', 'GST', 'HEC', 'IUT', 'JGVC', 'Medical_MBBS', 'NITER', 'RSTU', 'TEC',
    };
    expect({
      for (final code in bank.keys)
        if (!guide.containsKey(guideIdOf(code))) code,
    }, none);
    String words(Object? name) =>
        ((name! as Map)['en'] as String).toLowerCase().replaceAll('&', 'and').replaceAll(RegExp(r' \(.*\)'), '');
    for (final code in bank.keys.where((c) => guideIdOf(c) != c)) {
      expect(words(guide[guideIdOf(code)]!['name']), words(bank[code]), reason: code);
    }
  });

  test('a practice: right, wrong and skipped counted by what the question accepts', () {
    final run = BankRun(
      choice: const BankChoice(),
      seed: 's',
      page: 1,
      total: 3,
      questions: [
        BankQuestion.tryParse(bankQuestionJson('q1', accepted: ['B', 'C']))!,
        bankQuestion('q2', verified: false),
        bankQuestion('q3', verified: false),
      ],
      answers: const {0: 'C', 1: 'A', 2: null},
    );
    expect([for (var i = 0; i < 3; i++) run.outcome(i)], [BankOutcome.right, BankOutcome.wrong, BankOutcome.skipped]);
    expect((run.right, run.unverified), (1, 2));
  });

  test('a question an older server serves without times_asked is never called repeated (F121)', () {
    expect(BankQuestion.tryParse(bankQuestionJson('q'))!.timesAsked, 1);
    expect(BankQuestion.tryParse(bankQuestionJson('q', timesAsked: 3))!.timesAsked, 3);
    expect(BankQuestion.tryParse(bankQuestionJson('q', timesAsked: 0))!.timesAsked, 1);
  });

  test('the address and the server write the choice the same way', () {
    expect([for (final r in BankRepeat.values) r.code], [null, 'repeated', 'once']);
    expect(
      [
        for (final code in [null, 'repeated', 'once', 'often']) BankRepeat.of(code),
      ],
      [BankRepeat.all, BankRepeat.repeated, BankRepeat.once, BankRepeat.all],
    );
  });
}
