// F047: the floating bottom bar (D-045). The bubble springs to the tapped tab, Reduce Motion moves it without
// animating, the selected tab says so to TalkBack, every tab is at least 48 dp, and Bangla at text scale 2.0 on a
// 360 dp phone shows every label whole without overflow.
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/nav_bar.dart';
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
            icon: Icons.circle_outlined,
            selectedIcon: Icons.circle,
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
          final labelRect = tester.getRect(find.text(labels[i]));
          final bubble = tester.getRect(_bubble);
          // F090: the pill is as tall as the tab and centred on it, and holds the icon and the label whole.
          expect(iconRect.center.dx, moreOrLessEquals(bubble.center.dx, epsilon: 1), reason: labels[i]);
          for (final rect in [iconRect, labelRect]) {
            expect(
              bubble.inflate(0.5).contains(rect.topLeft) && bubble.inflate(0.5).contains(rect.bottomRight),
              isTrue,
              reason: labels[i],
            );
          }
        }
      });
    }
  }

  testWidgets('the selected tab\'s label is white and bold on the pill; the others are not', (tester) async {
    await pumpBar(tester);
    await tester.tap(find.text('Practice'));
    await tester.pumpAndSettle();
    TextStyle styleOf(String label) => tester
        .widget<AnimatedDefaultTextStyle>(
          find.ancestor(of: find.text(label), matching: find.byType(AnimatedDefaultTextStyle)).first,
        )
        .style;
    expect(styleOf('Practice').color, Colors.white);
    expect(styleOf('Practice').fontWeight, FontWeight.w800);
    expect(styleOf('Papers').color, BrandColors.light.navInactive);
    final pill = tester.widget<DecoratedBox>(find.descendant(of: _bubble, matching: find.byType(DecoratedBox)));
    expect((pill.decoration as BoxDecoration).gradient, BrandColors.navPill);
  });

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

  group('five tabs, as the app shows them (F090)', () {
    for (final (locale, labels) in const [(Locale('en'), _en5), (Locale('bn'), _bn5)]) {
      for (final scale in const [1.0, 2.0]) {
        testWidgets('the pill fills each tab and holds its icon and label (${locale.languageCode}, text x$scale)', (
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
            expect(pill.height, moreOrLessEquals(tab.height - 12, epsilon: 1), reason: labels[i]);
            expect(pill.center.dy, moreOrLessEquals(tab.center.dy, epsilon: 1), reason: labels[i]);
            expect(pill.center.dx, moreOrLessEquals(tab.center.dx, epsilon: 1), reason: labels[i]);
            final icon = tester.getRect(find.descendant(of: _tabs.at(i), matching: find.byIcon(Icons.circle)));
            final label = tester.getRect(find.text(labels[i]));
            for (final rect in [icon, label]) {
              expect(pill.inflate(0.5).contains(rect.topLeft), isTrue, reason: labels[i]);
              expect(pill.inflate(0.5).contains(rect.bottomRight), isTrue, reason: labels[i]);
            }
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

    testWidgets('a label turns white only when the pill is under it, and grey as soon as it leaves', (tester) async {
      await pumpBar(tester, labels: _en5);
      Color? colourOf(String label) => tester
          .widget<AnimatedDefaultTextStyle>(
            find.ancestor(of: find.text(label), matching: find.byType(AnimatedDefaultTextStyle)).first,
          )
          .style
          .color;
      await tester.tap(find.text('Unis'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final home = tester.renderObject<RenderParagraph>(find.text('Home')).text.style!.color;
      final unis = tester.renderObject<RenderParagraph>(find.text('Unis')).text.style!.color;
      expect(home, BrandColors.light.navInactive, reason: 'Home goes grey as the pill leaves');
      expect(unis, BrandColors.light.navInactive, reason: 'Unis stays grey until the pill arrives');
      await tester.pumpAndSettle();
      expect(colourOf('Unis'), Colors.white);
      expect(tester.renderObject<RenderParagraph>(find.text('Unis')).text.style!.color, Colors.white);
    });
  });
}
