// F005: the app starts inside ProviderScope with the go_router shell (Home/Papers/Practice/Progress), EN and BN
// strings, light and dark theme tokens, 48 dp tap targets, and no overflow at text scale 2.0 on a 360 dp screen.
// Since F030 the app opens signed in through a fake stored token (test/helpers/app_harness.dart).
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/nav_bar.dart';
import 'package:studyroom_course/app/shell.dart';
import 'package:studyroom_course/features/course_home/presentation/course_home_screen.dart';
import 'package:studyroom_course/app/theme/tokens.dart';

import 'helpers/app_harness.dart';

// The fifth tab shows "Unis" (Redesign 2.0, F090); TalkBack reads it as "Universities".
const _en = ['Home', 'Papers', 'Practice', 'Progress', 'Unis'];
const _bn = ['হোম', 'প্রশ্নপত্র', 'অনুশীলন', 'অগ্রগতি', 'বিশ্ববিদ্যালয়'];

/// A phone set to [deviceLocales], no language chosen in Settings.
Future<void> pumpWithDeviceLocales(WidgetTester tester, List<Locale> deviceLocales) async {
  tester.platformDispatcher.localesTestValue = deviceLocales;
  addTearDown(tester.platformDispatcher.clearLocalesTestValue);
  await pumpApp(tester, locale: null);
}

Finder navLabel(String label) => find.descendant(of: find.byType(AppNavBar), matching: find.text(label));

void main() {
  testWidgets('starts on course home with the five tabs in English', (tester) async {
    await pumpApp(tester);
    for (final label in _en) {
      expect(navLabel(label), findsOneWidget);
    }
    expect(find.byType(CourseHomeScreen), findsOneWidget);
  });

  testWidgets('each tab opens its screen', (tester) async {
    await pumpApp(tester);
    const titles = {'Papers': 'Past papers', 'Practice': 'Practice', 'Progress': 'Progress', 'Unis': 'Universities'};
    for (final entry in titles.entries) {
      await tester.tap(navLabel(entry.key));
      await tester.pumpAndSettle();
      expect(screenTitle(entry.value), findsOneWidget, reason: entry.key);
    }
    await tester.tap(navLabel('Home'));
    await tester.pumpAndSettle();
    expect(find.byType(CourseHomeScreen), findsOneWidget);
  });

  testWidgets('system back on another tab returns to Home instead of leaving the app', (tester) async {
    await pumpApp(tester);
    for (final tab in ['Papers', 'Practice', 'Progress']) {
      await tester.tap(navLabel(tab));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(CourseHomeScreen), findsOneWidget, reason: tab);
    }
  });

  testWidgets('system back on Home is left to the system (the app closes)', (tester) async {
    bool shellCanPop() {
      final scope = find.descendant(of: find.byType(AppShell), matching: find.byWidgetPredicate((w) => w is PopScope));
      return (tester.widget(scope.first) as PopScope).canPop;
    }

    await pumpApp(tester);
    expect(shellCanPop(), isTrue);
    await tester.tap(navLabel('Papers'));
    await tester.pumpAndSettle();
    expect(shellCanPop(), isFalse);
  });

  testWidgets('Bangla shows Bangla labels and titles', (tester) async {
    await pumpApp(tester, locale: const Locale('bn'));
    for (final label in _bn) {
      expect(navLabel(label), findsOneWidget);
    }
    expect(find.byType(CourseHomeScreen), findsOneWidget);
    await tester.tap(navLabel('প্রশ্নপত্র'));
    await tester.pumpAndSettle();
    expect(screenTitle('প্রশ্নপত্র'), findsOneWidget);
    expect(find.text('Home'), findsNothing);
  });

  for (final (brightness, colors) in [(Brightness.light, AnswerColors.light), (Brightness.dark, AnswerColors.dark)]) {
    testWidgets('${brightness.name} theme carries its answer colour tokens', (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await pumpApp(tester);
      final theme = Theme.of(tester.element(find.byType(AppNavBar)));
      expect(theme.brightness, brightness);
      expect(theme.extension<AnswerColors>(), colors);
    });
  }

  group('nothing chosen in Settings: Bangla, whatever the phone speaks (D-095)', () {
    testWidgets('Bangla device shows Bangla', (tester) async {
      await pumpWithDeviceLocales(tester, const [Locale('bn', 'BD')]);
      expect(navLabel('হোম'), findsOneWidget);
      expect(navLabel('Home'), findsNothing);
    });

    testWidgets('English device shows Bangla too', (tester) async {
      await pumpWithDeviceLocales(tester, const [Locale('en', 'GB')]);
      expect(navLabel('হোম'), findsOneWidget);
      expect(navLabel('Home'), findsNothing);
    });

    testWidgets('unsupported device language shows Bangla', (tester) async {
      await pumpWithDeviceLocales(tester, const [Locale('hi', 'IN')]);
      expect(navLabel('হোম'), findsOneWidget);
      expect(navLabel('Home'), findsNothing);
    });

    testWidgets('English later in the device list changes nothing', (tester) async {
      await pumpWithDeviceLocales(tester, const [Locale('hi', 'IN'), Locale('en', 'GB')]);
      expect(navLabel('হোম'), findsOneWidget);
      expect(navLabel('Home'), findsNothing);
    });
  });

  testWidgets('tab targets are at least 48 dp', (tester) async {
    await pumpApp(tester);
    final tabs = find.descendant(of: find.byType(AppNavBar), matching: find.byType(InkWell));
    expect(tabs, findsNWidgets(5));
    for (final element in tabs.evaluate()) {
      final size = tester.getSize(find.byWidget(element.widget));
      expect(size.height, greaterThanOrEqualTo(AppSizes.minTapTarget));
      expect(size.width, greaterThanOrEqualTo(AppSizes.minTapTarget));
    }
  });

  for (final locale in const [Locale('en'), Locale('bn')]) {
    testWidgets('no overflow at text scale 2.0 on 360x690 (${locale.languageCode})', (tester) async {
      tester.view.physicalSize = const Size(360, 690);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpApp(tester, locale: locale, textScale: 2);
      final context = tester.element(find.byType(AppNavBar));
      expect(MediaQuery.textScalerOf(context).scale(10), 20);
      for (final label in locale.languageCode == 'bn' ? _bn : _en) {
        await tester.tap(navLabel(label));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: label);
      }
    });
  }
}
