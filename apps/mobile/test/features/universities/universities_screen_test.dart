// F076: the Universities tab (Q-33) — the admission routine by date, the list with search and filters, a
// university's page with sources, "Open in Maps" and links — in English and Bangla, offline, empty and failing.
import 'dart:ui' show AccessibilityFeatures;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/app.dart';
import 'package:studyroom_course/app/nav_bar.dart';
import 'package:studyroom_course/app/router.dart';
import 'package:studyroom_course/app/theme/icons.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/platform/links.dart';
import 'package:studyroom_course/core/widgets/filter_pill.dart';
import 'package:studyroom_course/core/widgets/sheet_hero.dart';
import 'package:studyroom_course/core/widgets/status_chip.dart';
import 'package:studyroom_course/features/universities/data/guide_repository.dart';
import 'package:studyroom_course/features/universities/domain/guide.dart';
import 'package:studyroom_course/features/universities/presentation/guide_text.dart';
import 'package:studyroom_course/features/universities/presentation/university_monogram.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/guide_fakes.dart';

class FakeLinkOpener implements LinkOpener {
  final opened = <Uri>[];
  var answer = true;

  @override
  Future<bool> open(Uri uri) async {
    opened.add(uri);
    return answer;
  }
}

final today = DateTime(2026, 12, 12, 9);

/// Two universities with made-up facts: a full page (DU) and a sparse private one (P-NSU).
Map<String, Object?> sample() => guideJson([
  university(
    'DU',
    en: 'University of Dhaka',
    bn: 'ঢাকা বিশ্ববিদ্যালয়',
    extra: {
      'short_name': {'en': 'DU', 'bn': 'ঢাবি'},
      'sources': [
        source('wiki', title: 'Wikipedia article', checked: '2026-12-20'),
        source('circ', title: 'Admission circular', checked: '2026-11-10'),
        source('loc', title: 'Campus map page', checked: '2026-12-01'),
        source('travel', title: 'Bus fare chart', checked: '2026-12-02'),
        source('halls', title: 'Halls page', checked: '2026-12-03'),
        source('living', title: 'Living cost report', checked: '2026-12-04'),
        source('dept', title: 'Departments page', checked: '2026-12-05'),
        source('rank', title: 'Ranking table', checked: '2026-12-06'),
      ],
      'profile': {
        'ownership': 'public',
        'category': 'general',
        'admission_test': 'own',
        'established': 1921,
        'website': 'https://example.ac.bd/du',
        'wikipedia': 'https://en.wikipedia.org/wiki/Example',
        'helplines': [
          {
            'label': {'en': 'Admissions office', 'bn': 'ভর্তি অফিস'},
            'phone': '+880 2-5500000',
            'email': 'test@example.com',
          },
        ],
        'sources': ['wiki'],
      },
      'location': {
        'division': 'Dhaka',
        'district': 'Dhaka',
        'address': {'en': 'Nilkhet Road, Dhaka', 'bn': 'নীলক্ষেত রোড, ঢাকা'},
        'lat': 23.7340,
        'lng': 90.3929,
        'sources': ['loc'],
      },
      'units': [
        unit(
          'A',
          opens: '2026-12-01',
          closes: '2026-12-20',
          exam: '2026-12-26',
          extra: {
            'seats': 1800,
            'application_fee_bdt': 1000,
            'circular_url': 'https://example.ac.bd/circular.pdf',
            'eligibility': {'en': 'GPA 3.5 in SSC and HSC', 'bn': 'এসএসসি ও এইচএসসিতে জিপিএ ৩.৫'},
            'exam_note': {'en': '11:00 to 12:30', 'bn': '১১টা থেকে ১২টা ৩০'},
          },
        ),
        unit('B', closes: '2026-12-05', exam: '2027-01-09'),
      ],
      'halls': {
        'count': 20,
        'sources': ['halls'],
      },
      'living': {
        'monthly_bdt_min': 6000,
        'monthly_bdt_max': 9000,
        'note': {'en': 'A mess near campus', 'bn': 'ক্যাম্পাসের কাছে মেস'},
        'sources': ['living'],
      },
      'transport': [
        {
          'mode': 'bus',
          'origin': {'en': 'Gabtoli', 'bn': 'গাবতলী'},
          'description': {'en': 'A city bus to Shahbag', 'bn': 'শাহবাগের সিটি বাস'},
          'cost_bdt_min': 40,
          'cost_bdt_max': 60,
          'sources': ['travel'],
        },
      ],
      'rankings': [
        {
          'name': 'QS World University Rankings',
          'year': 2026,
          'rank': '554',
          'sources': ['rank'],
        },
      ],
      'departments': {
        'items': [
          for (var i = 1; i <= 10; i++) {'en': 'Department $i', 'bn': 'বিভাগ $i'},
        ],
        'sources': ['dept'],
      },
    },
  ),
  university(
    'P-NSU',
    en: 'North South University',
    bn: 'North South University',
    extra: {
      'short_name': {'en': 'NSU', 'bn': 'NSU'},
      'profile': {
        'ownership': 'private',
        'category': 'general',
        'sources': ['s1'],
      },
    },
  ),
]);

