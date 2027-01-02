// F114: a university or admission test that only the question bank has, as the target: listed in the picker for a
// signed-in student, and its Home, Past papers, Practice and Progress without papers, mocks or readiness. EN and BN,
// made-up questions.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/router.dart';
import 'package:studyroom_course/app/routes.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/db/exam_store.dart';
import 'package:studyroom_course/features/bank/presentation/bank_screen.dart';
import 'package:studyroom_course/features/bank/presentation/bank_setup_screen.dart';
import 'package:studyroom_course/features/course_home/presentation/bank_home.dart';
import 'package:studyroom_course/features/exam/data/exam_screens_data.dart';
import 'package:studyroom_course/features/exam/presentation/exam_screen.dart';
import 'package:studyroom_course/features/onboarding/domain/targets.dart';
import 'package:studyroom_course/features/onboarding/presentation/target_screen.dart';
import 'package:studyroom_course/features/papers/data/catalog.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/auth_fakes.dart';
import '../../helpers/bank_fakes.dart';
import '../../helpers/catalog_fixtures.dart';
import '../../helpers/exam_fakes.dart';
import '../../helpers/guide_fakes.dart';
import '../../helpers/papers_fakes.dart';
import '../../helpers/real_fonts.dart';
import '../../helpers/sync_fakes.dart';

