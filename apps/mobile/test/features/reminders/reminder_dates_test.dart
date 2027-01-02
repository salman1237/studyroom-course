// F127: which of the guide's dates a reminder speaks of, and how it names them, EN and BN.
import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/features/reminders/data/reminder_facts.dart';
import 'package:studyroom_course/features/universities/domain/guide.dart';

import '../../helpers/guide_fakes.dart';

void main() {
  const today = GuideDate(2027, 1, 2);
  Map<String, Object?> named(String en, String bn) => {
    'name': {'en': en, 'bn': bn},
  };
  Map<String, Object?> gst(String id) => university(
    id,
    extra: {
      'profile': {
        'ownership': 'public',
        'category': 'general',
        'admission_test': 'gst',
        'sources': ['s1'],
      },
      'sources': [source('s1'), source('circ')],
      'units': [
        unit(
          'A',
          closes: '2027-01-15',
          exam: '2027-03-27',
          extra: named('GST Unit A (Science)', 'জিএসটি এ ইউনিট (বিজ্ঞান)'),
        ),
        unit('B', closes: '2027-01-15', exam: '2027-03-20', extra: named('GST Unit B (Humanities)', 'জিএসটি বি ইউনিট')),
      ],
    },
  );
  final guide = Guide.parse(
    guideJson([
      university(
        'DU',
        extra: {
          'sources': [source('s1'), source('circ')],
          'units': [unit('A', exam: '2026-12-12')], // over
        },
      ),
      university(
        'JU',
        extra: {
          'short_name': {'en': 'JU', 'bn': 'জাবি'},
          'sources': [source('s1'), source('circ')],
          'units': [
            unit('A', exam: '2027-01-12', extra: named('Unit A (Physics)', 'এ ইউনিট (পদার্থ)')),
            unit('D', exam: '2027-01-10', extra: named('Unit D (Biology)', 'ডি ইউনিট (জীববিজ্ঞান)')),
            unit('IBA-JU', exam: '2027-01-12'),
          ],
        },
      ),
      university(
        'KUET',
        extra: {
          'sources': [source('s1'), source('circ')],
          'units': [unit('BSC', closes: '2027-01-07', exam: '2027-01-08')],
        },
      ),
      gst('BU'),
      gst('IU'),
      gst('GSTU'),
    ]),
  ).universities;
  bool own(String? target) => reminderDates(guide, target, today).$1.first.own;
  List<String> exams(String? target) => [for (final d in reminderDates(guide, target, today).$1) '$d'];

  test("a target's own exams while it has any: the unit's, else the university's", () {
    expect(exams('JU-D-bn'), ['JU Unit D 2027-01-10']);
    expect(exams('bank:JU'), ['JU Unit D 2027-01-10', 'JU 2027-01-12'], reason: 'two units in one day: the university');
  });

  test("only the target's own unit, or a university with one test, is the student's exam for sure", () {
    expect([own('JU-D-bn'), own('bank:KUET')], [true, true]);
    expect([own('bank:JU'), own('bank:GST'), own('DU-A-bn'), own(null)], [false, false, false, false]);
  });

  test("the bank's old codes find the guide's university", () {
    expect(exams('bank:BSMRSTU'), exams('bank:GST'));
  });

  test('none of its own to come, or no target: everyone\'s, the next first', () {
    expect(exams('DU-A-bn').first, 'KUET 2027-01-08');
    expect(exams(null), exams('DU-A-bn'));
  });

  test('the GST test is one date for all its universities; its target is every one of them', () {
    expect(exams('bank:GST'), ['GST Unit B 2027-03-20', 'GST Unit A 2027-03-27']);
    expect(exams('bank:BU'), exams('bank:GST'));
  });

  test("the forms are everyone's, each once; what has closed is gone", () {
    final forms = reminderDates(guide, 'JU-D-bn', today).$2;
    expect([for (final d in forms) '$d'], ['KUET 2027-01-07', 'GST 2027-01-15']);
  });

  test('in Bangla: the Bangla short name and unit', () {
    final (own, _) = reminderDates(guide, 'JU-D-bn', today);
    expect(own.single.nameIn('bn'), 'জাবি ডি ইউনিট');
    final (_, forms) = reminderDates(guide, null, today);
    expect(forms.last.nameIn('bn'), 'জিএসটি');
  });
}
