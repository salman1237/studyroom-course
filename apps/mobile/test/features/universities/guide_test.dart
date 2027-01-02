// F076: the guide as the app reads it (defensive parsing), the list's search and filters, and the admission routine.
import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/features/universities/domain/guide.dart';

import '../../helpers/guide_fakes.dart';

Map<String, Object?> unit(
  String id, {
  String? opens,
  String? closes,
  String? exam,
  List<String> sources = const ['s1'],
  Map<String, Object?> extra = const {},
}) => {
  'id': id,
  'name': {'en': 'Unit $id', 'bn': 'ইউনিট $id'},
  'session': '2026-27',
  'application_opens': ?opens,
  'application_closes': ?closes,
  'exam_date': ?exam,
  'sources': sources,
  ...extra,
};

University one(Map<String, Object?> json) => Guide.parse(guideJson([json])).universities.single;

void main() {
  group('parsing', () {
    test('a full document: every section read, the source ids resolved', () {
      final u = one(
        university(
          'DU',
          extra: {
            'sources': [source('s1'), source('s2', title: 'Circular', checked: '2026-11-01')],
            'location': {
              'division': 'Dhaka',
              'district': 'Dhaka',
              'address': {'en': 'Shahbag, Dhaka', 'bn': 'শাহবাগ, ঢাকা'},
              'lat': 23.734,
              'lng': 90.393,
              'sources': ['s1'],
            },
            'units': [
              unit(
                'A',
                opens: '2026-11-11',
                closes: '2026-11-28',
                exam: '2026-12-12',
                sources: ['s2'],
                extra: {'seats': 1800, 'application_fee_bdt': 1000, 'circular_url': 'https://example.ac.bd/c.pdf'},
              ),
            ],
            'halls': {
              'count': 20,
              'sources': ['s1'],
            },
            'living': {
              'monthly_bdt_min': 6000,
              'monthly_bdt_max': 9000,
              'note': {'en': 'Mess', 'bn': 'মেস'},
              'sources': ['s1'],
            },
            'transport': [
              {
                'mode': 'bus',
                'origin': {'en': 'Gabtoli', 'bn': 'গাবতলী'},
                'description': {'en': 'Bus to Shahbag', 'bn': 'শাহবাগের বাস'},
                'cost_bdt_min': 40,
                'cost_bdt_max': 60,
                'sources': ['s1'],
              },
            ],
            'rankings': [
              {
                'name': 'QS',
                'year': 2026,
                'rank': '554',
                'sources': ['s1'],
              },
            ],
            'departments': {
              'items': [
                {'en': 'Physics', 'bn': 'পদার্থবিজ্ঞান'},
              ],
              'sources': ['s1'],
            },
            'future_field': {'ignored': true},
          },
        ),
      );
      expect(u.id, 'DU');
      expect(u.profile.ownership, Ownership.public);
      expect(u.profile.admissionTest, AdmissionTest.own);
      expect(u.profile.established, 1950);
      expect(u.location!.division, Division.dhaka);
      final a = u.units.single;
      expect((a.seats, a.applicationFeeBdt, a.circular.toString()), (1800, 1000, 'https://example.ac.bd/c.pdf'));
      expect(
        (a.applicationOpens, a.applicationCloses, a.examDate),
        (const GuideDate(2026, 11, 11), const GuideDate(2026, 11, 28), const GuideDate(2026, 12, 12)),
      );
      expect(u.sourcesOf(a.sources).single.title, 'Circular');
      expect(u.sourcesOf(a.sources).single.checked, const GuideDate(2026, 11, 1));
      expect(u.halls!.count, 20);
      expect((u.living!.monthlyMinBdt, u.living!.monthlyMaxBdt), (6000, 9000));
      expect(u.transport.single.mode, TravelMode.bus);
      expect(u.rankings.single.rank, '554');
      expect(u.departments!.items.single.bn, 'পদার্থবিজ্ঞান');
    });

    test('short name and admission test may be absent (F075)', () {
      final json = university('P-NSU');
      json.remove('short_name');
      (json['profile']! as Map).remove('admission_test');
      final u = one(json);
      expect(u.shortName, isNull);
      expect(u.profile.admissionTest, isNull);
      expect(u.shortOf('en'), isNull);
    });

    test('a short name equal to the name is not shown twice', () {
      final u = one(
        university(
          'XU',
          en: 'XU',
          extra: {
            'short_name': {'en': 'XU', 'bn': 'এক্সইউ'},
          },
        ),
      );
      expect(u.shortOf('en'), isNull);
      expect(u.shortOf('bn'), 'এক্সইউ');
    });

    test('a university without its name, profile, sources or a valid id is skipped; the rest stay', () {
      final noProfile = university('AU')..remove('profile');
      final noSources = university('BU')..['sources'] = <Object>[];
      final badId = university('cu');
      final noName = university('EU')..remove('name');
      final guide = Guide.parse(guideJson([noProfile, noSources, badId, noName, university('DU')]));
      expect(guide.universities.map((u) => u.id), ['DU']);
    });

    test('a profile citing no listed source is invalid: the university is skipped', () {
      final json = university('DU');
      (json['profile']! as Map)['sources'] = ['nope'];
      expect(Guide.parse(guideJson([json])).universities, isEmpty);
    });

    test('a broken optional section is left out, not the university', () {
      final u = one(
        university(
          'DU',
          extra: {
            'location': {
              'division': 'Dhaka',
              'district': 'Dhaka',
              'address': {'en': 'x', 'bn': 'y'},
              'lat': 40.0, // outside Bangladesh
              'lng': 90.0,
              'sources': ['s1'],
            },
            'halls': {'count': 3, 'sources': <Object>[]}, // no source
            'living': {
              'note': {'en': 'x'}, // no Bangla
              'sources': ['s1'],
            },
            'units': [
              unit('A', exam: '2026-02-30'), // not a date: the exam date only is dropped
              unit('B')..['session'] = '26-27', // not a session: the unit is dropped
              unit('C', opens: '2026-12-10', closes: '2026-12-01'), // a window that ends before it opens
              unit('D', sources: ['missing']),
            ],
            'transport': [
              {
                'mode': 'rocket',
                'sources': ['s1'],
              },
            ],
          },
        ),
      );
      expect(u.location, isNull);
      expect(u.halls, isNull);
      expect(u.living, isNull);
      expect(u.units.map((x) => x.id), ['A', 'C']);
      expect(u.units.first.examDate, isNull);
      expect((u.units.last.applicationOpens, u.units.last.applicationCloses), (null, null));
      expect(u.transport, isEmpty);
    });

    test(
      'impossible values are dropped: empty halls, reversed cost ranges, 0 seats, years out of range, blank text',
      () {
        final u = one(
          university(
            'DU',
            extra: {
              'profile': {
                'ownership': 'public',
                'category': 'general',
                'established': 2150,
                'sources': ['s1'],
              },
              'halls': {
                'sources': ['s1'],
              }, // no count, capacity or note
              'living': {
                'monthly_bdt_min': 9000,
                'monthly_bdt_max': 6000,
                'note': {'en': 'Mess', 'bn': 'মেস'},
                'sources': ['s1'],
              },
              'transport': [
                {
                  'mode': 'bus',
                  'origin': {'en': 'A', 'bn': 'ক'},
                  'description': {'en': 'B', 'bn': 'খ'},
                  'cost_bdt_min': 80,
                  'cost_bdt_max': 40,
                  'sources': ['s1'],
                },
                {
                  'mode': 'train',
                  'origin': {'en': '  ', 'bn': 'ক'}, // blank English
                  'description': {'en': 'B', 'bn': 'খ'},
                  'sources': ['s1'],
                },
              ],
              'rankings': [
                {
                  'name': 'Old table',
                  'year': 1999,
                  'rank': '1',
                  'sources': ['s1'],
                },
                {
                  'name': 'QS',
                  'year': 2026,
                  'rank': '554',
                  'sources': ['s1'],
                },
              ],
              'units': [
                unit('A', extra: {'seats': 0}),
              ],
            },
          ),
        );
        expect(u.profile.established, isNull);
        expect(u.halls, isNull);
        expect((u.living!.monthlyMinBdt, u.living!.monthlyMaxBdt), (null, null), reason: 'the note stays');
        expect(u.transport, hasLength(1));
        expect((u.transport.single.costMinBdt, u.transport.single.costMaxBdt), (null, null));
        expect(u.rankings.map((r) => r.name), ['QS']);
        expect(u.units.single.seats, isNull);
      },
    );

    test('only http(s) links are kept; a helpline needs a phone or an email that look like one', () {
      final u = one(
        university(
          'DU',
          extra: {
            'profile': {
              'ownership': 'public',
              'category': 'general',
              'website': 'javascript:alert(1)',
              'wikipedia': 'https://en.wikipedia.org/wiki/X',
              'helplines': [
                {
                  'label': {'en': 'Admissions', 'bn': 'ভর্তি'},
                  'phone': '+880 2-9661920',
                },
                {
                  'label': {'en': 'Bad', 'bn': 'খারাপ'},
                  'phone': 'call us',
                },
              ],
              'sources': ['s1'],
            },
          },
        ),
      );
      expect(u.profile.website, isNull);
      expect(u.profile.wikipedia.toString(), 'https://en.wikipedia.org/wiki/X');
      expect(u.profile.helplines.map((h) => h.phone), ['+880 2-9661920']);
    });

    test('sorted by English name; a repeated id keeps the first', () {
      final guide = Guide.parse(
        guideJson([
          university('RU', en: 'Rajshahi University'),
          university('BU', en: 'barishal University'),
          university('RU', en: 'Another RU'),
          university('DU', en: 'Dhaka University'),
        ]),
      );
      expect(guide.universities.map((u) => u.name.en), [
        'barishal University',
        'Dhaka University',
        'Rajshahi University',
      ]);
      expect(guide.byId('RU')!.name.en, 'Rajshahi University');
      expect(guide.byId('XX'), isNull);
    });

    test('not a guide → GuideShapeError', () {
      expect(() => Guide.parse(const {'items': <Object>[]}), throwsA(isA<GuideShapeError>()));
      expect(() => Guide.parse(const ['a']), throwsA(isA<GuideShapeError>()));
    });
  });

  group('search and filters', () {
    final guide = Guide.parse(
      guideJson([
        university(
          'DU',
          en: 'University of Dhaka',
          bn: 'ঢাকা বিশ্ববিদ্যালয়',
          extra: {
            'location': {
              'division': 'Dhaka',
              'district': 'Dhaka',
              'address': {'en': 'a', 'bn': 'b'},
              'lat': 23.7,
              'lng': 90.4,
              'sources': ['s1'],
            },
          },
        ),
        university(
          'BUET',
          en: 'Bangladesh University of Engineering and Technology',
          extra: {
            'short_name': {'en': 'BUET', 'bn': 'বুয়েট'},
            'profile': {
              'ownership': 'public',
              'category': 'engineering',
              'sources': ['s1'],
            },
          },
        ),
        university(
          'P-NSU',
          en: 'North South University',
          extra: {
            'profile': {
              'ownership': 'private',
              'category': 'general',
              'sources': ['s1'],
            },
          },
        ),
      ]),
    ).universities;
    List<String> ids(GuideFilter f) => f.apply(guide).map((u) => u.id).toList();

    test('no filter → everything', () {
      expect(ids(const GuideFilter()), ['BUET', 'P-NSU', 'DU'], reason: 'by English name');
      expect(const GuideFilter().isEmpty, isTrue);
    });

    test('search: English or Bangla name, short name, code, any case', () {
      expect(ids(const GuideFilter(query: 'dhaka')), ['DU']);
      expect(ids(const GuideFilter(query: 'ঢাকা')), ['DU']);
      expect(ids(const GuideFilter(query: 'বুয়েট')), ['BUET']);
      expect(ids(const GuideFilter(query: 'nsu')), ['P-NSU']);
      expect(ids(const GuideFilter(query: '  north  ')), ['P-NSU'], reason: 'outer spaces ignored');
      expect(ids(const GuideFilter(query: 'north  south')), isEmpty, reason: 'inner spaces kept');
      expect(ids(const GuideFilter(query: 'xyz')), isEmpty);
    });

    test('ownership, category and division', () {
      expect(ids(const GuideFilter(ownership: Ownership.private)), ['P-NSU']);
      expect(ids(const GuideFilter(category: UniversityCategory.engineering)), ['BUET']);
      expect(ids(const GuideFilter(division: Division.dhaka)), ['DU'], reason: 'no location → no division match');
      expect(ids(const GuideFilter(ownership: Ownership.public, query: 'north')), isEmpty);
    });

    test('copyWith clears a filter with () => null', () {
      const f = GuideFilter(ownership: Ownership.public, division: Division.dhaka);
      final cleared = f.copyWith(ownership: () => null);
      expect((cleared.ownership, cleared.division), (null, Division.dhaka));
    });
  });

  group('admission routine', () {
    const today = GuideDate(2026, 12, 12);
    final guide = Guide.parse(
      guideJson([
        university(
          'RU',
          en: 'Rajshahi',
          extra: {
            'units': [unit('A', opens: '2026-12-15', closes: '2026-12-30', exam: '2027-02-20')],
          },
        ),
        university(
          'DU',
          en: 'Dhaka',
          extra: {
            'units': [
              unit('A', opens: '2026-11-11', closes: '2026-11-28', exam: '2026-12-12'),
              unit('B', exam: '2026-12-19'),
              unit('C', closes: '2026-12-12'),
            ],
          },
        ),
      ]),
    ).universities;

    test('from today on, by date; an exam before a deadline on the same day; passed openings left out', () {
      final routine = admissionRoutine(guide, today);
      expect(
        [for (final e in routine) '${e.date} ${e.kind.name} ${e.university.id}-${e.unit.id}'],
        [
          '2026-12-12 exam DU-A',
          '2026-12-12 applicationCloses DU-C',
          '2026-12-15 applicationOpens RU-A',
          '2026-12-19 exam DU-B',
          '2026-12-30 applicationCloses RU-A',
          '2027-02-20 exam RU-A',
        ],
      );
    });

    test('nothing upcoming → empty', () {
      expect(admissionRoutine(guide, const GuideDate(2027, 3, 1)), isEmpty);
    });

    test('a window is open on both of its end days, closed after, not open before', () {
      final ru = guide.firstWhere((u) => u.id == 'RU').units.single;
      expect(applicationOpen(ru, const GuideDate(2026, 12, 14)), isFalse);
      expect(applicationOpen(ru, const GuideDate(2026, 12, 15)), isTrue);
      expect(applicationOpen(ru, const GuideDate(2026, 12, 30)), isTrue);
      expect(applicationOpen(ru, const GuideDate(2026, 12, 31)), isFalse);
      final onlyClose = guide.firstWhere((u) => u.id == 'DU').units.last;
      expect(applicationOpen(onlyClose, today), isFalse, reason: 'an unknown opening is never "open now"');
    });

    test('one line for a day, a kind and a university, in the routine\'s order; nothing lost', () {
      final many = Guide.parse(
        guideJson([
          university(
            'DU',
            extra: {
              'units': [
                unit('A', closes: '2026-12-20', exam: '2026-12-26'),
                unit('B', closes: '2026-12-20', exam: '2026-12-26'),
                unit('C', closes: '2026-12-20', exam: '2026-12-20'),
              ],
            },
          ),
          university(
            'RU',
            extra: {
              'units': [unit('A', closes: '2026-12-20')],
            },
          ),
        ]),
      ).universities;
      final routine = admissionRoutine(many, today);
      final days = routineDays(routine);
      expect(
        [
          for (final d in days)
            '${d.first.date} ${d.first.kind.name} ${d.first.university.id} ${[for (final e in d) e.unit.id].join()}',
        ],
        [
          '2026-12-20 exam DU C',
          '2026-12-20 applicationCloses DU ABC',
          '2026-12-20 applicationCloses RU A',
          '2026-12-26 exam DU AB',
        ],
      );
      expect(days.expand((d) => d), hasLength(routine.length));
      expect(routineDays(const []), isEmpty);
    });

    test('the GST universities share one line for a day of their test (F126)', () {
      Map<String, Object?> gst(String id) => university(
        id,
        extra: {
          'profile': {
            'ownership': 'public',
            'category': 'general',
            'admission_test': 'gst',
            'sources': ['s1'],
          },
          'units': [unit('A', closes: '2027-01-15', exam: '2027-03-27'), unit('B', closes: '2027-01-15')],
        },
      );
      final guide = Guide.parse(
        guideJson([
          gst('BU'),
          gst('IU'),
          university(
            'DU',
            extra: {
              'units': [unit('A', closes: '2027-01-15')],
            },
          ),
        ]),
      ).universities;
      final days = routineDays(admissionRoutine(guide, today));
      expect(
        [
          for (final d in days)
            '${d.first.date} ${d.first.kind.name} ${[for (final e in d) e.university.id + e.unit.id].join(' ')}',
        ],
        ['2027-01-15 applicationCloses BUA BUB IUA IUB', '2027-01-15 applicationCloses DUA', '2027-03-27 exam BUA IUA'],
      );
    });

    test("a unit's exam: today or later, the next one; none for another unit, an unknown one or a passed date", () {
      GuideDate? exam(String university, String unit, [GuideDate on = today]) => unitExam(guide, university, unit, on);
      expect(exam('DU', 'A'), const GuideDate(2026, 12, 12), reason: 'today still counts');
      expect(exam('DU', 'A', const GuideDate(2026, 12, 13)), isNull, reason: 'passed');
      expect(exam('RU', 'A'), const GuideDate(2027, 2, 20));
      expect(exam('DU', 'C'), isNull, reason: 'the guide has no date for it');
      expect(exam('DU', 'Z'), isNull);
      expect(exam('XX', 'A'), isNull);
    });

    test('days between dates count calendar days across months and years', () {
      expect(const GuideDate(2027, 1, 1).daysFrom(const GuideDate(2026, 12, 31)), 1);
      expect(const GuideDate(2027, 3, 1).daysFrom(const GuideDate(2027, 2, 1)), 28);
      expect(const GuideDate(2026, 12, 1).daysFrom(const GuideDate(2026, 12, 12)), -11);
    });
  });
}
