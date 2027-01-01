// F047: the floating bottom bar, a row of the answer sheet (F109). The ink fills the tapped tab's bubble, at once under
// Reduce Motion; the selected tab says so to TalkBack, every tab is at least 48 dp, and Bangla at text scale 2.0 on a
// 360 dp phone shows every label whole without overflow.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/nav_bar.dart';
import 'package:studyroom_course/app/theme/icons.dart';
import 'package:studyroom_course/app/theme/sheet.dart';
import 'package:studyroom_course/app/theme/theme.dart';
import 'package:studyroom_course/app/theme/tokens.dart';
import 'package:studyroom_course/l10n/generated/app_localizations.dart';

const _en = ['Home', 'Papers', 'Practice', 'Progress'];
const _bn = ['হোম', 'প্রশ্নপত্র', 'অনুশীলন', 'অগ্রগতি'];

// F090: the app's five tabs as the shell shows them ("Unis" is read as "Universities").
const _en5 = [..._en, 'Unis'];
const _bn5 = [..._bn, 'বিশ্ববিদ্যালয়'];

class _Host extends StatefulWidget {
  const _Host({required this.labels, this.onSelected, this.spoken = const {}});

  final List<String> labels;
  final ValueChanged<int>? onSelected;

  /// TalkBack's words for a shortened label.
  final Map<String, String> spoken;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  int selected = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
    bottomNavigationBar: AppNavBar(
      selectedIndex: selected,
      onSelected: (i) {
        widget.onSelected?.call(i);
        setState(() => selected = i);
      },
      destinations: [
        for (final label in widget.labels)
          AppNavDestination(
            icon: AppIcons.home,
            selectedIcon: AppIcons.home,
            label: label,
            semanticLabel: widget.spoken[label],
          ),
      ],
    ),
  );
}

Future<void> pumpBar(
  WidgetTester tester, {
  List<String> labels = _en,
  Locale locale = const Locale('en'),
  ThemeData? theme,
  double textScale = 1,
  bool reduceMotion = false,
  ValueChanged<int>? onSelected,
  Map<String, String> spoken = const {},
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: theme ?? lightTheme,
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale), disableAnimations: reduceMotion),
        child: child!,
      ),
      home: _Host(labels: labels, onSelected: onSelected, spoken: spoken),
    ),
  );
}

Finder get _bubble => find.byKey(const ValueKey('nav-bubble'));
Finder get _tabs => find.descendant(of: find.byType(AppNavBar), matching: find.byType(InkWell));

double _bubbleCentre(WidgetTester tester) => tester.getCenter(_bubble).dx;
double _tabCentre(WidgetTester tester, int i) => tester.getCenter(_tabs.at(i)).dx;

