// F031: choose university → unit → version, saved, opens Course home; changeable later. EN and BN, with fake course
// lists and storage (no real server).
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/nav_bar.dart';
import 'package:studyroom_course/app/router.dart';
import 'package:studyroom_course/app/routes.dart';
import 'package:studyroom_course/app/theme/icons.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/widgets/bubble_message.dart';
import 'package:studyroom_course/core/widgets/demo_badge.dart';
import 'package:studyroom_course/features/course_home/presentation/course_home_screen.dart';
import 'package:studyroom_course/features/onboarding/presentation/target_screen.dart';
import 'package:studyroom_course/features/papers/data/catalog.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/auth_fakes.dart';
import '../../helpers/catalog_fixtures.dart';
import '../../helpers/papers_fakes.dart';

Future<void> tapText(WidgetTester tester, String text) async {
  if (find.text(text).evaluate().isEmpty) {
    await tester.dragUntilVisible(find.text(text), find.byType(Scrollable).last, const Offset(0, -100));
  }
  await tester.ensureVisible(find.text(text));
  await tester.pump(); // let the scroll lay out before tapping
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

/// A version to choose: its name and how many papers it has.
Finder tile(String version, String papers) => find.bySemanticsLabel(RegExp('^$version\n$papers'));

void main() {
  late MemoryTargetStore target;
  late FakePapersRepository papers;

  setUp(() {
    target = MemoryTargetStore();
    papers = FakePapersRepository();
  });

  Future<void> pumpFirstRun(WidgetTester tester, {Locale locale = const Locale('en'), String? token = 'test-token'}) =>
      pumpApp(tester, locale: locale, token: token, target: target, papers: papers);

  GoRouterLike router(WidgetTester tester) => GoRouterLike(tester);

  group('first run', () {
    testWidgets('signed in with no target: the picker opens instead of Course home, without the bottom bar', (
      tester,
    ) async {
      await pumpFirstRun(tester);
      expect(find.byType(TargetScreen), findsOneWidget);
      expect(screenTitle('Where do you want to study?'), findsOneWidget);
      expect(find.bySemanticsLabel('Step 1 of 3'), findsOneWidget);
      expect(find.byType(AppNavBar), findsNothing);
    });

    testWidgets('DU → Unit A → English version: saved, then Course home', (tester) async {
      await pumpFirstRun(tester);
      await tapText(tester, 'DU');
      expect(screenTitle('Which DU unit?'), findsOneWidget);
      expect(find.bySemanticsLabel('Step 2 of 3'), findsOneWidget);
      expect(find.text('Unit A'), findsOneWidget);
      expect(find.text('Bangla and English versions'), findsOneWidget);
      expect(find.text('Unit B'), findsOneWidget);
      expect(find.text('Bangla version · 1 paper'), findsOneWidget);
      await tapText(tester, 'Unit A');
      expect(screenTitle('In which version?'), findsOneWidget);
      expect(find.bySemanticsLabel('Step 3 of 3'), findsOneWidget);
      expect(tile('Bangla version', '2 papers'), findsOneWidget);
      expect(tile('English version', '1 paper'), findsOneWidget);
      await tapText(tester, 'English version');
      expect(target.courseId, 'DU-A-en');
      expect(find.byType(CourseHomeScreen), findsOneWidget);
      expect(find.byType(AppNavBar), findsOneWidget);
    });

    testWidgets('a unit with one version is chosen directly', (tester) async {
      await pumpFirstRun(tester);
      await tapText(tester, 'DU');
      await tapText(tester, 'Unit B');
      expect(target.courseId, 'DU-B-bn');
      expect(find.byType(CourseHomeScreen), findsOneWidget);
    });

    testWidgets('back goes up one step (button and system back), never out of the picker', (tester) async {
      await pumpFirstRun(tester);
      await tapText(tester, 'DU');
      await tapText(tester, 'Unit A');
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Which DU unit?'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Where do you want to study?'), findsOneWidget);
      expect(find.byTooltip('Back'), findsNothing);
      expect(target.writes, 0);
    });

    testWidgets('the demo asks too, with the Demo badge', (tester) async {
      await pumpFirstRun(tester, token: null);
      await tapText(tester, 'Look around first');
      expect(find.byType(TargetScreen), findsOneWidget);
      expect(find.byType(DemoBadge), findsOneWidget);
      await tapText(tester, 'DU');
      await tapText(tester, 'Unit A');
      await tapText(tester, 'Bangla version');
      expect(target.courseId, 'DU-A-bn');
      expect(find.byType(CourseHomeScreen), findsOneWidget);
    });

    testWidgets('Bangla: headings, unit names and counts with Bangla digits', (tester) async {
      await pumpFirstRun(tester, locale: const Locale('bn'));
      expect(find.bySemanticsLabel('ধাপ ১, মোট ৩'), findsOneWidget);
      expect(find.text('কোথায় পড়তে চাও?'), findsOneWidget);
      await tapText(tester, 'DU');
      expect(find.text('DU-এর কোন ইউনিট?'), findsOneWidget);
      expect(find.text('A ইউনিট'), findsOneWidget);
      expect(find.text('বাংলা ও ইংরেজি ভার্সন'), findsOneWidget);
      expect(find.text('বাংলা ভার্সন · ১টা প্রশ্নপত্র'), findsOneWidget);
      await tapText(tester, 'A ইউনিট');
      expect(find.text('কোন ভার্সনে পরীক্ষা দেবে?'), findsOneWidget);
      expect(tile('বাংলা ভার্সন', '২টা প্রশ্নপত্র'), findsOneWidget);
      await tapText(tester, 'ইংরেজি ভার্সন');
      expect(target.courseId, 'DU-A-en');
      expect(find.byType(CourseHomeScreen), findsOneWidget);
    });
  });

  group('states', () {
    testWidgets('loading: a labelled progress indicator', (tester) async {
      final semantics = tester.ensureSemantics();
      papers.pending = Completer<void>();
      await pumpApp(tester, target: target, papers: papers, settle: false);
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.byType(CircularProgressIndicator), findsWidgets); // the launch screen's too, mid-transition
      expect(find.bySemanticsLabel('Loading targets'), findsOneWidget);
      papers.pending!.complete();
      await tester.pumpAndSettle();
      expect(find.text('DU'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('offline with nothing stored: says so; Try again loads it', (tester) async {
      papers.failWith = const CourseApiUnavailable('courses');
      await pumpFirstRun(tester);
      expect(find.text("The list needs internet the first time. Connect and try again."), findsOneWidget);
      expect(find.byType(BubbleMessage), findsOneWidget);
      papers.failWith = null;
      await tapText(tester, 'Try again');
      expect(find.text('DU'), findsOneWidget);
      expect(papers.courseCalls, 2);
    });

    testWidgets('any other failure: a general message', (tester) async {
      papers.failWith = const CourseApiRequestError('courses', 500);
      await pumpFirstRun(tester);
      expect(find.text("The list couldn't be loaded. Try again."), findsOneWidget);
    });

    testWidgets('offline with a stored list: the list, with a notice', (tester) async {
      papers.offline = true;
      await pumpFirstRun(tester);
      expect(find.text("You're offline. This is the list saved on this phone."), findsOneWidget);
      expect(find.text('DU'), findsOneWidget);
    });

    testWidgets('no course has past papers: an empty message', (tester) async {
      papers.list = [CourseSummary.fromJson(courseJson(setCount: 0))];
      await pumpFirstRun(tester);
      expect(find.text('No targets are available yet.'), findsOneWidget);
    });

    testWidgets('the choice cannot be saved: a message, still on the picker', (tester) async {
      target.failWrite = true;
      await pumpFirstRun(tester);
      await tapText(tester, 'DU');
      await tapText(tester, 'Unit B');
      expect(find.text("Your choice couldn't be saved. Try again."), findsOneWidget);
      expect(find.byType(TargetScreen), findsOneWidget);
      expect(target.courseId, isNull);
    });

    for (final locale in const [Locale('en'), Locale('bn')]) {
      testWidgets('no overflow at text scale 2.0 on 360x690 (${locale.languageCode})', (tester) async {
        tester.view.physicalSize = const Size(360, 690);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await pumpApp(tester, locale: locale, textScale: 2, target: target, papers: papers..offline = true);
        await tapText(tester, 'DU');
        expect(tester.takeException(), isNull);
        await tapText(tester, locale.languageCode == 'bn' ? 'A ইউনিট' : 'Unit A');
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('changing the target later', () {
    testWidgets('the picker marks the current target; another choice replaces it and returns', (tester) async {
      final semantics = tester.ensureSemantics();
      target.courseId = 'DU-A-bn';
      await pumpFirstRun(tester);
      expect(find.byType(CourseHomeScreen), findsOneWidget);
      router(tester).push(Routes.target);
      await tester.pumpAndSettle();
      expect(find.byIcon(AppIcons.check), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'DU[\s\S]*Current')), findsOneWidget);
      await tapText(tester, 'DU');
      expect(find.bySemanticsLabel(RegExp(r'Unit A[\s\S]*Current')), findsOneWidget);
      await tapText(tester, 'Unit A');
      expect(find.bySemanticsLabel(RegExp(r'Bangla version[\s\S]*Current')), findsOneWidget);
      await tapText(tester, 'English version');
      expect(target.courseId, 'DU-A-en');
      expect(find.byType(CourseHomeScreen), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('opened from another page (as Settings will), a change returns to that page', (tester) async {
      target.courseId = 'DU-A-bn';
      await pumpFirstRun(tester);
      router(tester).go(Routes.papers);
      await tester.pumpAndSettle();
      router(tester).push(Routes.target);
      await tester.pumpAndSettle();
      await tapText(tester, 'DU');
      await tapText(tester, 'Unit B');
      expect(target.courseId, 'DU-B-bn');
      expect(find.byType(TargetScreen), findsNothing);
      expect(router(tester).location, Routes.papers);
    });

    testWidgets('one back button: from step 2 it steps up, never out of the picker', (tester) async {
      target.courseId = 'DU-A-bn';
      await pumpFirstRun(tester);
      router(tester).push(Routes.target);
      await tester.pumpAndSettle();
      await tapText(tester, 'DU');
      expect(find.byTooltip('Back'), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Where do you want to study?'), findsOneWidget);
      expect(find.byTooltip('Back'), findsOneWidget); // now it leaves the picker
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(CourseHomeScreen), findsOneWidget);
      expect(target.writes, 0);
    });
  });

  group('saving', () {
    testWidgets('a slow save: one write however often the student taps, choices disabled meanwhile', (tester) async {
      target.holdWrite = Completer();
      await pumpFirstRun(tester);
      await tapText(tester, 'DU');
      await tester.tap(find.text('Unit B'));
      await tester.tap(find.text('Unit B')); // before the next frame
      await tester.pump();
      await tester.tap(find.text('Unit A'));
      await tester.pump();
      expect(target.writes, 1);
      expect(tester.widget<InkWell>(find.byKey(const ValueKey('target-unit-A'))).onTap, isNull);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      target.holdWrite!.complete();
      await tester.pumpAndSettle();
      expect((target.courseId, target.writes), ('DU-B-bn', 1));
      expect(find.byType(CourseHomeScreen), findsOneWidget);
    });

    testWidgets('a choice left from the demo is forgotten when a student signs in: they choose their own', (
      tester,
    ) async {
      target.courseId = 'DU-B-bn'; // chosen in the demo, then the app was killed
      await pumpFirstRun(tester, token: null);
      await tester.enterText(find.widgetWithText(TextFormField, 'Email'), testEmail);
      await tester.enterText(find.widgetWithText(TextFormField, 'Password'), testPassword);
      await tapText(tester, 'Sign in');
      expect(find.byType(TargetScreen), findsOneWidget);
      expect(target.courseId, isNull);
    });
  });
}

/// The app's router from the widget tree.
class GoRouterLike {
  GoRouterLike(this.tester);
  final WidgetTester tester;

  GoRouter get _router => ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).read(routerProvider);

  void push(String location) => unawaited(_router.push(location));

  void go(String location) => _router.go(location);

  String get location => _router.state.matchedLocation;
}
