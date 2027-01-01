// F045, the L3 gate (Testing_Standards §1, NFR-R1, NFR-R2): the whole app on an emulator or the phone, through its
// screens, with the real router, assets, rules, clocks and drift on Android.
//
//  1. Demo: Look around first → target → Papers → start a real past paper → answer right, answer wrong, flag → the app is
//     closed and opened again over the same database → Back to the exam: the same attempt, answers, flag and end
//     time kept, the timer still running → Submit →
//     result (counted from the paper's own answer key) → Review with its filters. Nothing is sent.
//  2. Signed in, against the local stack (`infra/docker-compose.e2e.yml`: course-service with a fake Campus365 that
//     accepts only the synthetic `e2e-token`): sign in → the targets and papers from course-service → a mock →
//     submitted and checked by the server. Skipped unless `--dart-define=E2E_STACK=true` (scripts/verify.sh e2e).
//
// Each launch uses a database file of its own in the app's cache folder; the app's own database is never touched.
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/app.dart';
import 'package:studyroom_course/app/locale.dart';
import 'package:studyroom_course/core/api/campus365_api.dart';
import 'package:studyroom_course/core/auth/token_store.dart';
import 'package:studyroom_course/core/config/app_config.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/db/exam_store.dart';
import 'package:studyroom_course/features/exam/presentation/exam_screen.dart';
import 'package:studyroom_course/features/papers/data/papers_repository.dart';
import 'package:studyroom_course/features/onboarding/data/onboarding_controller.dart';
import 'package:studyroom_course/features/result/presentation/result_screen.dart';
import 'package:studyroom_course/features/review/presentation/review_screen.dart';

import '../test/helpers/auth_fakes.dart';

/// Set by scripts/verify.sh e2e once the local stack with the fake Campus365 is up.
const _stack = bool.fromEnvironment('E2E_STACK');
const _courseApiBase = String.fromEnvironment('COURSE_API_BASE', defaultValue: 'http://10.0.2.2:8100');