/// A line of the routine, by what TalkBack hears.
Finder row(String label) => find.bySemanticsLabel(label);

Finder pill(String label) => find.widgetWithText(FilterPill, label);

Finder navLabel(String label) => find.descendant(of: find.byType(AppNavBar), matching: find.text(label));

Future<FakeLinkOpener> openTab(
  WidgetTester tester, {
  Locale locale = const Locale('en'),
  GuideRepository? guide,
  double textScale = 1,
}) async {
  final links = FakeLinkOpener();
  await pumpApp(
    tester,
    locale: locale,
    textScale: textScale,
    guide: guide ?? FakeGuideRepository.of(sample()),
    overrides: [guideClockProvider.overrideWithValue(() => today), linkOpenerProvider.overrideWithValue(links)],
  );
  await tester.tap(navLabel(locale.languageCode == 'bn' ? 'বিশ্ববিদ্যালয়' : 'Unis'));
  await tester.pumpAndSettle();
  return links;
}

Future<void> scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(finder, 200, scrollable: find.byType(Scrollable).first);
  await tester.pumpAndSettle();
}

/// Back to the top of the university's page and onto its [label] tab (F098).
Future<void> section(WidgetTester tester, String label) async {
  await tester.drag(find.byType(Scrollable).first, const Offset(0, 20000));
  await tester.pumpAndSettle();
  final tab = find.descendant(of: find.byKey(const Key('uni-sections')), matching: find.text(label));
  await scrollTo(tester, tab); // under a tall header at a large text size
  await tester.tap(tab);
  await tester.pumpAndSettle();
}

