// F076: the Universities tab (Q-33) — the admission routine by date, the list with search and filters, a
// university's page with sources, "Open in Maps" and links — in English and Bangla, offline, empty and failing.
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/app.dart';
import 'package:studyroom_course/app/nav_bar.dart';
import 'package:studyroom_course/app/router.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/platform/links.dart';
import 'package:studyroom_course/core/widgets/filter_pill.dart';
import 'package:studyroom_course/features/universities/data/guide_repository.dart';
import 'package:studyroom_course/features/universities/domain/guide.dart';
import 'package:studyroom_course/features/universities/presentation/guide_text.dart';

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

Map<String, Object?> unit(
  String id, {
  String? opens,
  String? closes,
  String? exam,
  Map<String, Object?> extra = const {},
}) => {
  'id': id,
  'name': {'en': 'Unit $id', 'bn': 'ইউনিট $id'},
  'session': '2026-27',
  'application_opens': ?opens,
  'application_closes': ?closes,
  'exam_date': ?exam,
  'sources': ['circ'],
  ...extra,
};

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
  await tester.tap(navLabel(locale.languageCode == 'bn' ? 'বিশ্ববিদ্যালয়' : 'Universities'));
  await tester.pumpAndSettle();
  return links;
}

Future<void> scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(finder, 200, scrollable: find.byType(Scrollable).first);
  await tester.pumpAndSettle();
}

