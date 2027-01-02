// F112: practice from the question bank in the whole app: the way in from Practice, whose questions, the subject, the
// chapter, one question at a time with "Answer not verified yet" on every one that needs it, the end; offline, refused,
// nothing found, the demo; EN and BN, light and dark, text scale 2.0 on a 360×690 phone.
import 'dart:async';

import 'package:flutter/rendering.dart' show SemanticsAction;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/router.dart';
import 'package:studyroom_course/app/routes.dart';
import 'package:studyroom_course/core/api/campus365_api.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/widgets/switch_row.dart';
import 'package:studyroom_course/features/bank/data/bank_controller.dart';
import 'package:studyroom_course/features/bank/domain/bank.dart';
import 'package:studyroom_course/features/bank/presentation/bank_run_screen.dart';
import 'package:studyroom_course/features/bank/presentation/bank_screen.dart';
import 'package:studyroom_course/features/bank/presentation/bank_setup_screen.dart';
import 'package:studyroom_course/features/practice/presentation/practice_screen.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/bank_fakes.dart';
import '../../helpers/real_fonts.dart';

void main() {
  late FakeBankRepository bank;
  late AppDatabase db;

  setUp(() => bank = FakeBankRepository());

  Future<void> open(
    WidgetTester tester, {
    String? location = Routes.bank,
    Locale locale = const Locale('en'),
    double textScale = 1,
    bool demo = false,
  }) async {
    await tester.pumpWidget(const SizedBox());
    db = memoryDatabase();
    await pumpApp(
      tester,
      locale: locale,
      textScale: textScale,
      token: demo ? null : 'test-token',
      database: db,
      bank: bank,
      overrides: [bankSeedProvider.overrideWithValue(() => 'seed')],
    );
    if (demo) {
      await tester.ensureVisible(find.text('Look around first'));
      await tester.tap(find.text('Look around first'));
      await tester.pumpAndSettle();
    }
    final router = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).read(routerProvider)
      ..go(Routes.practice);
    await tester.pumpAndSettle();
    if (location != null) {
      unawaited(router.push(location));
      await tester.pumpAndSettle();
    }
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    if (finder.evaluate().isEmpty) {
      final down = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last;
      await tester.drag(down, const Offset(0, 20000)); // from the top
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(finder, 150, scrollable: down);
    }
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder key(String value) => find.byKey(ValueKey(value));
  Future<void> start(WidgetTester tester, {String subject = 'physics'}) async {
    await tap(tester, key('bank-subject-$subject'));
    await tap(tester, key('bank-start'));
    expect(find.byType(BankRunScreen), findsOneWidget);
  }

  group('the way in', () {
    testWidgets('a row on Practice opens it; the page says it is for practice only', (tester) async {
      await open(tester, location: null);
      expect(bank.calls, isEmpty, reason: 'Practice itself asks the bank nothing');
      await tap(tester, key('hub-bank'));
      expect(find.byType(BankScreen), findsOneWidget);
      expect(screenTitle('Question bank'), findsOneWidget);
      expect(find.textContaining('Nothing here counts in your marks, readiness or streak'), findsOneWidget);
    });

    testWidgets('the demo has no row; the page says to sign in and asks nothing', (tester) async {
      await open(tester, location: null, demo: true);
      expect(key('hub-bank'), findsNothing);
      for (final route in [Routes.bank, Routes.bankSetup(subject: 'physics')]) {
        unawaited(
          ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).read(routerProvider).push(route),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('Sign in with your Campus365 account'), findsWidgets);
      }
      expect(bank.calls, isEmpty);
    });
  });

  group('whose questions', () {
    testWidgets('all at first; a university from the sheet narrows the subjects and the questions', (tester) async {
      await open(tester);
      expect(find.bySemanticsLabel('1,900 questions'), findsOneWidget); // written in bubbles
      expect(find.text('700 questions'), findsOneWidget);
      await tap(tester, key('bank-from'));
      await tap(tester, key('bank-university-RU'));
      expect(find.text('University of Rajshahi'), findsOneWidget);
      expect(find.bySemanticsLabel('800 questions'), findsOneWidget);
      expect(bank.calls, ['universities', 'subjects null', 'subjects RU']);
      await start(tester);
      expect(bank.calls.last, 'questions {university: RU, subject: physics, verified_only: true} x10 seed p1');
    });

    testWidgets('all subjects mixed: no chapters to choose, no subject asked', (tester) async {
      await open(tester);
      await tap(tester, key('bank-mixed'));
      expect(find.byType(BankSetupScreen), findsOneWidget);
      expect(find.text('Chapter'), findsNothing);
      await tap(tester, key('bank-start'));
      expect(bank.calls.last, 'questions {verified_only: true} x10 seed p1');
    });

    testWidgets('a chapter, a language, 20 questions, verified answers only: all asked for', (tester) async {
      await open(tester);
      await tap(tester, key('bank-subject-physics'));
      expect(find.text('Waves'), findsOneWidget, reason: "the English half of the bank's name");
      await tap(tester, key('bank-chapter-তরঙ্গ (Waves)'));
      await tap(tester, find.text('Bangla'));
      await tap(tester, key('count-20'));
      await tap(tester, key('bank-start'));
      expect(
        bank.calls.last,
        'questions {subject: physics, chapter: তরঙ্গ (Waves), language: bn, verified_only: true} x20 seed p1',
      );
    });

    testWidgets('verified answers only is on at first and says how many there are; off asks for all (D-096)', (
      tester,
    ) async {
      await open(tester);
      await tap(tester, key('bank-subject-physics'));
      final row = key('bank-verified-only');
      expect(tester.widget<SwitchRow>(row).value, isTrue);
      expect(
        find.descendant(of: row, matching: find.text('500 of 700 questions have a verified answer')),
        findsOneWidget,
      );
      await tap(tester, row);
      expect(tester.widget<SwitchRow>(row).value, isFalse);
      await tap(tester, key('bank-start'));
      expect(bank.calls.last, 'questions {subject: physics} x10 seed p1');
    });

    testWidgets('verified answers only in Bangla: the count, and what to do when there is none', (tester) async {
      bank.pages = {};
      await open(tester, locale: const Locale('bn'));
      await tap(tester, key('bank-subject-physics'));
      expect(find.text('৭০০টা প্রশ্নের মধ্যে ৫০০টার উত্তর যাচাই করা'), findsOneWidget);
      await tap(tester, key('bank-start'));
      expect(find.textContaining('“শুধু যাচাই করা উত্তর” বন্ধ করো').hitTestable(), findsOneWidget);
    });

    testWidgets('all subjects mixed: the count of all of them', (tester) async {
      await open(tester);
      await tap(tester, key('bank-mixed'));
      expect(find.text('800 of 1,200 questions have a verified answer'), findsOneWidget);
    });
  });

  group('repeated or once (F121)', () {
    testWidgets('the choice narrows the count, the subjects, the chapters and the questions', (tester) async {
      await open(tester);
      await tap(tester, find.text('Repeated'));
      expect(bank.calls.last, 'subjects null repeated');
      expect(find.bySemanticsLabel('75 questions'), findsOneWidget); // 60 and 15, in bubbles
      expect(find.text('60 questions'), findsOneWidget);
      expect(find.textContaining('two or more different tests'), findsOneWidget);
      await tap(tester, key('bank-from'));
      expect(find.text('800 questions'), findsNothing); // all its questions, not the repeated ones
      await tap(tester, key('bank-university-RU'));
      expect(bank.calls.last, 'subjects RU repeated'); // the choice stays with another university
      await tap(tester, key('bank-subject-physics'));
      expect(find.descendant(of: key('bank-setup-asked'), matching: find.text('Repeated')), findsOneWidget);
      expect(find.text('9 questions'), findsOneWidget);
      await tap(tester, key('bank-start'));
      expect(
        bank.calls.last,
        'questions {university: RU, subject: physics, verified_only: true, asked: repeated} x10 seed p1',
      );
    });

    testWidgets('once, all subjects mixed; then all again', (tester) async {
      await open(tester);
      await tap(tester, find.text('Once'));
      expect(find.textContaining('in one test only'), findsOneWidget);
      await tap(tester, key('bank-mixed'));
      await tap(tester, key('bank-start'));
      expect(bank.calls.last, 'questions {verified_only: true, asked: once} x10 seed p1');
      await open(tester);
      expect(find.bySemanticsLabel('1,900 questions'), findsOneWidget);
    });

    testWidgets('none repeated here: it says so', (tester) async {
      bank.noneRepeated = true;
      await open(tester);
      await tap(tester, find.text('Repeated'));
      expect(find.textContaining('No repeated question here.'), findsOneWidget);
      expect(key('bank-mixed'), findsNothing);
    });

    testWidgets('a repeated question: how many times, a tag for each test, the rest when asked for', (tester) async {
      final asked = [
        for (final (u, s) in [('DU', '2022-23'), ('JU', '2021-22'), ('RU', '2019-20'), ('BSc_Nursing', '2017-18')])
          {'university': u, 'unit': 'A', 'session': s},
      ];
      bank.pages[1] = [BankQuestion.tryParse(bankQuestionJson('q1', asked: asked, timesAsked: 4))!];
      await open(tester);
      await start(tester);
      expect(find.text('Came 4 times'), findsOneWidget);
      expect(find.text('DU · A · 2022-23'), findsOneWidget);
      expect(find.bySemanticsLabel('Came in: DU A 2022-23'), findsOneWidget);
      expect(find.text('BSc Nursing · A · 2017-18'), findsNothing);
      await tap(tester, find.text('1 more'));
      expect(find.text('BSc Nursing · A · 2017-18'), findsOneWidget);
      expect(key('bank-asked-more'), findsNothing);
    });

    for (final locale in const [Locale('en'), Locale('bn')]) {
      testWidgets('text 2.0 on 360×690 (${locale.languageCode}): the choice, and a question with four tags', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(360, 690);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final asked = [
          for (final s in ['2022-23', '2021-22', '2019-20', '2017-18']) {'university': 'DU', 'unit': 'A', 'session': s},
        ];
        bank.pages[1] = [BankQuestion.tryParse(bankQuestionJson('q1', asked: asked, timesAsked: 4))!];
        await open(tester, locale: locale, textScale: 2);
        await tap(tester, find.text(locale.languageCode == 'bn' ? 'বারবার আসা' : 'Repeated'));
        await tap(tester, key('bank-mixed'));
        await tap(tester, key('bank-start'));
        expect(tester.takeException(), isNull);
        expect(key('bank-came-times'), findsOneWidget);
        await tap(tester, key('bank-asked-more'));
        expect(tester.takeException(), isNull);
        await tester.scrollUntilVisible(key('bank-option-A'), 100, scrollable: find.byType(Scrollable).last);
        expect(key('bank-option-A'), findsOneWidget);
      });
    }

    testWidgets('the count could not be read: said so, not "loading"', (tester) async {
      await open(tester);
      bank.failWith = const CourseApiUnavailable('bank');
      await tap(tester, find.text('Repeated'));
      expect(find.bySemanticsLabel('Number of questions not known'), findsOneWidget);
      expect(find.bySemanticsLabel('Loading the question bank'), findsNothing);
    });

    testWidgets('no test known for sure: no tag at all', (tester) async {
      bank.pages[1] = [BankQuestion.tryParse(bankQuestionJson('q1', asked: const []))!];
      await open(tester);
      await start(tester);
      expect(key('bank-asked'), findsNothing);
    });
  });

  group('a question', () {
    testWidgets('"Answer not verified yet" stands on each question that needs it, before and after the answer', (
      tester,
    ) async {
      await open(tester);
      await start(tester);
      final mark = key('bank-not-verified');
      expect(find.text('Question 1 of 3'), findsOneWidget);
      expect(mark, findsNothing); // q1 is Campus365's own
      await tap(tester, key('bank-option-B'));
      expect(mark, findsNothing);
      await tap(tester, find.text('Next'));
      expect(find.descendant(of: mark, matching: find.text('Answer not verified yet')), findsOneWidget);
      await tap(tester, key('bank-option-A'));
      expect(find.descendant(of: mark, matching: find.text('Answer not verified yet')), findsOneWidget);
    });

    testWidgets('right, wrong and skipped, each with its words and the explanation; where it was asked', (
      tester,
    ) async {
      await open(tester);
      await start(tester);
      expect(find.text('RU · C · 2019-20'), findsOneWidget);
      expect(key('bank-came-times'), findsNothing);
      expect(find.byKey(const ValueKey('explanation-box')), findsNothing);
      await tap(tester, key('bank-option-B'));
      expect(find.text("That's right!"), findsOneWidget);
      expect(find.byKey(const ValueKey('explanation-box')), findsOneWidget);
      await tap(tester, find.text('Next'));
      await tap(tester, key('bank-option-A'));
      expect((find.text('Wrong').evaluate().length, find.text('It is B').evaluate().length), (1, 1));
      expect(find.text('Your answer'), findsOneWidget);
      expect(find.text('Correct answer'), findsOneWidget);
      await tap(tester, find.text('Next'));
      await tap(tester, find.text('Skip'));
      expect(find.text('Skipped'), findsOneWidget);
      await tap(tester, find.text('Finish'));
      for (final said in ['1, Right', '1, Wrong', '1, Skipped']) {
        expect(find.bySemanticsLabel(said), findsOneWidget, reason: said);
      }
      expect(find.text("The answer of 1 of these isn't verified yet"), findsOneWidget);
    });

    testWidgets('a passage stands over the question; a Bangla question has ক to ঘ', (tester) async {
      bank.pages = {
        1: [bankQuestion('q1', language: 'bn', passage: 'The passage')],
      };
      await open(tester);
      await start(tester);
      expect(find.descendant(of: key('bank-passage'), matching: find.text('Read this first')), findsOneWidget);
      expect(tester.getRect(key('bank-passage')).bottom, lessThan(tester.getRect(key('bank-option-A')).top));
      for (final letter in ['ক', 'খ', 'গ', 'ঘ']) {
        expect(find.text(letter), findsOneWidget);
      }
      expect(find.text(practiceNoteEn), findsOneWidget); // D-095
    });

    testWidgets('nothing is kept on the phone: no session, nothing queued, no mock or answer on Home', (tester) async {
      await open(tester);
      await start(tester);
      await tap(tester, key('bank-option-A'));
      expect(await tester.runAsync(() => db.select(db.examSessions).get()), isEmpty);
      expect(await tester.runAsync(() => db.select(db.examAnswers).get()), isEmpty);
    });

    testWidgets('the end says the XP it earned, or that it comes once online; nothing earned says nothing', (
      tester,
    ) async {
      Future<void> practise() async {
        await open(tester);
        await start(tester);
        await tap(tester, key('bank-option-B'));
        ProviderScope.containerOf(tester.element(find.byType(BankRunScreen)))
            .read(bankControllerProvider.notifier)
            .end();
        await tester.pumpAndSettle();
      }

      bank.onHandIn = (_) async => 12;
      await practise();
      expect(find.text('+12 XP'), findsOneWidget);
      bank.onHandIn = (_) async => 0;
      await practise();
      expect(key('bank-xp'), findsNothing);
      bank.onHandIn = (_) async => throw const CourseApiUnavailable('bank_practice');
      await practise();
      expect(find.text('Not connected: keep the app open and your XP will be added'), findsOneWidget);
      await tester.pumpWidget(const SizedBox()); // its timer ends with it
    });

    testWidgets('leaving asks; what was answered is summed up; nothing answered goes back to the choices', (
      tester,
    ) async {
      await open(tester);
      await start(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text("You'll see how you did so far."), findsOneWidget);
      await tap(tester, find.text('Keep going'));
      expect(find.text('Question 1 of 3'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tap(tester, key('bank-end'));
      expect(find.byType(BankSetupScreen), findsOneWidget);
      await tap(tester, key('bank-start'));
      await tap(tester, key('bank-option-B'));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tap(tester, key('bank-end'));
      expect(find.bySemanticsLabel('1, Right'), findsOneWidget);
      await tap(tester, key('bank-done'));
      expect(find.byType(BankSetupScreen), findsOneWidget);
    });

    testWidgets('once more: the next questions; offline it says so and the summary stays', (tester) async {
      bank
        ..total = 11
        ..pages = {
          1: [bankQuestion('q1')],
          2: [bankQuestion('q11', verified: false)],
        };
      await open(tester);
      await start(tester);
      await tap(tester, key('bank-option-B'));
      await tap(tester, find.text('Finish'));
      bank.failWith = const CourseApiUnavailable('bank');
      await tap(tester, key('bank-more'));
      expect(find.text('The question bank needs the internet. Connect and try again.').hitTestable(), findsOneWidget);
      bank.failWith = null;
      await tap(tester, key('bank-more'));
      expect(find.text('Stem of q11', findRichText: true), findsOneWidget);
      expect(key('bank-not-verified'), findsOneWidget);
    });
  });

  for (final wait in [0, 50, 150, 600]) {
    testWidgets('left while the questions are on their way ($wait ms): nothing opens', (tester) async {
      await open(tester);
      await tap(tester, key('bank-subject-physics'));
      final gate = Completer<void>();
      bank.gate = gate.future;
      await tester.ensureVisible(key('bank-start'));
      await tester.tap(key('bank-start'));
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pump(Duration(milliseconds: wait));
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.byType(BankRunScreen), findsNothing);
      expect(find.byType(BankScreen), findsOneWidget);
    });
  }

  for (final (locale, scale, words) in [
    (const Locale('en'), 1.0, 'Answer not verified yet'),
    (const Locale('bn'), 1.0, 'উত্তর এখনো যাচাই হয়নি'),
    (const Locale('en'), 2.0, 'Answer not verified yet'),
    (const Locale('bn'), 2.0, 'উত্তর এখনো যাচাই হয়নি'),
  ]) {
    testWidgets('the answer is never in view without "not verified yet" (${locale.languageCode}, text x$scale)', (
      tester,
    ) async {
      await tester.runAsync(loadRealFonts);
      tester.view.physicalSize = const Size(360, 690);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final semantics = tester.ensureSemantics();
      bank.pages = {
        1: [bankQuestion('q1', verified: false, passage: 'A passage of several sentences. ' * 6), bankQuestion('q2')],
      };
      await open(tester, locale: locale, textScale: scale);
      await start(tester);
      await tap(tester, key('bank-option-D'));
      final note = key('answer-note');
      expect(note.hitTestable(), findsOneWidget);
      expect(tester.widget<Text>(note).data, words);
      expect(tester.getSemantics(key('drill-outcome')).label, endsWith(words));
      await tap(tester, find.text(locale.languageCode == 'bn' ? 'পরেরটা' : 'Next'));
      await tap(tester, key('bank-option-B'));
      expect(note, findsNothing, reason: "q2's answer is Campus365's own");
      semantics.dispose();
    });
  }

  group('what goes wrong is said in view', () {
    for (final (what, error, words) in [
      ('offline', const CourseApiUnavailable('bank'), 'The question bank needs the internet. Connect and try again.'),
      ('a refusal', const CourseApiRequestError('bank', 500), "The question bank couldn't be opened. Try again."),
    ]) {
      testWidgets('$what: on the page with Try again, and over Start', (tester) async {
        bank.failWith = error;
        await open(tester);
        expect(find.text(words), findsOneWidget);
        bank.failWith = null;
        await tap(tester, find.text('Try again'));
        await tap(tester, key('bank-subject-physics'));
        bank.failWith = error;
        await tap(tester, key('bank-start'));
        expect(find.text(words).hitTestable(), findsOneWidget);
        expect(find.byType(BankRunScreen), findsNothing);
      });
    }

    testWidgets('nothing fits: it says so, and another choice takes the words away', (tester) async {
      bank.pages = {};
      await open(tester);
      await tap(tester, key('bank-subject-bangla'));
      await tap(tester, key('bank-start'));
      expect(find.textContaining('Switch off “Verified answers only”').hitTestable(), findsOneWidget);
      await tap(tester, key('bank-verified-only'));
      expect(find.textContaining('Switch off'), findsNothing);
      await tap(tester, key('bank-start'));
      expect(find.text('No question fits this choice. Change it a little.').hitTestable(), findsOneWidget);
      await tap(tester, key('count-20'));
      expect(find.text('No question fits this choice. Change it a little.'), findsNothing);
    });
  });

  testWidgets('Campus365 unreachable while the sign-in is renewed: the words about the internet', (tester) async {
    bank.failWith = const Campus365Unavailable('refresh');
    await open(tester);
    expect(find.text('The question bank needs the internet. Connect and try again.'), findsOneWidget);
  });

  testWidgets('a chosen university the bank no longer has: all of them again', (tester) async {
    await open(tester);
    final container = ProviderScope.containerOf(tester.element(find.byType(BankScreen)));
    container.read(bankUniversityChoiceProvider.notifier).set('GONE');
    await tester.pumpAndSettle();
    expect(find.text('All universities'), findsOneWidget);
    await start(tester);
    expect(bank.calls.last, 'questions {subject: physics, verified_only: true} x10 seed p1');
  });

  testWidgets('TalkBack: a university, a subject and a chapter read with their counts, each one control', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    final subject = tester.getSemantics(find.text('Physics'));
    expect(subject.label, 'Physics\n700 questions');
    expect(subject.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    await tap(tester, key('bank-subject-physics'));
    expect(
      tester.getSemantics(key('bank-chapter-তরঙ্গ (Waves)')),
      isSemantics(label: 'Waves, 40 questions', isChecked: false, isInMutuallyExclusiveGroup: true),
    );
    semantics.dispose();
  });

  testWidgets('in Bangla: the words, Bangla digits and the Bangla chapter names', (tester) async {
    await open(tester, locale: const Locale('bn'));
    expect(screenTitle('প্রশ্নব্যাংক'), findsOneWidget);
    expect(find.text('৭০০টা প্রশ্ন'), findsOneWidget);
    await tap(tester, key('bank-subject-physics'));
    expect(find.text('তরঙ্গ'), findsOneWidget);
    await tap(tester, key('bank-start'));
    expect(find.text('RU · C · ২০১৯-২০'), findsOneWidget);
    await tap(tester, find.text('বাদ দাও'));
    await tap(tester, find.text('পরেরটা'));
    expect(find.text('উত্তর এখনো যাচাই হয়নি'), findsOneWidget);
  });

  for (final locale in const [Locale('en'), Locale('bn')]) {
    for (final brightness in Brightness.values) {
      testWidgets('text scale 2.0 on 360×690 (${locale.languageCode}, ${brightness.name}): every page fits', (
        tester,
      ) async {
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        tester.view.physicalSize = const Size(360, 690);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        bank.pages = {
          1: [bankQuestion('q1', verified: false, passage: 'A long passage to read first, in words')],
        };
        Future<void> through() async {
          final down = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last;
          for (var i = 0; i < 12; i++) {
            await tester.drag(down, const Offset(0, -250));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          }
        }

        await open(tester, locale: locale, textScale: 2);
        await through();
        await open(
          tester,
          locale: locale,
          textScale: 2,
          location: Routes.bankSetup(subject: 'physics'),
        );
        await through();
        expect(key('bank-start').hitTestable(), findsOneWidget);
        await tester.tap(key('bank-start'));
        await tester.pumpAndSettle();
        await through();
        await tap(tester, key('bank-option-A'));
        await through();
        await tester.tap(find.text(locale.languageCode == 'bn' ? 'শেষ' : 'Finish'));
        await tester.pumpAndSettle();
        await through();
        expect(key('bank-done').hitTestable(), findsOneWidget);
      });
    }
  }

  testWidgets('Practice itself is as before: its own drills need no bank', (tester) async {
    await open(tester, location: null);
    expect(find.byType(PracticeScreen), findsOneWidget);
    expect(bank.calls, isEmpty);
  });
}
