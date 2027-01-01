// F061: "Report this question" on the review screen (FR-5.5, Q-07): signed in only; a reason is required, the note is
// optional; sent to course-service for the release the attempt was reviewed on; failures are said in the sheet and
// can be retried. EN and BN, text scale 2.0. No real server.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/router.dart';
import 'package:studyroom_course/core/api/campus365_api.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/auth/session.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/features/review/presentation/report_question.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/auth_fakes.dart';
import '../../helpers/exam_fakes.dart';
import '../../helpers/sync_fakes.dart';

/// "Question 2" and "প্রশ্ন ২" are both 2.
String _number(String title) =>
    title.split(' ').last.replaceAllMapped(RegExp('[০-৯]'), (m) => '${m[0]!.codeUnitAt(0) - 0x09E6}');

void main() {
  final t0 = DateTime.utc(2026, 12, 20, 9);
  late AppDatabase db;
  late FakeCourseApi api;
  late FakeCampus365Api c365;

  setUp(() {
    api = FakeCourseApi()..onSubmit = (_) async => throw const CourseApiUnavailable('attempts');
    c365 = FakeCampus365Api();
  });

  Future<void> open(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    double textScale = 1,
    bool demo = false,
  }) async {
    db = memoryDatabase();
    await tester.runAsync(
      () => seedSubmittedExam(
        db,
        attemptId: 'a2',
        startedAt: t0,
        demo: demo,
        ownerUid: demo ? null : testUid,
        answers: const {'q1': 'A', 'q2': 'C'},
        result: resultText(),
        bundle: paperText(noteCode: 'DU_A_2025-26', language: locale.languageCode),
      ),
    );
    await pumpApp(
      tester,
      locale: locale,
      textScale: textScale,
      database: db,
      token: demo ? null : 'test-token',
      uids: MemoryTokenStore(testUid),
      courseApi: api,
      api: c365,
    );
    if (demo) {
      final tryDemo = find.text(locale.languageCode == 'bn' ? 'আগে একটু ঘুরে দেখি' : 'Look around first');
      await tester.ensureVisible(tryDemo);
      await tester.tap(tryDemo);
      await tester.pumpAndSettle();
    }
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).read(routerProvider).go('/review/a2');
    await tester.pumpAndSettle();
  }

  Finder inCard(String title, Finder finder) =>
      find.descendant(of: find.byKey(ValueKey('review-question-${_number(title)}')), matching: finder);

  Future<void> tapReport(
    WidgetTester tester, {
    String card = 'Question 2',
    String label = 'Something wrong? Tell us',
  }) async {
    final button = inCard(card, find.text(label));
    await tester.scrollUntilVisible(
      button,
      150,
      scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  Finder sheet(Finder finder) => find.descendant(of: find.byType(BottomSheet), matching: finder);

  Future<void> choose(WidgetTester tester, String reason) async {
    await tester.tap(sheet(find.text(reason)));
    await tester.pumpAndSettle();
  }

  Future<void> send(WidgetTester tester, {String label = 'Send'}) async {
    final button = sheet(find.text(label));
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  bool sendEnabled(WidgetTester tester) =>
      tester.widget<ButtonStyleButton>(sheet(find.byWidgetPredicate((w) => w is ButtonStyleButton)).last).enabled;

  testWidgets('a reason, a note, Send: course-service gets this question of this release, with the token', (
    tester,
  ) async {
    await open(tester);
    await tapReport(tester);
    expect(sheet(find.text("What's wrong with question 2?")), findsOneWidget);
    expect(sheet(find.textContaining('reads every report')), findsOneWidget);
    expect(sendEnabled(tester), isFalse, reason: 'a reason is required');
    await choose(tester, 'The answer key is wrong');
    expect(sendEnabled(tester), isTrue);
    await tester.enterText(sheet(find.byType(TextField)), '  C is right, not B.  ');
    await send(tester);
    expect(api.reports, [
      {
        'note_code': 'DU_A_2025-26',
        'release': 'v1-test',
        'question_id': 'q2',
        'reason': 'wrong_answer',
        'note': 'C is right, not B.',
        'token': 'test-token',
      },
    ]);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('Thank you. Your report went to the Campus365 team.'), findsOneWidget);
    expect(inCard('Question 2', find.text('Reported. Report again')), findsOneWidget);
    final container = ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
    expect(container.read(reportedQuestionsProvider), {'DU_A_2025-26 q2'}, reason: 'only the one reported');
  });

  testWidgets('every reason has its wire name; a blank note is sent as none', (tester) async {
    await open(tester);
    const reasons = {
      'The answer key is wrong': 'wrong_answer',
      'The question itself is wrong': 'wrong_question',
      'A typo or spelling mistake': 'typo',
      "A figure or formula doesn't show properly": 'image',
      'Something else': 'other',
    };
    for (final (i, MapEntry(key: label, value: wire)) in reasons.entries.indexed) {
      await tapReport(tester, label: i == 0 ? 'Something wrong? Tell us' : 'Reported. Report again');
      await choose(tester, label);
      if (i == 1) await tester.enterText(sheet(find.byType(TextField)), '   ');
      await send(tester);
      expect(api.reports.last['reason'], wire);
      expect(api.reports.last['note'], isNull);
    }
    expect(api.reports, hasLength(5));
  });

  testWidgets('offline: said in the sheet, which stays with the reason and note; Send again works', (tester) async {
    api.onReport = () async => throw const CourseApiUnavailable('reports');
    await open(tester);
    await tapReport(tester);
    await choose(tester, 'A typo or spelling mistake');
    await tester.enterText(sheet(find.byType(TextField)), 'spelling');
    await send(tester);
    expect(sheet(find.text("The report couldn't be sent. Check your internet and try again.")), findsOneWidget);
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(sheet(find.text('spelling')), findsOneWidget);
    api.onReport = () async {};
    await send(tester);
    expect(find.byType(BottomSheet), findsNothing);
    expect(api.reports.map((r) => (r['reason'], r['note'])), [('typo', 'spelling'), ('typo', 'spelling')]);
    expect(inCard('Question 2', find.text('Reported. Report again')), findsOneWidget);
  });

  testWidgets('404: this version of the paper is not on the server, said so; not marked reported', (tester) async {
    api.onReport = () async => throw const CourseApiNotFound('reports', 404);
    await open(tester);
    await tapReport(tester);
    await choose(tester, 'Something else');
    await send(tester);
    expect(sheet(find.textContaining("isn't on the server")), findsOneWidget);
    await tester.tapAt(const Offset(10, 10)); // close the sheet
    await tester.pumpAndSettle();
    expect(inCard('Question 2', find.text('Something wrong? Tell us')), findsOneWidget);
  });

  testWidgets('another refusal (e.g. 422): "couldn\'t be sent, try later"', (tester) async {
    api.onReport = () async => throw const CourseApiRequestError('reports', 422);
    await open(tester);
    await tapReport(tester);
    await choose(tester, 'Something else');
    await send(tester);
    expect(sheet(find.text("The report couldn't be sent. Try again later.")), findsOneWidget);
  });

  testWidgets('a refused token is refreshed once and the report sent again with the fresh one (Rule I4)', (
    tester,
  ) async {
    c365.onRefresh = () async => 'fresh-token';
    c365.meByToken['fresh-token'] = () async => testUser;
    api.onReport = () async {
      if (api.reports.length == 1) throw const CourseApiUnauthorized('reports', 401);
    };
    await open(tester);
    await tapReport(tester);
    await choose(tester, 'Something else');
    await send(tester);
    expect(api.reports.map((r) => r['token']), ['test-token', 'fresh-token']);
    expect(find.text('Thank you. Your report went to the Campus365 team.'), findsOneWidget);
  });

  testWidgets("a refresh that can't reach Campus365: said, still signed in", (tester) async {
    c365.onRefresh = () async => throw const Campus365Unavailable('refresh');
    api.onReport = () async => throw const CourseApiUnauthorized('reports', 401);
    await open(tester);
    await tapReport(tester);
    await choose(tester, 'Something else');
    await send(tester);
    expect(sheet(find.text("Campus365 can't be reached. Check your internet and try again.")), findsOneWidget);
    final session = ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(sessionProvider);
    expect(session.value, isA<SignedIn>());
  });

  testWidgets('the note is at most 500 characters', (tester) async {
    await open(tester);
    await tapReport(tester);
    await choose(tester, 'Something else');
    await tester.enterText(sheet(find.byType(TextField)), 'x' * 600);
    await send(tester);
    expect((api.reports.single['note']! as String).length, 500);
  });

  testWidgets('the demo has no account: it says to sign in, and sends nothing', (tester) async {
    await open(tester, demo: true);
    await tapReport(tester);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('Sign in with your Campus365 account to report a question.'), findsOneWidget);
    expect(api.reports, isEmpty);
  });

  testWidgets('Bangla: the button, the sheet with Bangla digits, the reasons and the thanks', (tester) async {
    await open(tester, locale: const Locale('bn'));
    await tapReport(tester, card: 'প্রশ্ন ২', label: 'ভুল মনে হলে জানাও');
    expect(sheet(find.text('২ নম্বর প্রশ্নে কী সমস্যা?')), findsOneWidget);
    await choose(tester, 'উত্তর ভুল দেওয়া আছে');
    await send(tester, label: 'পাঠাও');
    expect(api.reports.single['reason'], 'wrong_answer');
    expect(find.text('ধন্যবাদ। তোমার কথা Campus365 টিমের কাছে গেছে।'), findsOneWidget);
  });

  for (final locale in const [Locale('en'), Locale('bn')]) {
    testWidgets(
      'text scale 2.0 on 360×690 (${locale.languageCode}): the sheet scrolls, nothing overflows, Send works',
      (tester) async {
        tester.view.physicalSize = const Size(360, 690);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final bn = locale.languageCode == 'bn';
        await open(tester, locale: locale, textScale: 2);
        await tapReport(
          tester,
          card: bn ? 'প্রশ্ন ২' : 'Question 2',
          label: bn ? 'ভুল মনে হলে জানাও' : 'Something wrong? Tell us',
        );
        expect(tester.takeException(), isNull);
        final reason = sheet(find.text(bn ? 'অন্য কিছু' : 'Something else'));
        await tester.ensureVisible(reason);
        await tester.pumpAndSettle();
        await tester.tap(reason);
        await tester.pumpAndSettle();
        await send(tester, label: bn ? 'পাঠাও' : 'Send');
        expect(tester.takeException(), isNull);
        expect(api.reports.single['reason'], 'other');
      },
    );
  }

  // Review round 1 (F061): the note is limited in code points, as course-service counts it.
  testWidgets('a long Bangla note with conjuncts is cut to 500 code points, at a whole character', (tester) async {
    const conjuncts = 'ক্ষত্রিয়'; // 3 characters on screen, 8 code points
    await open(tester, locale: const Locale('bn'));
    await tapReport(tester, card: 'প্রশ্ন ২', label: 'ভুল মনে হলে জানাও');
    await choose(tester, 'অন্য কিছু');
    await tester.enterText(sheet(find.byType(TextField)), conjuncts * 100);
    await tester.pump();
    expect(sheet(find.text('৫০০/৫০০')), findsNothing, reason: 'cut at a whole character: below 500 here');
    await send(tester, label: 'পাঠাও');
    final note = api.reports.single['note']! as String;
    expect(note.runes.length, lessThanOrEqualTo(500));
    expect(note.runes.length, greaterThan(490));
    expect((conjuncts * 100).startsWith(note), isTrue);
    expect(note.characters.length, lessThan(note.runes.length), reason: 'the test really has multi-code-point text');
  });

  test(
    'CodePointLimit: within the limit unchanged; past it at the end cut to whole characters; in the middle refused',
    () {
      const limit = CodePointLimit(5);
      TextEditingValue at(String text, [int? offset]) => TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: offset ?? text.length),
      );
      expect(limit.formatEditUpdate(at(''), at('abcde')).text, 'abcde');
      expect(limit.formatEditUpdate(at('abc'), at('abcক্ষ')).text, 'abc', reason: 'ক্ষ is 3 code points: 6 > 5');
      expect(limit.formatEditUpdate(at('ab'), at('abcdefg')).text, 'abcde');
      final old = at('abcde', 2);
      expect(limit.formatEditUpdate(old, at('abXcde', 3)), old);
    },
  );

  testWidgets('"Reported" is forgotten at sign-out: another student never sees it', (tester) async {
    await open(tester);
    await tapReport(tester);
    await choose(tester, 'Something else');
    await send(tester);
    final container = ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
    expect(container.read(reportedQuestionsProvider), {'DU_A_2025-26 q2'});
    await container.read(sessionProvider.notifier).signOut();
    await tester.pumpAndSettle();
    expect(container.read(reportedQuestionsProvider), isEmpty);
  });
}