/// Synthetic, and the only token apps/backend/tests/e2e/fake_campus365.py accepts (Campus365_Integration §7).
const _e2eToken = 'e2e-token';
const _e2eUser = Campus365User(uid: '00000000-0000-4000-8000-0000000000e2', username: 'e2e-student');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late Directory dir;
  AppDatabase? open;

  setUp(() async {
    dir = Directory('${Directory.systemTemp.path}/f045_${DateTime.now().microsecondsSinceEpoch}');
    await dir.create(recursive: true);
  });

  tearDown(() async {
    await open?.close();
    open = null;
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  /// One launch of the app over the database file in [dir]; the previous launch's widgets and database are gone.
  Future<void> launch(
    WidgetTester tester, {
    required AppConfig config,
    required FakeCampus365Api c365,
    required MemoryTokenStore tokens,
    required MemoryTokenStore uids,
  }) async {
    await tester.pumpWidget(const SizedBox()); // the previous ProviderScope is disposed
    await open?.close();
    final db = AppDatabase(
      driftDatabase(
        name: 'f045',
        native: DriftNativeOptions(databasePath: () async => '${dir.path}/app.sqlite'),
      ),
    );
    open = db;
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          appLocaleProvider.overrideWith(() => FixedLocale(const Locale('en'))),
          appConfigProvider.overrideWithValue(config),
          appDatabaseProvider.overrideWithValue(db),
          campus365ApiProvider.overrideWithValue(c365),
          tokenStoreProvider.overrideWithValue(tokens),
          uidStoreProvider.overrideWithValue(uids),
          onboardingProvider.overrideWith(_SeenOnboarding.new),
        ],
        child: const App(),
      ),
    );
    await settle(tester);
  }

  testWidgets('demo: take a real paper, close and reopen the app mid-exam, submit, result, review', (tester) async {
    final bundle = (await DemoPapersRepository().bundle('DU_A_2025-26_EN')).decode();
    final questions = (bundle['questions']! as List).cast<Map<String, Object?>>();
    final first = questions[0], second = questions[1], third = questions[2];
    expect([first['held'], second['held'], third['held']], [false, false, false], reason: 'the check answers 1-3');
    final held = questions.where((q) => q['held'] == true).length;
    final bonus = questions.where((q) => q['bonus_reason'] != null).length;
    expect(bonus, 0, reason: 'the expected counts below assume no bonus question');
    final right = first['answer']! as String;
    final wrong = ['A', 'B', 'C', 'D'].firstWhere((l) => l != second['answer']);
    final counted = questions.length - held;
    const config = AppConfig(
      courseApiBase: 'http://course.invalid',
      c365ApiBase: 'https://c365.invalid',
      demoMode: true,
    );
    final c365 = FakeCampus365Api();
    final tokens = MemoryTokenStore(), uids = MemoryTokenStore();

    await launch(tester, config: config, c365: c365, tokens: tokens, uids: uids);
    await tapText(tester, 'Look around first');
    await chooseTarget(tester, unit: 'Unit A', version: 'English version');
    await openPaper(tester, '2025–26');
    expect(find.byType(ExamScreen), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Question 1 of ${questions.length}\$')), findsOneWidget);

    await tapOption(tester, right);
    await tapText(tester, 'Next');
    await tapOption(tester, wrong);
    await tapText(tester, 'Next');
    await tapText(tester, 'Flag');
    expect(find.text('2 of ${questions.length} answered'), findsOneWidget);
    final before = (await ExamStore(open!).running())!;
    final leftBefore = _timeLeft(tester);

    // Closed and opened again: a new app over the same file. The demo session itself is not kept (FR-1.2).
    await launch(tester, config: config, c365: c365, tokens: tokens, uids: uids);
    await tapText(tester, 'Look around first');
    await tapText(tester, 'Back to the exam');
    expect(find.byType(ExamScreen), findsOneWidget);
    expect(find.text('2 of ${questions.length} answered'), findsOneWidget);
    final after = (await ExamStore(open!).running())!;
    expect(after.attemptId, before.attemptId, reason: 'the same attempt, restored from the database file');
    expect(after.endAt, before.endAt, reason: 'reopening never moves the end time (NFR-R2)');
    expect(_timeLeft(tester), lessThanOrEqualTo(leftBefore), reason: 'the timer kept running');
    expect(find.bySemanticsLabel(RegExp('Question 1 of ${questions.length}\$')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^Option $right, chosen')), findsOneWidget);
    await tapText(tester, 'Next');
    expect(find.bySemanticsLabel(RegExp('^Option $wrong, chosen')), findsOneWidget);
    await tapText(tester, 'Next');
    expect(find.text('Flagged'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^Option [A-D], chosen')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('exam-submit')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('exam-submit-confirm')));
    await settle(tester);
    expect(find.byType(ResultScreen), findsOneWidget);
    final negative = bundle['negative_marking']! as num;
    final perCorrect = await _markPerCorrect();
    expect(find.bySemanticsLabel(_markLabel(perCorrect - negative)), findsOneWidget);
    expect(find.textContaining(' out of $counted · took '), findsOneWidget);
    expect(find.bySemanticsLabel('1, Right'), findsOneWidget);
    expect(find.bySemanticsLabel('1, Wrong'), findsOneWidget);
    expect(find.bySemanticsLabel('${counted - 2}, Blank'), findsOneWidget);
    expect(find.bySemanticsLabel('$held, Not scored'), held > 0 ? findsOneWidget : findsNothing);
    await reveal(tester, find.text('Demo: kept on this phone only.'));

    await tapText(tester, 'See what went wrong');
    expect(find.byType(ReviewScreen), findsOneWidget);
    expect(find.text('Wrong (1)'), findsOneWidget);
    expect(find.text('Flagged (1)'), findsOneWidget);
    expect(find.text('Blank (${counted - 2})'), findsOneWidget);
    expect(find.byKey(const ValueKey('review-question-2')), findsOneWidget, reason: 'the wrong one, and only it');
    expect(find.byKey(const ValueKey('review-question-1')), findsNothing);
    // The option's own text follows its label in the same semantics node.
    expect(find.bySemanticsLabel(RegExp('^Option $wrong, Your answer\\b')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp("^Option ${second['answer']}, Correct answer\\b")), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^Option [A-D], Your answer, Correct answer')), findsNothing);

    expect(await ExamStore(open!).queuedCount(), 0, reason: 'a demo mock is never queued for course-service');
    expect(c365.calls, isEmpty, reason: 'the demo never calls Campus365');
  });

  testWidgets(
    'signed in against the local stack: targets and papers from course-service, a mock checked by the server',
    (tester) async {
      final config = AppConfig(courseApiBase: _courseApiBase, c365ApiBase: 'https://c365.invalid', demoMode: true);
      final c365 = FakeCampus365Api()
        ..onLogin = (() async => _e2eToken)
        ..meByToken = {_e2eToken: () async => _e2eUser};
      final tokens = MemoryTokenStore(), uids = MemoryTokenStore();
      // The local stack serves the release imported from the question bank, the one the APK ships for the demo.
      final key =
          ((await DemoPapersRepository().bundle('DU_A_2025-26_EN')).decode()['questions']! as List).first as Map;
      final rightFirst = key['answer'] == 'A';

      await launch(tester, config: config, c365: c365, tokens: tokens, uids: uids);
      await tester.enterText(find.byType(TextField).at(0), 'e2e@example.com');
      await tester.enterText(find.byType(TextField).at(1), 'e2e-password');
      await tapText(tester, 'Sign in');
      expect(tokens.token, _e2eToken);
      await chooseTarget(tester, unit: 'Unit A', version: 'English version');
      await openPaper(tester, '2025–26');
      expect(find.byType(ExamScreen), findsOneWidget);
      await tapOption(tester, 'A');
      await tester.tap(find.byKey(const ValueKey('exam-submit')));
      await settle(tester);
      await tester.tap(find.byKey(const Key('exam-submit-confirm')));
      await settle(tester);
      expect(find.byType(ResultScreen), findsOneWidget);
      await reveal(tester, find.text('Checked by the server.'));
      expect(find.bySemanticsLabel('${rightFirst ? 1 : 0}, Right'), findsOneWidget);
      expect(find.bySemanticsLabel('${rightFirst ? 0 : 1}, Wrong'), findsOneWidget);
      final negative = (await DemoPapersRepository().bundle('DU_A_2025-26_EN')).decode()['negative_marking']! as num;
      final mark = rightFirst ? await _markPerCorrect() : -negative;
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('result-mark')),
        -150,
        scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first,
      );
      await settle(tester);
      expect(find.bySemanticsLabel(_markLabel(mark)), findsOneWidget, reason: "the server's mark");
      expect(await ExamStore(open!).queuedCount(), 0, reason: 'sent and accepted');
      expect(uids.token, _e2eUser.uid);
    },
    skip: !_stack,
  );
}

/// `mark_per_correct` from the grading rules the app ships (content/grading/rules.json, the single source).
Future<num> _markPerCorrect() async {
  final rules = jsonDecode(await rootBundle.loadString('assets/grading/rules.json')) as Map<String, Object?>;
  return num.parse(rules['mark_per_correct']! as String);
}

/// The result's mark as screen readers hear it: "Mark 0.75, …" ("−" for a negative mark).
RegExp _markLabel(num mark) {
  final text = mark.abs().toStringAsFixed(2);
  return RegExp('^Mark ${mark < 0 ? '\u2212' : ''}${RegExp.escape(text)}, ');
}

/// The exam's time left as its label says it ("Time left: 44:31"), in seconds.
int _timeLeft(WidgetTester tester) {
  final label = tester
      .widgetList<Semantics>(find.byType(Semantics))
      .map((s) => s.properties.label)
      .firstWhere((l) => l != null && l.startsWith('Time left: '), orElse: () => null);
  expect(label, isNotNull, reason: 'the timer is on screen');
  final parts = label!.substring('Time left: '.length).split(':').map(int.parse).toList();
  return parts.fold(0, (total, p) => total * 60 + p);
}

class FixedLocale extends AppLocale {
  FixedLocale(this._locale);
  final Locale _locale;

  @override
  Locale? build() => _locale;
}

/// A loading indicator: an indeterminate one (the readiness gauge is a determinate ring, not loading).
final _loading = find.byWidgetPredicate((w) => w is ProgressIndicator && w.value == null);

/// Settles with real time passing: the network, drift and the exam ticker run on real clocks here. Settled once nothing
/// is loading and either no frame is pending or 1.5 s have passed without one (a running exam's
/// timer always schedules the next frame, past any route animation). A spinner still up after [timeout] fails.
Future<void> settle(WidgetTester tester, {Duration timeout = const Duration(seconds: 20)}) async {
  final start = DateTime.now();
  DateTime? quietSince;
  await tester.pump(const Duration(milliseconds: 100));
  while (DateTime.now().difference(start) < timeout) {
    await tester.pump(const Duration(milliseconds: 200));
    final spinning = _loading.evaluate().isNotEmpty;
    if (spinning) {
      quietSince = null;
      continue;
    }
    quietSince ??= DateTime.now();
    if (!tester.binding.hasScheduledFrame ||
        DateTime.now().difference(quietSince) > const Duration(milliseconds: 1500)) {
      return;
    }
  }
  fail('the screen is still loading after ${timeout.inSeconds} s; it shows: ${_texts(tester)}');
}

/// Taps an option, scrolled into view first (a long question pushes it under the foot).
Future<void> tapOption(WidgetTester tester, String letter) async {
  final option = find.bySemanticsLabel(RegExp('^Option $letter')).first;
  await tester.ensureVisible(option);
  await settle(tester);
  await tester.tap(option);
  await settle(tester);
}

Future<void> tapText(WidgetTester tester, String text) async {
  final finder = find.text(text);
  expect(
    finder,
    findsWidgets,
    reason:
        '"$text" on screen; it shows: ${_texts(tester)} cards ${find.byType(Card, skipOffstage: false).evaluate().length}',
  );
  await tester.ensureVisible(finder.first);
  await tester.pump();
  await tester.tap(finder.first);
  await settle(tester);
}

/// What the screen says, for a failure message.
String _texts(WidgetTester tester) => tester
    .widgetList<Text>(find.byType(Text, skipOffstage: false))
    .map((t) => t.data ?? t.textSpan?.toPlainText() ?? '')
    .where((t) => t.isNotEmpty)
    .join(' | ');

Future<void> reveal(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    150,
    scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first,
  );
  await settle(tester);
}

Future<void> chooseTarget(WidgetTester tester, {required String unit, required String version}) async {
  await tester.tap(find.byKey(const ValueKey('target-DU')));
  await settle(tester);
  await tapText(tester, unit);
  await tapText(tester, version);
}

/// Papers tab → the paper → its start sheet → Start.
Future<void> openPaper(WidgetTester tester, String name) async {
  await tapText(tester, 'Papers');
  await tapText(tester, name);
  await tester.tap(find.byKey(const Key('paper-start'))); // the paper's details (F093), then its start sheet
  await settle(tester);
  await tapText(tester, 'Start');
}

/// This flow starts past the introduction (F091), as on a phone that has seen it.
class _SeenOnboarding extends OnboardingController {
  @override
  bool build() => true;
}