void main() {
  group('admission routine', () {
    testWidgets("the student's own exam in a line many universities share: marked, and it opens the student's own", (
      tester,
    ) async {
      // the target is DU's Unit A; BU comes first by name
      await openTab(
        tester,
        guide: FakeGuideRepository.of(
          guideJson([
            for (final id in ['BU', 'DU'])
              university(
                id,
                extra: {
                  'profile': {
                    'ownership': 'public',
                    'category': 'general',
                    'admission_test': 'gst',
                    'sources': ['s1'],
                  },
                  'sources': [source('s1'), source('circ')],
                  'units': [unit('A', exam: '2027-03-27')],
                },
              ),
          ]),
        ),
      );
      final mine = find.byKey(const Key('uni-your-exam'));
      expect(find.descendant(of: mine, matching: find.text('Your exam')), findsOneWidget);
      expect(
        find.descendant(of: mine, matching: find.text('GST cluster test, 2 universities · Unit A')),
        findsOneWidget,
      );
      await tester.tap(mine);
      await tester.pumpAndSettle();
      expect(find.text('University DU'), findsWidgets);
    });

    for (final bn in [false, true]) {
      testWidgets(
        'a day of the GST test is one line for all its universities, with their number (F126, ${bn ? 'bn' : 'en'})',
        (tester) async {
          await openTab(
            tester,
            locale: Locale(bn ? 'bn' : 'en'),
            guide: FakeGuideRepository.of(
              guideJson([
                for (final id in ['BU', 'IU', 'JUST'])
                  university(
                    id,
                    extra: {
                      'profile': {
                        'ownership': 'public',
                        'category': 'general',
                        'admission_test': 'gst',
                        'sources': ['s1'],
                      },
                      'sources': [source('s1'), source('circ')],
                      'units': [unit('A', exam: '2027-03-27'), unit('B', exam: '2027-03-20')],
                    },
                  ),
              ]),
            ),
          );
          final line = bn
              ? 'জিএসটি গুচ্ছ পরীক্ষা, ৩টা বিশ্ববিদ্যালয় · ইউনিট A'
              : 'GST cluster test, 3 universities · Unit A';
          expect(find.text(line), findsOneWidget);
          expect(find.textContaining('BU'), findsNothing);
        },
      );
    }

    testWidgets('upcoming dates by date, with what happens and how many days are left (en)', (tester) async {
      await openTab(tester);
      expect(screenTitle('Universities'), findsOneWidget);
      expect(find.text('December 2026'), findsOneWidget);
      expect(find.text('January 2027'), findsOneWidget);
      expect(find.text('Last day to apply'), findsOneWidget); // DU A, 20 Dec; B's deadline has passed
      expect(find.text('Your exam'), findsOneWidget); // DU A, 26 Dec: the target's own
      expect(find.text('Applications open'), findsNothing, reason: 'the opening has passed');
      final deadline = row('Last day to apply, University of Dhaka, Unit A, 20 December 2026, 8 days to go');
      final exam = row('Your exam, University of Dhaka, Unit A, 26 December 2026, 14 days to go');
      expect(deadline, findsOneWidget);
      expect(tester.getTopLeft(deadline).dy, lessThan(tester.getTopLeft(exam).dy), reason: 'in date order');
      expect(find.descendant(of: deadline, matching: find.text('20')), findsOneWidget);
      expect(find.descendant(of: deadline, matching: find.text('8')), findsOneWidget);
      expect(find.descendant(of: deadline, matching: find.text('DU · Unit A')), findsOneWidget);
      await scrollTo(tester, row('Exam, University of Dhaka, Unit B, 9 January 2027, 28 days to go'));
    });

    testWidgets('one line for a day, a kind and a university: "All units", or the units named', (tester) async {
      await openTab(
        tester,
        guide: FakeGuideRepository.of(
          guideJson([
            university(
              'DU',
              extra: {
                'sources': [source('s1'), source('circ')],
                'units': [
                  unit('A', closes: '2026-12-20', exam: '2026-12-26'),
                  unit('B', closes: '2026-12-20', exam: '2026-12-26'),
                  unit('C', closes: '2026-12-20', exam: '2026-12-28'),
                ],
              },
            ),
          ]),
        ),
      );
      expect(find.text('DU · All units'), findsOneWidget, reason: 'the same last day for all three');
      expect(find.text('DU · Unit A, Unit B'), findsOneWidget);
      expect(find.text('DU · Unit C'), findsOneWidget);
    });

    testWidgets("the exam of the student's own unit stands on their sheet and says so; no other does", (tester) async {
      await openTab(tester); // the target is DU Unit A
      final mine = find.byKey(const Key('uni-your-exam'));
      expect(mine, findsOneWidget);
      expect(find.descendant(of: mine, matching: find.text('Your exam')), findsOneWidget);
      expect(find.descendant(of: mine, matching: find.text('26')), findsOneWidget);
    });

    testWidgets('Bangla: Bangla months and digits', (tester) async {
      await openTab(tester, locale: const Locale('bn'));
      expect(find.text('তারিখ'), findsOneWidget);
      expect(find.text('আবেদনের শেষ দিন'), findsOneWidget);
      expect(row('আবেদনের শেষ দিন, ঢাকা বিশ্ববিদ্যালয়, ইউনিট A, ২০ ডিসেম্বর ২০২৬, ৮ দিন পর'), findsOneWidget);
      expect(find.text('ঢাবি · ইউনিট A'), findsWidgets);
    });

    testWidgets('a date today says Today, tomorrow says Tomorrow', (tester) async {
      await openTab(
        tester,
        guide: FakeGuideRepository.of(
          guideJson([
            university(
              'DU',
              extra: {
                'sources': [source('s1'), source('circ')],
                'units': [unit('A', exam: '2026-12-12'), unit('B', exam: '2026-12-13')],
              },
            ),
          ]),
        ),
      );
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Tomorrow'), findsOneWidget);
    });

    testWidgets('tapping a date opens that university', (tester) async {
      await openTab(tester);
      await tester.tap(find.text('Last day to apply'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('DU'), findsOneWidget, reason: 'its short name in bubbles');
      expect(find.text('Admission'), findsOneWidget);
      expect(find.text('Unit A'), findsOneWidget, reason: 'it opens on the Admission tab');
    });

    testWidgets('nothing upcoming → says so', (tester) async {
      await openTab(tester, guide: FakeGuideRepository.of(guideJson([university('DU')])));
      expect(find.text('No coming application or exam dates in the guide yet.'), findsOneWidget);
    });
  });

  group('the list', () {
    testWidgets('every university with its kind; search, ownership, type and division', (tester) async {
      await openTab(tester);
      await tester.tap(find.text('All universities'));
      await tester.pumpAndSettle();
      expect(find.text('2 universities'), findsOneWidget);
      expect(find.text('North South University'), findsOneWidget);
      expect(find.text('NSU'), findsOneWidget);
      expect(find.text('Public · General · Dhaka · 2 units'), findsOneWidget);
      expect(find.text('Private · General'), findsOneWidget, reason: 'no units or place listed: left out');
      expect(pill('All (2)'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'ঢাকা');
      await tester.pumpAndSettle();
      expect(find.text('1 university'), findsOneWidget);
      expect(find.text('North South University'), findsNothing);
      await tester.enterText(find.byType(TextField), '');
      await tester.pumpAndSettle();

      await tester.tap(pill('Private (1)'));
      await tester.pumpAndSettle();
      expect(find.text('1 university'), findsOneWidget);
      expect(find.text('University of Dhaka'), findsNothing);
      await tester.tap(pill('All (2)'));
      await tester.pumpAndSettle();

      Future<void> filter(String choice) async {
        await tester.tap(find.byKey(const Key('uni-filter')));
        await tester.pumpAndSettle();
        await tester.tap(find.descendant(of: find.byType(BottomSheet), matching: pill(choice)));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Show'));
        await tester.pumpAndSettle();
      }

      IconButton button() => tester.widget<IconButton>(
        find.descendant(of: find.byKey(const Key('uni-filter')), matching: find.byType(IconButton)),
      );
      expect(button().isSelected, isFalse);
      await filter('Dhaka');
      expect(find.text('1 university · Dhaka'), findsOneWidget, reason: 'NSU has no location yet');
      expect(button().isSelected, isTrue);
      expect(find.text('University of Dhaka'), findsOneWidget);

      await filter('Engineering');
      expect(find.text('0 universities · Engineering · Dhaka'), findsOneWidget);
      expect(find.text('No university matches.'), findsOneWidget);
      await tester.tap(find.text('Clear search and filters'));
      await tester.pumpAndSettle();
      expect(find.text('2 universities'), findsOneWidget);
      expect(button().isSelected, isFalse);
    });

    testWidgets('Bangla labels', (tester) async {
      await openTab(tester, locale: const Locale('bn'));
      await tester.tap(find.text('সব বিশ্ববিদ্যালয়'));
      await tester.pumpAndSettle();
      expect(find.text('২টা বিশ্ববিদ্যালয়'), findsOneWidget);
      expect(pill('সরকারি (১)'), findsOneWidget);
      expect(pill('বেসরকারি (১)'), findsOneWidget);
      expect(find.text('ঢাবি'), findsOneWidget);
    });
  });

  group('states', () {
    testWidgets('offline: the stored guide, saying so with the download date', (tester) async {
      await openTab(
        tester,
        guide: FakeGuideRepository.of(sample(), offline: true, fetchedAt: DateTime(2026, 12, 10, 8)),
      );
      expect(
        find.text("You're offline. This is the guide saved on this phone, downloaded 10 December 2026."),
        findsOneWidget,
      );
      expect(find.text('Last day to apply'), findsOneWidget);
    });

    testWidgets('an empty guide says so', (tester) async {
      await openTab(tester, guide: FakeGuideRepository());
      expect(find.text('The guide has no universities yet.'), findsOneWidget);
    });

    testWidgets('no network and nothing stored: an error with Try again, which downloads again', (tester) async {
      final repo = FakeGuideRepository(() async => throw const CourseApiUnavailable('guide'));
      await openTab(tester, guide: repo);
      expect(find.text("The guide needs internet the first time. Connect and try again."), findsOneWidget);
      repo.onLoad = () async => GuideCopy(Guide.parse(sample()));
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Last day to apply'), findsOneWidget);
    });
  });

  testWidgets('course-service answering with something else: not blamed on the internet', (tester) async {
    await openTab(tester, guide: FakeGuideRepository(() async => throw const CourseApiNotFound('guide', 404)));
    expect(find.text("The guide can't be loaded right now. Try again later."), findsOneWidget);
    expect(find.textContaining('without internet'), findsNothing);
  });

  group("a university's page", () {
    Future<FakeLinkOpener> openDu(WidgetTester tester, {Locale locale = const Locale('en')}) async {
      final links = await openTab(tester, locale: locale);
      await tester.tap(find.text(locale.languageCode == 'bn' ? 'সব বিশ্ববিদ্যালয়' : 'All universities'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(locale.languageCode == 'bn' ? 'ঢাকা বিশ্ববিদ্যালয়' : 'University of Dhaka'));
      await tester.pumpAndSettle();
      return links;
    }

    testWidgets('overview, units with window state, sources with checked dates (en)', (tester) async {
      await openDu(tester);
      expect(find.text('GPA 3.5 in SSC and HSC'), findsOneWidget);
      expect(find.text('11:00 to 12:30'), findsOneWidget);
      expect(find.text('Applications open now'), findsOneWidget); // A: 1-20 Dec
      expect(find.text('Apply 1 December 2026 – 20 December 2026'), findsOneWidget);
      expect(find.text('Exam 26 December 2026'), findsOneWidget);
      expect(find.text('1,800 seats'), findsOneWidget);
      expect(find.text('Application fee ৳1,000'), findsOneWidget);
      expect(find.text('Source: Admission circular · checked 10 November 2026'), findsWidgets);
      await scrollTo(tester, find.text('Applications closed'));
      expect(find.text('Apply by 5 December 2026'), findsOneWidget);

      await section(tester, 'Overview');
      expect(find.text('Public, General'), findsOneWidget);
      expect(find.text('Own admission test'), findsOneWidget);
      for (final figure in ['1921, founded', '2, units', '20, halls']) {
        expect(find.bySemanticsLabel(figure), findsOneWidget, reason: figure);
      }
      await scrollTo(tester, find.text('Source: Wikipedia article · checked 20 December 2026')); // the profile's
      expect(
        find.text('10'),
        findsNothing,
        reason: "no count of departments here: 'Show all 10' under their own source",
      );
    });

    for (final bn in [false, true]) {
      testWidgets(
        'what it is, what the campus has and how to get there, each under its source (F126, ${bn ? 'bn' : 'en'})',
        (tester) async {
          const campus = {
            'intro': {'en': 'Founded in 1990 in a small town.', 'bn': '১৯৯০ সালে ছোট এক শহরে প্রতিষ্ঠিত।'},
            'facilities': {'en': 'Library and labs.', 'bn': 'গ্রন্থাগার ও ল্যাব।'},
            'directions': {'en': 'A bus to the main gate.', 'bn': 'মেইন গেট পর্যন্ত বাস।'},
            'sources': ['dir'],
          };
          await openTab(
            tester,
            locale: Locale(bn ? 'bn' : 'en'),
            guide: FakeGuideRepository.of(
              guideJson([
                university(
                  'P-X',
                  en: 'Example University',
                  extra: {
                    'sources': [source('s1'), source('dir', title: 'Campus365: university directory')],
                    'campus': campus,
                  },
                ),
              ]),
            ),
          );
          await tester.tap(find.text(bn ? 'সব বিশ্ববিদ্যালয়' : 'All universities'));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const ValueKey('P-X')));
          await tester.pumpAndSettle();
          await section(tester, bn ? 'এক নজরে' : 'Overview');
          expect(find.text(bn ? 'পরিচিতি' : 'About it'), findsOneWidget);
          expect(
            find.text(bn ? '১৯৯০ সালে ছোট এক শহরে প্রতিষ্ঠিত।' : 'Founded in 1990 in a small town.'),
            findsOneWidget,
          );
          expect(
            find.text(bn ? 'ক্যাম্পাসে আছে: গ্রন্থাগার ও ল্যাব।' : 'On the campus: Library and labs.'),
            findsOneWidget,
          );
          expect(find.textContaining('Campus365: university directory'), findsOneWidget);
          await section(tester, bn ? 'থাকা ও যাতায়াত' : 'Living and travel');
          await scrollTo(tester, find.text(bn ? 'মেইন গেট পর্যন্ত বাস।' : 'A bus to the main gate.'));
          expect(find.textContaining(bn ? 'আনুমানিক' : 'approximate'), findsNothing); // no costs, no word on them
        },
      );
    }

    testWidgets('location opens the maps app at the university; travel shows approximate costs', (tester) async {
      final links = await openDu(tester);
      await section(tester, 'Living and travel');
      await scrollTo(tester, find.text('Open in Maps'));
      expect(find.text('Nilkhet Road, Dhaka'), findsOneWidget);
      await tester.tap(find.text('Open in Maps'));
      await tester.pumpAndSettle();
      final geo = links.opened.single;
      expect(geo.scheme, 'geo');
      expect(geo.toString(), startsWith('geo:23.734000,90.392900?q='));
      await scrollTo(tester, find.text('About ৳40 – ৳60'));
      expect(find.text('Bus · From Gabtoli'), findsOneWidget);
      expect(find.text('Costs are approximate and change; they were checked on the dates shown.'), findsWidgets);
    });

    testWidgets('halls, departments (8 then all), rankings, links and the helpline', (tester) async {
      final links = await openDu(tester);
      await section(tester, 'Living and travel');
      await scrollTo(tester, find.text('20 halls of residence'));
      await section(tester, 'Overview');
      await scrollTo(tester, find.text('Show all (10)'));
      expect(find.text('•  Department 8'), findsOneWidget);
      expect(find.text('•  Department 9'), findsNothing);
      await tester.tap(find.text('Show all (10)'));
      await tester.pumpAndSettle();
      expect(find.text('•  Department 10'), findsOneWidget);
      await scrollTo(tester, find.text('QS World University Rankings 2026'));
      expect(find.text('554'), findsOneWidget);
      await scrollTo(tester, find.text('Admissions office · +880 2-5500000'));
      await tester.tap(find.text('Admissions office · +880 2-5500000'));
      await tester.tap(find.text('Admissions office · test@example.com'));
      await tester.tap(find.text('Website'));
      await tester.pumpAndSettle();
      expect(links.opened.map((u) => u.toString()), [
        'tel:+88025500000',
        'mailto:test@example.com',
        'https://example.ac.bd/du',
      ]);
    });

    testWidgets('each section shows its own source; living costs; Wikipedia and the circular open', (tester) async {
      final links = await openDu(tester);
      for (final (tab, fact, line) in [
        ('Living and travel', 'Nilkhet Road, Dhaka', 'Source: Campus map page · checked 1 December 2026'),
        ('Living and travel', 'Dhaka, Dhaka', 'Source: Campus map page · checked 1 December 2026'),
        ('Living and travel', 'About ৳40 – ৳60', 'Source: Bus fare chart · checked 2 December 2026'),
        ('Living and travel', '20 halls of residence', 'Source: Halls page · checked 3 December 2026'),
        ('Living and travel', 'About ৳6,000 – ৳9,000 a month', 'Source: Living cost report · checked 4 December 2026'),
        ('Living and travel', 'A mess near campus', 'Source: Living cost report · checked 4 December 2026'),
        ('Overview', '•  Department 1', 'Source: Departments page · checked 5 December 2026'),
        ('Overview', 'QS World University Rankings 2026', 'Source: Ranking table · checked 6 December 2026'),
      ]) {
        await section(tester, tab);
        await scrollTo(tester, find.text(fact));
        await scrollTo(tester, find.text(line));
        expect(find.text(line), findsOneWidget, reason: fact);
      }
      await scrollTo(tester, find.text('Wikipedia'));
      await tester.tap(find.text('Wikipedia'));
      await tester.pumpAndSettle();
      await section(tester, 'Admission');
      await scrollTo(tester, find.text('Official circular'));
      await tester.tap(find.text('Official circular'));
      await tester.pumpAndSettle();
      expect(links.opened.map((u) => u.toString()), [
        'https://en.wikipedia.org/wiki/Example',
        'https://example.ac.bd/circular.pdf',
      ]);
    });

    testWidgets('a screen reader hears the helpline number and address too', (tester) async {
      final semantics = tester.ensureSemantics();
      await openDu(tester);
      await section(tester, 'Overview');
      await scrollTo(tester, find.text('Admissions office · +880 2-5500000'));
      expect(find.bySemanticsLabel('Call Admissions office, +880 2-5500000'), findsOneWidget);
      expect(find.bySemanticsLabel('Email Admissions office, test@example.com'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('Open in Maps with no maps app: says so and copies the address and the pin', (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      final links = await openDu(tester);
      links.answer = false;
      await section(tester, 'Living and travel');
      await scrollTo(tester, find.text('Open in Maps'));
      await tester.tap(find.text('Open in Maps'));
      await tester.pumpAndSettle();
      expect(find.text("No maps app on this phone could be opened. The address is copied."), findsOneWidget);
      expect(copied, 'Nilkhet Road, Dhaka (23.734, 90.3929)');
    });

    testWidgets('a section without sourced facts says "Not collected yet"', (tester) async {
      await openTab(tester);
      await tester.tap(find.text('All universities'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('North South University'));
      await tester.pumpAndSettle();
      expect(find.text('Not collected yet. It appears here once it is checked.'), findsOneWidget, reason: 'no units');
      for (final (tab, sections) in [('Overview', 3), ('Living and travel', 3)]) {
        await section(tester, tab);
        expect(
          find.text('Not collected yet. It appears here once it is checked.'),
          findsNWidgets(sections),
          reason: tab,
        );
      }
      expect(find.text('Open in Maps'), findsNothing);
    });

    testWidgets('a link nothing can open: says so and copies it', (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      final links = await openDu(tester);
      links.answer = false;
      await section(tester, 'Overview');
      await scrollTo(tester, find.text('Admissions office · +880 2-5500000'));
      await tester.tap(find.text('Admissions office · +880 2-5500000'));
      await tester.pumpAndSettle();
      expect(find.text("It couldn't be opened on this phone. The link is copied."), findsOneWidget);
      expect(copied, '+88025500000');
    });

    testWidgets('Bangla: Bangla labels, digits and dates', (tester) async {
      await openDu(tester, locale: const Locale('bn'));
      expect(find.text('এখন আবেদন চলছে'), findsOneWidget);
      expect(find.text('১,৮০০টা আসন'), findsOneWidget);
      expect(find.text('আবেদন ফি ৳১,০০০'), findsOneWidget);
      expect(find.text('পরীক্ষা ২৬ ডিসেম্বর ২০২৬'), findsOneWidget);
      await scrollTo(tester, find.text('সূত্র: Wikipedia article · যাচাই ২০ ডিসেম্বর ২০২৬'));
      await section(tester, 'থাকা ও যাতায়াত');
      await scrollTo(tester, find.text('নীলক্ষেত রোড, ঢাকা'));
      expect(find.text('ঢাকা'), findsWidgets);
      expect(find.text('Dhaka, ঢাকা'), findsNothing, reason: 'the district is English only: the division alone');
    });

    testWidgets('more than two sources: the first two, then "show all"', (tester) async {
      await openTab(
        tester,
        guide: FakeGuideRepository.of(
          guideJson([
            university(
              'DU',
              en: 'University of Dhaka',
              extra: {
                'sources': [source('a', title: 'First'), source('b', title: 'Second'), source('c', title: 'Third')],
                'profile': {
                  'ownership': 'public',
                  'category': 'general',
                  'sources': ['a', 'b', 'c'],
                },
              },
            ),
          ]),
        ),
      );
      await tester.tap(find.text('All universities'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('University of Dhaka'));
      await tester.pumpAndSettle();
      expect(find.text('Source: First · checked 20 December 2026'), findsOneWidget);
      expect(find.text('Source: Second · checked 20 December 2026'), findsOneWidget);
      expect(find.text('Source: Third · checked 20 December 2026'), findsNothing);
      await scrollTo(tester, find.text('3 sources: show all'));
      await tester.tap(find.text('3 sources: show all'));
      await tester.pumpAndSettle();
      expect(find.text('Source: Third · checked 20 December 2026'), findsOneWidget);
      expect(find.text('3 sources: show all'), findsNothing);
    });

    testWidgets('an id not in the guide says so', (tester) async {
      await openTab(tester);
      ProviderScope.containerOf(tester.element(find.byType(App))).read(routerProvider).push('/universities/XYZ');
      await tester.pumpAndSettle();
      expect(find.text("This university isn't in the guide."), findsOneWidget);
    });
  });

  group('the new look (F098)', () {
    /// The tab switch's fade around [text].
    FadeTransition fadeOf(WidgetTester tester, String text) => tester.widget<FadeTransition>(
      find
          .ancestor(of: find.text(text), matching: find.byType(FadeTransition))
          .evaluate()
          .map((e) => find.byWidget(e.widget))
          .firstWhere(
            (f) => find.ancestor(of: f, matching: find.byKey(const Key('uni-tab-switch'))).evaluate().isNotEmpty,
          ),
    );

    Finder monogram(String short) => find.descendant(of: find.byType(UniversityMonogram), matching: find.text(short));

    testWidgets('Admission dates and All universities as a segmented choice; rows with the seal', (tester) async {
      final semantics = tester.ensureSemantics();
      await openTab(tester);
      final tabs = find.byKey(const Key('uni-tabs'));
      expect(find.descendant(of: tabs, matching: find.text('Dates')), findsOneWidget);
      expect(find.byType(FilterPill), findsNothing, reason: 'the routine has no filters');
      // The routine's rows: the short name in its seal (its own colour), read as one line.
      expect(monogram('DU'), findsNWidgets(3), reason: "DU A's last day and its exam, B's exam");
      expect(
        find.semantics.byLabel('Last day to apply, University of Dhaka, Unit A, 20 December 2026, 8 days to go'),
        findsOneWidget,
      );

      await tester.tap(find.descendant(of: tabs, matching: find.text('All universities')));
      await tester.pumpAndSettle();
      expect(monogram('DU'), findsOneWidget);
      expect(monogram('NSU'), findsOneWidget);
      // DU's Unit A takes applications on 12 December (1 to 20 December); NSU lists no units.
      expect(find.widgetWithText(StatusChip, 'Applications open now'), findsOneWidget);
      final duCard = find.byKey(const ValueKey('DU'));
      expect(find.descendant(of: duCard, matching: find.text('Applications open now')), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('no short name: a building in the seal, no letters made up', (tester) async {
      final plain = university('X1', en: 'Example University');
      plain.remove('short_name');
      await openTab(tester, guide: FakeGuideRepository.of(guideJson([plain])));
      await tester.tap(find.text('All universities'));
      await tester.pumpAndSettle();
      final square = find.byType(UniversityMonogram);
      expect(square, findsOneWidget);
      expect(find.descendant(of: square, matching: find.byIcon(AppIcons.universities)), findsOneWidget);
      expect(find.descendant(of: square, matching: find.byType(Text)), findsNothing);
    });

    testWidgets('large text: no seal; the short name under the name instead', (tester) async {
      final semantics = tester.ensureSemantics();
      await openTab(tester, textScale: 2);
      await tester.tap(find.text('All universities'));
      await tester.pumpAndSettle();
      expect(find.byType(UniversityMonogram), findsNothing);
      expect(find.text('NSU'), findsOneWidget);
      await scrollTo(tester, find.text('University of Dhaka'));
      await tester.tap(find.text('University of Dhaka'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('DU'), findsOneWidget, reason: "the page's head writes it in bubbles");
      semantics.dispose();
    });

    testWidgets("the page: its short name in bubbles on its own colour, names in both languages, three parts", (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await openTab(tester);
      await tester.tap(find.text('All universities'));
      await tester.pumpAndSettle();
      final seal = tester.widget<UniversityMonogram>(
        find.descendant(of: find.byKey(const ValueKey('DU')), matching: find.byType(UniversityMonogram)),
      );
      await tester.tap(find.text('University of Dhaka'));
      await tester.pumpAndSettle();
      final hero = find.byType(SheetHero);
      expect(tester.widget<SheetHero>(hero).color, universityColor(seal.university), reason: 'as in the list');
      expect(find.semantics.byLabel('DU'), findsOneWidget);
      expect(find.descendant(of: hero, matching: find.text('ঢাকা বিশ্ববিদ্যালয়')), findsOneWidget);
      expect(
        find.semantics.byLabel('ঢাকা বিশ্ববিদ্যালয়'),
        findsNothing,
        reason: 'the other script is not read out in the page language',
      );
      expect(
        tester.getSemantics(find.text('University of Dhaka')),
        isSemantics(label: 'University of Dhaka', isHeader: true),
        reason: 'the name on its own, as the heading',
      );
      // Admission is open first.
      ChoiceChip part(String label) => tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, label));
      expect(part('Admission').selected, isTrue);
      expect(part('Overview').selected, isFalse);
      expect(find.semantics.byLabel('Sections'), findsOneWidget);
      expect(find.text('Unit A'), findsOneWidget);
      // Each tab holds its own facts only.
      await section(tester, 'Living and travel');
      expect(find.text('Unit A'), findsNothing);
      expect(find.text('Nilkhet Road, Dhaka'), findsOneWidget);
      await section(tester, 'Living and travel');
      expect(find.text('20 halls of residence'), findsOneWidget);
      expect(tester.getSemantics(find.text('Halls and living')), isSemantics(isHeader: true));
      await section(tester, 'Admission');
      await scrollTo(tester, find.text('Official circular'));
      expect(
        tester.getSemantics(find.text('Official circular')),
        isSemantics(label: 'Official circular', isButton: true, hasTapAction: true),
      );
      semantics.dispose();
    });

    testWidgets('TalkBack: each fact on its own, never pooled with the cards around it', (tester) async {
      final semantics = tester.ensureSemantics();
      await openTab(tester);
      await tester.tap(find.text('All universities'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('University of Dhaka'));
      await tester.pumpAndSettle();
      String said(Finder finder) => tester.getSemantics(finder).label;
      expect(tester.getSemantics(find.text('Unit A')), isSemantics(label: 'Unit A', isHeader: true));
      expect(said(find.text('Applications open now')), 'Applications open now');
      expect(said(find.text('Apply 1 December 2026 – 20 December 2026')), 'Apply 1 December 2026 – 20 December 2026');
      expect(said(find.text('1,800 seats')), '1,800 seats');
      await section(tester, 'Living and travel');
      expect(said(find.text('Nilkhet Road, Dhaka')), 'Nilkhet Road, Dhaka');
      expect(tester.getSemantics(find.text('Location')), isSemantics(label: 'Location', isHeader: true));
      await scrollTo(
        tester,
        find.text('Costs are approximate and change; they were checked on the dates shown.').first,
      );
      expect(
        said(find.text('Costs are approximate and change; they were checked on the dates shown.').first),
        'Costs are approximate and change; they were checked on the dates shown.',
      );
      await section(tester, 'Living and travel');
      expect(said(find.text('A mess near campus')), 'A mess near campus');
      semantics.dispose();

      // A university with little collected: each "not yet collected" is read on its own, under its heading.
      final semantics2 = tester.ensureSemantics();
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('North South University'));
      await tester.pumpAndSettle();
      await section(tester, 'Overview');
      final notes = find.text('Not collected yet. It appears here once it is checked.');
      expect(notes, findsNWidgets(3));
      for (final note in notes.evaluate()) {
        expect(
          tester.getSemantics(find.byWidget(note.widget)).label,
          'Not collected yet. It appears here once it is checked.',
        );
      }
      semantics2.dispose();
    });

    testWidgets('the website stands first among the links', (tester) async {
      await openTab(tester, guide: FakeGuideRepository.of(guideJson([university('DU', en: 'University of Dhaka')])));
      await tester.tap(find.text('All universities'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('University of Dhaka'));
      await tester.pumpAndSettle();
      await section(tester, 'Overview');
      await scrollTo(tester, find.text('Links and helpline'));
      expect(find.text('Website'), findsOneWidget);
      expect(find.text('Departments'), findsOneWidget, reason: 'the other sections are still there');
    });

    testWidgets('dark: the list and the page build in the dark theme', (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await openTab(tester);
      expect(Theme.of(tester.element(find.byKey(const Key('uni-tabs')))).brightness, Brightness.dark);
      await tester.tap(find.text('All universities'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('University of Dhaka'));
      await tester.pumpAndSettle();
      for (final tab in ['Overview', 'Admission', 'Living and travel']) {
        await section(tester, tab);
        expect(tester.takeException(), isNull, reason: tab);
      }
    });

    testWidgets("Reduce Motion: a tab's facts are in place on the first frame", (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = _ReducedMotion();
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await openTab(tester);
      await tester.tap(find.text('All universities'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('University of Dhaka'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: find.byKey(const Key('uni-sections')), matching: find.text('Living and travel')),
      );
      await tester.pump();
      expect(fadeOf(tester, 'Nilkhet Road, Dhaka').opacity.value, 1);
      expect(find.text('Unit A'), findsNothing, reason: 'the Admission tab is gone at once');
    });

    testWidgets('without Reduce Motion a tab fades in, in 300 ms', (tester) async {
      await openTab(tester);
      await tester.tap(find.text('All universities'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('University of Dhaka'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: find.byKey(const Key('uni-sections')), matching: find.text('Living and travel')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(fadeOf(tester, 'Nilkhet Road, Dhaka').opacity.value, lessThan(1));
      await tester.pump(const Duration(milliseconds: 250));
      expect(fadeOf(tester, 'Nilkhet Road, Dhaka').opacity.value, 1, reason: 'done by 300 ms (Rule E6)');
    });
  });

  group('large text', () {
    /// Scrolls the screen's list to its end in small steps, checking for an overflow at every step (cards off-screen
    /// are only built when scrolled to).
    Future<void> scrollThrough(WidgetTester tester, String what) async {
      final list = find.byType(Scrollable).first;
      for (var step = 0; step < 400; step++) {
        final before = tester.state<ScrollableState>(list).position.pixels;
        await tester.drag(list, const Offset(0, -140));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$what, step $step');
        if (tester.state<ScrollableState>(list).position.pixels == before) return;
      }
      fail('$what: never reached the end');
    }

    for (final locale in const [Locale('en'), Locale('bn')]) {
      testWidgets('text scale 2.0 on 360x690 (${locale.languageCode}): routine, list and page, no overflow', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(360, 690);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final bn = locale.languageCode == 'bn';
        await openTab(tester, locale: locale, textScale: 2);
        expect(tester.takeException(), isNull, reason: 'routine');
        await scrollThrough(tester, 'routine');
        expect(find.text(bn ? 'পরীক্ষা' : 'Exam'), findsWidgets, reason: 'the routine cards were built');
        await tester.drag(find.byType(Scrollable).first, const Offset(0, 20000));
        await tester.pumpAndSettle();
        await tester.tap(find.text(bn ? 'সব বিশ্ববিদ্যালয়' : 'All universities'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'list');
        await scrollTo(tester, find.text(bn ? 'ঢাকা বিশ্ববিদ্যালয়' : 'University of Dhaka'));
        await tester.tap(find.text(bn ? 'ঢাকা বিশ্ববিদ্যালয়' : 'University of Dhaka'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'page');
        for (final tab
            in bn ? ['এক নজরে', 'ভর্তি', 'থাকা ও যাতায়াত'] : ['Overview', 'Admission', 'Living and travel']) {
          await section(tester, tab);
          expect(tester.takeException(), isNull, reason: tab);
          await scrollThrough(tester, 'page, $tab');
        }
      });
    }
  });
}

class _ReducedMotion implements AccessibilityFeatures {
  @override
  bool get disableAnimations => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => false;
}