void main() {
  group('admission routine', () {
    testWidgets('upcoming dates by date, with what happens and how many days are left (en)', (tester) async {
      await openTab(tester);
      expect(screenTitle('Universities'), findsOneWidget);
      expect(find.text('December 2026'), findsOneWidget);
      expect(find.text('January 2027'), findsOneWidget);
      expect(find.text('Last day to apply'), findsOneWidget); // DU A, 20 Dec; B's deadline has passed
      expect(find.text('Exam'), findsOneWidget);
      expect(find.text('Applications open'), findsNothing, reason: 'the opening has passed');
      expect(find.text('20 December 2026 · 8 days to go'), findsOneWidget);
      expect(find.text('26 December 2026 · 14 days to go'), findsOneWidget);
      // in date order
      final deadline = tester.getTopLeft(find.text('20 December 2026 · 8 days to go')).dy;
      final exam = tester.getTopLeft(find.text('26 December 2026 · 14 days to go')).dy;
      expect(deadline, lessThan(exam));
      await scrollTo(tester, find.text('9 January 2027 · 28 days to go'));
    });

    testWidgets('Bangla: Bangla months and digits', (tester) async {
      await openTab(tester, locale: const Locale('bn'));
      expect(find.text('ভর্তির রুটিন'), findsOneWidget);
      expect(find.text('আবেদনের শেষ দিন'), findsOneWidget);
      expect(find.textContaining('২০ ডিসেম্বর ২০২৬'), findsOneWidget);
      expect(find.textContaining('৮ দিন পর'), findsOneWidget);
      expect(find.text('ঢাকা বিশ্ববিদ্যালয়'), findsWidgets);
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
      expect(find.textContaining('· Today'), findsOneWidget);
      expect(find.textContaining('· Tomorrow'), findsOneWidget);
    });

    testWidgets('tapping a date opens that university', (tester) async {
      await openTab(tester);
      await tester.tap(find.text('20 December 2026 · 8 days to go'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'DU'), findsOneWidget);
      expect(find.text('Admission'), findsOneWidget);
    });

    testWidgets('nothing upcoming → says so', (tester) async {
      await openTab(tester, guide: FakeGuideRepository.of(guideJson([university('DU')])));
      expect(find.text('No upcoming application or exam dates in the guide yet.'), findsOneWidget);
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
      expect(find.text('2 units'), findsOneWidget);
      expect(find.text('No units listed yet'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'ঢাকা');
      await tester.pumpAndSettle();
      expect(find.text('1 university'), findsOneWidget);
      expect(find.text('North South University'), findsNothing);
      await tester.enterText(find.byType(TextField), '');
      await tester.pumpAndSettle();

      await tester.tap(pill('Private'));
      await tester.pumpAndSettle();
      expect(find.text('1 university'), findsOneWidget);
      expect(find.text('University of Dhaka'), findsNothing);
      await tester.tap(pill('All'));
      await tester.pumpAndSettle();

      await tester.tap(pill('Division'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dhaka').last);
      await tester.pumpAndSettle();
      expect(find.text('1 university'), findsOneWidget, reason: 'NSU has no location yet');
      expect(find.text('University of Dhaka'), findsOneWidget);

      await tester.tap(pill('Type'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Engineering'));
      await tester.pumpAndSettle();
      expect(find.text('0 universities'), findsOneWidget);
      expect(find.text('No university matches.'), findsOneWidget);
      await tester.tap(find.text('Clear search and filters'));
      await tester.pumpAndSettle();
      expect(find.text('2 universities'), findsOneWidget);
      expect(pill('Division'), findsOneWidget, reason: 'the pill is back to its name');
    });

    testWidgets('Bangla labels', (tester) async {
      await openTab(tester, locale: const Locale('bn'));
      await tester.tap(find.text('সব বিশ্ববিদ্যালয়'));
      await tester.pumpAndSettle();
      expect(find.text('২টি বিশ্ববিদ্যালয়'), findsOneWidget);
      expect(find.text('সরকারি'), findsWidgets);
      expect(find.text('বেসরকারি'), findsWidgets);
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
      expect(find.text("Can't load the university guide without internet. Connect and try again."), findsOneWidget);
      repo.onLoad = () async => GuideCopy(Guide.parse(sample()));
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Last day to apply'), findsOneWidget);
    });
  });

  testWidgets('course-service answering with something else: not blamed on the internet', (tester) async {
    await openTab(tester, guide: FakeGuideRepository(() async => throw const CourseApiNotFound('guide', 404)));
    expect(find.text("Couldn't load the university guide right now. Try again later."), findsOneWidget);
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
      expect(find.text('Public · General · Established 1921'), findsOneWidget);
      expect(find.text('Own admission test'), findsOneWidget);
      expect(find.text('Source: Wikipedia article · checked 20 December 2026'), findsOneWidget, reason: 'the overview');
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
    });

    testWidgets('location opens the maps app at the university; travel shows approximate costs', (tester) async {
      final links = await openDu(tester);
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
      await scrollTo(tester, find.text('20 residential halls'));
      await scrollTo(tester, find.text('Show all 10'));
      expect(find.text('•  Department 8'), findsOneWidget);
      expect(find.text('•  Department 9'), findsNothing);
      await tester.tap(find.text('Show all 10'));
      await tester.pumpAndSettle();
      expect(find.text('•  Department 10'), findsOneWidget);
      await scrollTo(tester, find.text('QS World University Rankings 2026: 554'));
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
      for (final (fact, line) in [
        ('Nilkhet Road, Dhaka', 'Source: Campus map page · checked 1 December 2026'),
        ('Dhaka, Dhaka', 'Source: Campus map page · checked 1 December 2026'),
        ('About ৳40 – ৳60', 'Source: Bus fare chart · checked 2 December 2026'),
        ('20 residential halls', 'Source: Halls page · checked 3 December 2026'),
        ('About ৳6,000 – ৳9,000 a month', 'Source: Living cost report · checked 4 December 2026'),
        ('A mess near campus', 'Source: Living cost report · checked 4 December 2026'),
        ('•  Department 1', 'Source: Departments page · checked 5 December 2026'),
        ('QS World University Rankings 2026: 554', 'Source: Ranking table · checked 6 December 2026'),
      ]) {
        await scrollTo(tester, find.text(fact));
        await scrollTo(tester, find.text(line));
        expect(find.text(line), findsOneWidget, reason: fact);
      }
      await scrollTo(tester, find.text('Wikipedia'));
      await tester.tap(find.text('Wikipedia'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 20000));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Official circular'));
      await tester.pumpAndSettle();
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
      await scrollTo(tester, find.text('Open in Maps'));
      await tester.tap(find.text('Open in Maps'));
      await tester.pumpAndSettle();
      expect(find.text("Couldn't open a maps app on this phone. The address was copied."), findsOneWidget);
      expect(copied, 'Nilkhet Road, Dhaka (23.734, 90.3929)');
    });

    testWidgets('a section without sourced facts says "Not yet collected"', (tester) async {
      await openTab(tester);
      await tester.tap(find.text('All universities'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('North South University'));
      await tester.pumpAndSettle();
      expect(find.text('Private · General'), findsOneWidget);
      expect(find.text('Not yet collected.'), findsWidgets);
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
      await scrollTo(tester, find.text('Admissions office · +880 2-5500000'));
      await tester.tap(find.text('Admissions office · +880 2-5500000'));
      await tester.pumpAndSettle();
      expect(find.text("Couldn't open it on this phone. The link was copied."), findsOneWidget);
      expect(copied, '+88025500000');
    });

    testWidgets('Bangla: Bangla labels, digits and dates', (tester) async {
      await openDu(tester, locale: const Locale('bn'));
      expect(find.text('সরকারি · সাধারণ · প্রতিষ্ঠা ১৯২১'), findsOneWidget);
      expect(find.text('এখন আবেদন চলছে'), findsOneWidget);
      expect(find.text('১,৮০০টি আসন'), findsOneWidget);
      expect(find.text('আবেদন ফি ৳১,০০০'), findsOneWidget);
      expect(find.text('পরীক্ষা ২৬ ডিসেম্বর ২০২৬'), findsOneWidget);
      expect(find.text('সূত্র: Wikipedia article · যাচাই ২০ ডিসেম্বর ২০২৬'), findsOneWidget);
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
        await scrollThrough(tester, 'page');
      });
    }
  });
}
