// F047: the floating bottom bar (D-045). The bubble springs to the tapped tab, Reduce Motion moves it without
// animating, the selected tab says so to TalkBack, every tab is at least 48 dp, and Bangla at text scale 2.0 on a
// 360 dp phone shows every label whole without overflow.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/nav_bar.dart';
import 'package:studyroom_course/app/theme/theme.dart';
import 'package:studyroom_course/app/theme/tokens.dart';
import 'package:studyroom_course/l10n/generated/app_localizations.dart';

const _en = ['Home', 'Papers', 'Practice', 'Progress'];
const _bn = ['হোম', 'প্রশ্নপত্র', 'অনুশীলন', 'অগ্রগতি'];

class _Host extends StatefulWidget {
  const _Host({required this.labels, this.onSelected});

  final List<String> labels;
  final ValueChanged<int>? onSelected;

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
          AppNavDestination(icon: Icons.circle_outlined, selectedIcon: Icons.circle, label: label),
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
      home: _Host(labels: labels, onSelected: onSelected),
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

  testWidgets('the bubble sits under the selected tab and springs to the tapped one', (tester) async {
    await pumpBar(tester);
    expect(_bubbleCentre(tester), moreOrLessEquals(_tabCentre(tester, 0), epsilon: 0.5));

    await tester.tap(find.text('Progress'));
    await tester.pump();
    await tester.pump(AppDurations.navSpring ~/ 3);
    final midway = _bubbleCentre(tester);
    expect(midway, greaterThan(_tabCentre(tester, 0)));
    expect(midway, lessThan(_tabCentre(tester, 3)));

    await tester.pumpAndSettle();
    expect(_bubbleCentre(tester), moreOrLessEquals(_tabCentre(tester, 3), epsilon: 0.5));
  });

  testWidgets('the bubble overshoots a little before it settles (the spring)', (tester) async {
    await pumpBar(tester);
    await tester.tap(find.text('Papers'));
    await tester.pump();
    final target = _tabCentre(tester, 1);
    var furthest = 0.0;
    for (var t = 0; t < 30; t++) {
      await tester.pump(const Duration(milliseconds: 16));
      furthest = furthest > _bubbleCentre(tester) ? furthest : _bubbleCentre(tester);
    }
    expect(furthest, greaterThan(target + 1));
    await tester.pumpAndSettle();
    expect(_bubbleCentre(tester), moreOrLessEquals(target, epsilon: 0.5));
  });

  testWidgets('Reduce Motion: the bubble is under the tapped tab on the next frame', (tester) async {
    await pumpBar(tester, reduceMotion: true);
    await tester.tap(find.text('Progress'));
    await tester.pump();
    await tester.pump();
    expect(_bubbleCentre(tester), moreOrLessEquals(_tabCentre(tester, 3), epsilon: 0.5));
    // The bubble does not move between frames (the tap's ripple may still fade: that is feedback, not motion).
    final placed = _bubbleCentre(tester);
    await tester.pump(const Duration(milliseconds: 50));
    expect(_bubbleCentre(tester), placed);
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
          final icon = find.descendant(of: _tabs.at(i), matching: find.byIcon(Icons.circle));
          expect(icon, findsOneWidget);
          final iconRect = tester.getRect(icon);
          final bubble = tester.getRect(_bubble);
          expect(iconRect.center.dy, moreOrLessEquals(bubble.center.dy, epsilon: 1), reason: labels[i]);
          expect(iconRect.center.dx, moreOrLessEquals(bubble.center.dx, epsilon: 1), reason: labels[i]);
          // The whole icon is inside the bubble.
          expect(
            bubble.inflate(0.5).contains(iconRect.topLeft) && bubble.inflate(0.5).contains(iconRect.bottomRight),
            isTrue,
            reason: labels[i],
          );
        }
      });
    }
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

  testWidgets('dark theme: the dark bar surface and labels', (tester) async {
    await pumpBar(tester, theme: darkTheme);
    final bar = tester.widget<DecoratedBox>(
      find.descendant(of: find.byType(AppNavBar), matching: find.byType(DecoratedBox)).first,
    );
    expect((bar.decoration as BoxDecoration).color, BrandColors.dark.navSurface);
    final label = tester.widget<Text>(find.text('Papers'));
    final style = tester
        .widget<AnimatedDefaultTextStyle>(
          find.ancestor(of: find.byWidget(label), matching: find.byType(AnimatedDefaultTextStyle)).first,
        )
        .style;
    expect(style.color, BrandColors.dark.navInactive);
  });
}
