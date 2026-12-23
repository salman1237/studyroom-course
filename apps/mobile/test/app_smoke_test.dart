// F005: the app starts inside ProviderScope with the go_router shell (Home/Papers/Practice/Progress), EN and BN
// strings, light and dark theme tokens, 48 dp tap targets, and no overflow at text scale 2.0 on a 360 dp screen.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/app.dart';
import 'package:studyroom_course/app/locale.dart';
import 'package:studyroom_course/app/shell.dart';
import 'package:studyroom_course/app/theme/tokens.dart';

const _en = ['Home', 'Papers', 'Practice', 'Progress'];
const _bn = ['হোম', 'প্রশ্নপত্র', 'অনুশীলন', 'অগ্রগতি'];

class _FixedLocale extends AppLocale {
  _FixedLocale(this._locale);
  final Locale _locale;

  @override
  Locale? build() => _locale;
}

Future<void> pumpApp(WidgetTester tester, {Locale? locale = const Locale('en'), double textScale = 1}) async {
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final overrides = locale == null ? const <Never>[] : [appLocaleProvider.overrideWith(() => _FixedLocale(locale))];
  await tester.pumpWidget(ProviderScope(overrides: overrides, child: const App()));
  await tester.pumpAndSettle();
}

/// The app follows the device language when no language is chosen in Settings.
Future<void> pumpWithDeviceLocales(WidgetTester tester, List<Locale> deviceLocales) async {
  tester.platformDispatcher.localesTestValue = deviceLocales;
  addTearDown(tester.platformDispatcher.clearLocalesTestValue);
  await pumpApp(tester, locale: null);
}

Finder navLabel(String label) => find.descendant(of: find.byType(NavigationBar), matching: find.text(label));

void main() {
  testWidgets('starts on course home with the four tabs in English', (tester) async {
    await pumpApp(tester);
    for (final label in _en) {
      expect(navLabel(label), findsOneWidget);
    }
    expect(find.widgetWithText(AppBar, 'Course home'), findsOneWidget);
  });

  testWidgets('each tab opens its screen', (tester) async {
    await pumpApp(tester);
    const titles = {'Papers': 'Past papers', 'Practice': 'Practice', 'Progress': 'Progress', 'Home': 'Course home'};
    for (final entry in titles.entries) {
      await tester.tap(navLabel(entry.key));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, entry.value), findsOneWidget, reason: entry.key);
    }
  });

  testWidgets('system back on another tab returns to Home instead of leaving the app', (tester) async {
    await pumpApp(tester);
    for (final tab in ['Papers', 'Practice', 'Progress']) {
      await tester.tap(navLabel(tab));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'Course home'), findsOneWidget, reason: tab);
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
    expect(find.widgetWithText(AppBar, 'কোর্স হোম'), findsOneWidget);
    await tester.tap(navLabel('প্রশ্নপত্র'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'বিগত প্রশ্নপত্র'), findsOneWidget);
    expect(find.text('Home'), findsNothing);
  });

  for (final (brightness, colors) in [(Brightness.light, AnswerColors.light), (Brightness.dark, AnswerColors.dark)]) {
    testWidgets('${brightness.name} theme carries its answer colour tokens', (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await pumpApp(tester);
      final theme = Theme.of(tester.element(find.byType(NavigationBar)));
      expect(theme.brightness, brightness);
      expect(theme.extension<AnswerColors>(), colors);
    });
  }

  group('device language (nothing chosen in Settings)', () {
    testWidgets('Bangla device shows Bangla', (tester) async {
      await pumpWithDeviceLocales(tester, const [Locale('bn', 'BD')]);
      expect(navLabel('হোম'), findsOneWidget);
    });

    testWidgets('English device shows English', (tester) async {
      await pumpWithDeviceLocales(tester, const [Locale('en', 'GB')]);
      expect(navLabel('Home'), findsOneWidget);
    });

    testWidgets('unsupported device language falls back to English, not Bangla', (tester) async {
      await pumpWithDeviceLocales(tester, const [Locale('hi', 'IN')]);
      expect(navLabel('Home'), findsOneWidget);
    });

    testWidgets('a supported language later in the device list wins over the fallback', (tester) async {
      await pumpWithDeviceLocales(tester, const [Locale('hi', 'IN'), Locale('bn', 'BD')]);
      expect(navLabel('হোম'), findsOneWidget);
    });
  });

  testWidgets('tab targets are at least 48 dp', (tester) async {
    await pumpApp(tester);
    for (final element in find.byType(NavigationDestination).evaluate()) {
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
      final context = tester.element(find.byType(NavigationBar));
      expect(MediaQuery.textScalerOf(context).scale(10), 20);
      for (final label in locale.languageCode == 'bn' ? _bn : _en) {
        await tester.tap(navLabel(label));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: label);
      }
    });
  }
}