void main() {
  testWidgets('four labelled tabs; tapping one selects it', (tester) async {
    final picked = <int>[];
    await pumpBar(tester, onSelected: picked.add);
    for (final label in _en) {
      expect(find.text(label), findsOneWidget);
    }
    await tester.tap(find.text('Practice'));
    await tester.pumpAndSettle();
    expect(picked, [2]);
  });

  testWidgets('the filled bubble is the selected tab\'s, and the ink fills the tapped one from its middle', (
    tester,
  ) async {
    await pumpBar(tester);
    expect(_bubble, findsOneWidget);
    expect(_bubbleCentre(tester), moreOrLessEquals(_tabCentre(tester, 0), epsilon: 0.5));

    await tester.tap(find.text('Progress'));
    await tester.pump();
    await tester.pump(AppDurations.navSpring ~/ 8);
    expect(_bubble, findsOneWidget);
    expect(_bubbleCentre(tester), moreOrLessEquals(_tabCentre(tester, 3), epsilon: 0.5));
    final growing = tester.getRect(_bubble).width;

    await tester.pumpAndSettle();
    expect(_bubbleCentre(tester), moreOrLessEquals(_tabCentre(tester, 3), epsilon: 0.5));
    expect(tester.getRect(_bubble).width, greaterThan(growing));
    expect(tester.getRect(_bubble).width, 42);
  });

  testWidgets('Reduce Motion: the tapped bubble is full on the next frame', (tester) async {
    await pumpBar(tester, reduceMotion: true);
    await tester.tap(find.text('Progress'));
    await tester.pump();
    await tester.pump();
    expect(_bubbleCentre(tester), moreOrLessEquals(_tabCentre(tester, 3), epsilon: 0.5));
    expect(tester.getRect(_bubble).width, 42);
  });

  testWidgets('TalkBack hears which tab is selected', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpBar(tester);
    expect(
      tester.getSemantics(find.text('Home')),
      matchesSemantics(
        label: 'Home',
        hint: 'Tab 1 of 4',
        isButton: true,
        hasSelectedState: true,
        isSelected: true,
        hasTapAction: true,
        hasFocusAction: true,
        isFocusable: true,
      ),
    );
    expect(
      tester.getSemantics(find.text('Papers')),
      matchesSemantics(
        label: 'Papers',
        hint: 'Tab 2 of 4',
        isButton: true,
        hasSelectedState: true,
        isSelected: false,
        hasTapAction: true,
        hasFocusAction: true,
        isFocusable: true,
      ),
    );
    handle.dispose();
  });

  for (final (locale, labels) in const [(Locale('en'), _en), (Locale('bn'), _bn)]) {
    for (final scale in const [1.0, 1.3, 2.0]) {
      testWidgets('the selected icon sits in the bubble on every tab (${locale.languageCode}, text x$scale)', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(360, 690);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await pumpBar(tester, labels: labels, locale: locale, textScale: scale);
        final heights = {for (var i = 0; i < 4; i++) tester.getSize(_tabs.at(i)).height};
        expect(heights, hasLength(1), reason: 'all tabs are the same height');
        for (var i = 0; i < 4; i++) {
          await tester.tap(find.text(labels[i]));
          await tester.pumpAndSettle();
          final icon = find.descendant(of: _tabs.at(i), matching: find.byIcon(AppIcons.home));
          expect(icon, findsOneWidget);
          final iconRect = tester.getRect(icon);
          final labelRect = tester.getRect(find.text(labels[i]));
          final bubble = tester.getRect(_bubble);
          expect(iconRect.center.dx, moreOrLessEquals(bubble.center.dx, epsilon: 1), reason: labels[i]);
          expect(bubble.contains(iconRect.topLeft) && bubble.contains(iconRect.bottomRight), isTrue, reason: labels[i]);
          expect(labelRect.top, greaterThanOrEqualTo(bubble.bottom), reason: 'the name stands under the bubble');
        }
      });
    }
  }

  for (final theme in [lightTheme, darkTheme]) {
    testWidgets('${theme.brightness.name}: the pen fills the open tab\'s bubble and writes its name', (tester) async {
      await pumpBar(tester, theme: theme);
      await tester.tap(find.text('Practice'));
      await tester.pumpAndSettle();
      final sheet = theme.extension<SheetColors>()!;
      final brand = theme.extension<BrandColors>()!;
      expect(tester.widget<Text>(find.text('Practice')).style!.color, sheet.penInk);
      expect(tester.widget<Text>(find.text('Papers')).style!.color, brand.navInactive);
      expect((tester.widget<DecoratedBox>(_bubble).decoration as BoxDecoration).color, sheet.pen);
      final icon = find.descendant(of: _tabs.at(2), matching: find.byIcon(AppIcons.home));
      expect(tester.widget<Icon>(icon).color, sheet.onPen);
      final bar = tester.widget<DecoratedBox>(
        find.descendant(of: find.byType(AppNavBar), matching: find.byType(DecoratedBox)).first,
      );
      expect((bar.decoration as BoxDecoration).color, brand.navSurface);
    });
  }

  testWidgets('every tab is at least 48 dp both ways', (tester) async {
    await pumpBar(tester);
    expect(_tabs, findsNWidgets(4));
    for (var i = 0; i < 4; i++) {
      final size = tester.getSize(_tabs.at(i));
      expect(size.height, greaterThanOrEqualTo(AppSizes.minTapTarget));
      expect(size.width, greaterThanOrEqualTo(AppSizes.minTapTarget));
    }
  });

  for (final (locale, labels) in const [(Locale('en'), _en), (Locale('bn'), _bn)]) {
    testWidgets('text scale 2.0 on 360 dp (${locale.languageCode}): labels whole, no overflow', (tester) async {
      tester.view.physicalSize = const Size(360, 690);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpBar(tester, labels: labels, locale: locale, textScale: 2);
      expect(tester.takeException(), isNull);
      for (final label in labels) {
        final text = tester.widget<Text>(find.text(label));
        expect(text.overflow, isNot(TextOverflow.ellipsis), reason: label);
        final shown = tester.getRect(find.text(label));
        final tab = tester.getRect(find.ancestor(of: find.text(label), matching: find.byType(InkWell)));
        expect(shown.left, greaterThanOrEqualTo(tab.left - 0.5), reason: label);
        expect(shown.right, lessThanOrEqualTo(tab.right + 0.5), reason: label);
      }
      // The bar grows with the text instead of clipping it.
      expect(tester.getSize(_tabs.first).height, greaterThan(72));
    });
  }

  group('five tabs, as the app shows them (F090)', () {
    for (final (locale, labels) in const [(Locale('en'), _en5), (Locale('bn'), _bn5)]) {
      for (final scale in const [1.0, 2.0]) {
        testWidgets('the bubble holds the icon and the name is whole under it (${locale.languageCode}, text x$scale)', (
          tester,
        ) async {
          tester.view.physicalSize = const Size(360, 690);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await pumpBar(tester, labels: labels, locale: locale, textScale: scale);
          expect(_tabs, findsNWidgets(5));
          for (var i = 0; i < 5; i++) {
            await tester.tap(find.text(labels[i]));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            final tab = tester.getRect(_tabs.at(i));
            final pill = tester.getRect(_bubble);
            expect(tab.width, greaterThanOrEqualTo(AppSizes.minTapTarget), reason: labels[i]);
            expect(pill.center.dx, moreOrLessEquals(tab.center.dx, epsilon: 1), reason: labels[i]);
            final icon = tester.getRect(find.descendant(of: _tabs.at(i), matching: find.byIcon(AppIcons.home)));
            final label = tester.getRect(find.text(labels[i]));
            expect(pill.contains(icon.topLeft) && pill.contains(icon.bottomRight), isTrue, reason: labels[i]);
            expect(label.top, greaterThanOrEqualTo(pill.bottom), reason: labels[i]);
            expect(label.left, greaterThanOrEqualTo(tab.left), reason: labels[i]);
            expect(label.right, lessThanOrEqualTo(tab.right), reason: labels[i]);
          }
        });
      }
    }

    testWidgets('TalkBack hears "Universities" for the short label, as tab 5 of 5', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpBar(tester, labels: _en5, spoken: const {'Unis': 'Universities'});
      expect(
        tester.getSemantics(find.text('Unis')),
        isSemantics(label: 'Universities', hint: 'Tab 5 of 5', isButton: true, isSelected: false),
      );
      handle.dispose();
    });
  });
}