void main() {
  late MemoryTargetStore target;
  late FakePapersRepository papers;
  late FakeBankRepository bank;

  setUp(() {
    target = MemoryTargetStore('bank:RU');
    papers = FakePapersRepository();
    bank = FakeBankRepository();
  });

  Finder key(String value) => find.byKey(ValueKey(value));

  Future<void> open(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    double textScale = 1,
    String? token = 'test-token',
    AppDatabase? database,
    FakeGuideRepository? guide,
    DateTime? now,
  }) => pumpApp(
    tester,
    locale: locale,
    textScale: textScale,
    token: token,
    target: target,
    papers: papers,
    bank: bank,
    database: database,
    guide: guide,
    examClock: now == null ? null : FakeExamClock(now),
    courseApi: FakeCourseApi(), // nothing practised yet (F133)
  );

  ProviderContainer container(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));

  Future<void> go(WidgetTester tester, String location) async {
    container(tester).read(routerProvider).go(location);
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  test('the stored target names a course or a university of the bank, never both', () {
    expect(bankTargetCode(bankTargetId('BSc_Nursing')), 'BSc_Nursing');
    expect(bankTargetCode('DU-A-bn'), isNull);
    expect(bankTargetCode(null), isNull);
  });

  group('choosing it', () {
    setUp(() => target = MemoryTargetStore());

    for (final (locale, heading, hint, name, count) in [
      (
        const Locale('en'),
        'Other universities and admission tests',
        'Practice questions only for now. There are no mock exams yet.',
        'University of Rajshahi',
        '800 questions',
      ),
      (
        const Locale('bn'),
        'অন্য বিশ্ববিদ্যালয় ও ভর্তি পরীক্ষা',
        'আপাতত শুধু অনুশীলনের প্রশ্ন আছে। মক পরীক্ষা এখনো নেই।',
        'রাজশাহী বিশ্ববিদ্যালয়',
        '৮০০টা প্রশ্ন',
      ),
    ]) {
      testWidgets('listed under those with papers, saved and opened (${locale.languageCode})', (tester) async {
        await open(tester, locale: locale);
        expect(key('target-DU'), findsOneWidget);
        expect(find.text(heading), findsOneWidget);
        expect(find.text(hint), findsOneWidget);
        expect(key('target-bank-DU'), findsNothing, reason: 'it has papers: once, above');
        expect(find.descendant(of: key('target-bank-RU'), matching: find.text(name)), findsOneWidget);
        expect(find.descendant(of: key('target-bank-RU'), matching: find.text(count)), findsOneWidget);
        await tap(tester, key('target-bank-RU'));
        expect(target.courseId, 'bank:RU');
        expect(find.byType(BankHome), findsOneWidget);
      });
    }

    testWidgets('their list failing leaves DU to choose, and can be tried again', (tester) async {
      bank.failWith = const CourseApiUnavailable('bank');
      await open(tester);
      expect(key('target-DU'), findsOneWidget);
      expect(key('target-bank-RU'), findsNothing);
      bank.failWith = null;
      await tap(tester, key('target-others-retry'));
      expect(key('target-bank-RU'), findsOneWidget);
    });

    testWidgets('the demo has no question bank: nothing is listed or asked', (tester) async {
      await open(tester, token: null);
      await tap(tester, find.text('Look around first'));
      expect(find.byType(TargetScreen), findsOneWidget);
      expect(find.text('Other universities and admission tests'), findsNothing);
      expect(bank.calls, isEmpty);
    });
  });

  testWidgets('the demo after an expired session: choose a target, not a dead end', (tester) async {
    await open(tester, token: null);
    await tap(tester, find.text('Look around first'));
    expect(find.byType(TargetScreen), findsOneWidget);
    expect(find.byType(BankHome), findsNothing);
    expect(bank.calls, isEmpty);
    await tap(tester, key('target-DU'));
    await tap(tester, key('target-unit-B'));
    expect(target.courseId, 'DU-B-bn');
  });

  group('the target', () {
    testWidgets('Home: its questions, no mocks, no readiness; Start practises its own questions', (tester) async {
      await open(tester);
      expect(screenTitle('University of Rajshahi'), findsOneWidget);
      expect(find.text('800 questions to practise'), findsOneWidget);
      expect(find.text('It has no mock exams yet, so there is no readiness estimate.'), findsOneWidget);
      expect(key('home-mission'), findsNothing);
      await tap(tester, key('bank-home-start'));
      expect(find.byType(BankSetupScreen), findsOneWidget);
      await tap(tester, key('bank-start'));
      expect(bank.calls.last, startsWith('questions {university: RU, verified_only: true}'));
    });

    testWidgets('course-service is never asked for it as a course, on any tab', (tester) async {
      await open(tester);
      for (final tab in [Routes.papers, Routes.practice, Routes.progress, Routes.universities, Routes.home]) {
        await go(tester, tab);
      }
      await openProfile(tester);
      expect(find.text('University of Rajshahi'), findsOneWidget);
      expect(key('profile-stat-mocks'), findsNothing);
      expect(papers.detailCalls, 0);
      await expectLater(
        container(tester).read(startSheetProvider('DU_A_2025-26').future),
        throwsA(isA<PaperNotInCourse>()),
      );
    });

    testWidgets('its own admission dates come first', (tester) async {
      await open(
        tester,
        guide: FakeGuideRepository.of(
          guideJson([
            for (final (id, day) in [('DU', '2099-01-05'), ('RU', '2099-03-01')])
              university(
                id,
                extra: {
                  'sources': [source('s1'), source('circ')],
                  'units': [unit('A', exam: day)],
                },
              ),
          ]),
        ),
      );
      final ru = tester.getTopLeft(find.textContaining(': RU')).dy;
      expect(ru, lessThan(tester.getTopLeft(find.textContaining(': DU')).dy));
    });

    testWidgets('the guide writes its code another way: its own dates still come first', (tester) async {
      target = MemoryTargetStore('bank:JnU');
      await open(
        tester,
        guide: FakeGuideRepository.of(
          guideJson([
            for (final (id, day) in [('BUP', '2099-01-05'), ('RUET', '2099-01-07'), ('JNU', '2099-01-08')])
              university(
                id,
                extra: {
                  'sources': [source('s1'), source('circ')],
                  'units': [unit('A', exam: day)],
                },
              ),
          ]),
        ),
      );
      expect(
        tester.getTopLeft(find.textContaining(': JNU')).dy,
        lessThan(tester.getTopLeft(find.textContaining(': BUP')).dy),
      );
    });

    testWidgets('Practice closes a drill left open under the target before', (tester) async {
      final db = memoryDatabase();
      await tester.runAsync(
        () => seedRunningExam(db, noteCode: 'DU_A_2025-26', endAt: DateTime.utc(2027, 1, 1, 10), drill: true),
      );
      expect(await tester.runAsync(() => ExamStore(db).openDrills()), hasLength(1));
      await open(tester, database: db);
      await go(tester, Routes.practice);
      await tester.runAsync(() async {
        expect(await ExamStore(db).openDrills(), isEmpty);
      });
    });

    for (final (route, words) in [
      (Routes.papers, 'There are no past papers here to take as a mock yet'),
      (Routes.progress, 'Nothing to show yet'),
    ]) {
      testWidgets('$route says there are no mocks, and leads to practice or another target', (tester) async {
        await open(tester);
        await go(tester, route);
        expect(find.text(words), findsOneWidget);
        await tap(tester, key('bank-practise'));
        expect(key('bank-subject-physics'), findsOneWidget);
        await go(tester, route);
        await tap(tester, key('bank-change-target'));
        expect(find.byType(TargetScreen), findsOneWidget);
        await tap(tester, key('target-DU'));
        await tap(tester, key('target-unit-B'));
        expect(target.courseId, 'DU-B-bn');
        expect(find.text(words), findsNothing, reason: 'DU has papers');
      });
    }

    testWidgets('Practice: its subjects, and the rest of the bank opens at it', (tester) async {
      await open(tester);
      await go(tester, Routes.practice);
      expect(bank.calls, contains('subjects RU'));
      await tap(tester, key('bank-subject-physics'));
      expect(find.byType(BankSetupScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tap(tester, key('bank-others'));
      expect(find.byType(BankScreen), findsOneWidget);
      expect(find.descendant(of: key('bank-from'), matching: find.text('University of Rajshahi')), findsOneWidget);
    });

    testWidgets('a course as the target: the bank opens at all universities, as before', (tester) async {
      target = MemoryTargetStore('DU-A-bn');
      await open(tester);
      unawaited(container(tester).read(routerProvider).push(Routes.bank));
      await tester.pumpAndSettle();
      expect(find.descendant(of: key('bank-from'), matching: find.text('All universities')), findsOneWidget);
    });

    testWidgets('offline: named, said why, tried again', (tester) async {
      bank.failWith = const CourseApiUnavailable('bank');
      await open(tester);
      expect(screenTitle('University of Rajshahi'), findsOneWidget);
      expect(find.text('The question bank needs the internet. Connect and try again.'), findsOneWidget);
      bank.failWith = null;
      await tap(tester, key('bank-home-retry'));
      expect(key('bank-home-start'), findsOneWidget);
    });

    testWidgets('no longer in the bank: choose again', (tester) async {
      target = MemoryTargetStore('bank:GONE');
      await open(tester);
      expect(find.text('The question bank no longer has this one. Choose a target again.'), findsOneWidget);
      expect(find.textContaining('no mock exams yet'), findsNothing);
      await tap(tester, key('bank-home-target'));
      expect(find.byType(TargetScreen), findsOneWidget);
    });

    group('its university has papers of some units by now (F115)', () {
      setUp(
        () => papers = FakePapersRepository(
          courses: [
            CourseSummary.fromJson({
              ...courseJson(id: 'RU-A-bn', setCount: 6),
              'university_code': 'RU',
              'unit_code': 'A',
            }),
          ],
          sets: {
            'RU-A-bn': [testSet('RU_A_2025-26_G1', '2025-26')],
          },
        ),
      );

      testWidgets('Home and Past papers say so and lead to them; practice stays', (tester) async {
        await open(tester);
        expect(find.text('Part of it has mock exams now.'), findsOneWidget);
        expect(find.textContaining('no mock exams yet'), findsNothing);
        expect(key('bank-home-start'), findsOneWidget);
        await go(tester, Routes.papers);
        expect(find.text('Part of it has past papers now'), findsOneWidget);
        await go(tester, Routes.home);
        await tap(tester, key('bank-home-mocks'));
        await tap(tester, key('target-RU'));
        await tap(tester, key('target-unit-A'));
        expect(target.courseId, 'RU-A-bn');
        expect(find.byType(BankHome), findsNothing);
      });

      testWidgets('a student of another of its units can still choose it', (tester) async {
        target = MemoryTargetStore();
        await open(tester);
        expect(key('target-bank-RU'), findsNothing, reason: 'it is above, with its papers');
        await tap(tester, key('target-RU'));
        expect(find.text('800 questions of all its units to practise, no mock exams yet'), findsOneWidget);
        await tap(tester, key('target-other-unit'));
        expect(target.courseId, 'bank:RU');
        expect(find.byType(BankHome), findsOneWidget);
      });
    });

    testWidgets('an exam still running comes first', (tester) async {
      final db = memoryDatabase();
      final now = DateTime.utc(2027, 1, 1, 10);
      await tester.runAsync(
        () => seedRunningExam(db, noteCode: 'DU_A_2025-26', endAt: now.add(const Duration(minutes: 30))),
      );
      await open(tester, database: db, now: now);
      expect(key('bank-home-start'), findsNothing);
      await tester.tap(key('bank-home-exam'));
      await tester.pumpAndSettle();
      expect(find.byType(ExamScreen), findsOneWidget);
    });
  });

  for (final locale in const [Locale('en'), Locale('bn')]) {
    testWidgets('text x2.0 on a 360x690 phone: every page fits (${locale.languageCode})', (tester) async {
      await tester.runAsync(loadRealFonts);
      tester.view.physicalSize = const Size(360, 690);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await open(tester, locale: locale, textScale: 2);
      for (final tab in [Routes.papers, Routes.practice, Routes.progress, Routes.home]) {
        await go(tester, tab);
        expect(tester.takeException(), isNull, reason: tab);
      }
      unawaited(container(tester).read(routerProvider).push(Routes.target));
      await tester.pumpAndSettle();
      await tester.ensureVisible(key('target-bank-RU'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
