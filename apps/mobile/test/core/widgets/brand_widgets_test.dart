// F047: the shared widgets of the new look (D-045): pill button, card, gradient hero, status chip.
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/theme/theme.dart';
import 'package:studyroom_course/app/theme/tokens.dart';
import 'package:studyroom_course/core/widgets/app_card.dart';
import 'package:studyroom_course/core/widgets/gradient_hero.dart';
import 'package:studyroom_course/core/widgets/pill_button.dart';
import 'package:studyroom_course/core/widgets/status_chip.dart';

Future<void> pump(WidgetTester tester, Widget child, {ThemeData? theme, double textScale = 1}) => tester.pumpWidget(
  MaterialApp(
    theme: theme ?? lightTheme,
    builder: (context, app) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
      child: app!,
    ),
    home: Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [child]),
      ),
    ),
  ),
);

Color? _colorOf(WidgetTester tester, String text) {
  final paragraph = tester.renderObject<RenderParagraph>(find.text(text));
  return paragraph.text.style?.color;
}

void main() {
  group('PillButton', () {
    testWidgets('primary: gradient, white words, at least 52 dp, calls back', (tester) async {
      var taps = 0;
      await pump(tester, PillButton(label: 'Start the mock', icon: Icons.play_arrow_rounded, onPressed: () => taps++));
      expect(tester.getSize(find.byType(PillButton)).height, greaterThanOrEqualTo(AppSizes.buttonHeight));
      expect(_colorOf(tester, 'Start the mock'), Colors.white);
      final box = tester.widget<DecoratedBox>(
        find.descendant(of: find.byType(PillButton), matching: find.byType(DecoratedBox)).first,
      );
      expect((box.decoration as BoxDecoration).gradient, BrandColors.light.heroGradient);
      await tester.tap(find.text('Start the mock'));
      await tester.pumpAndSettle();
      expect(taps, 1);
    });

    testWidgets('presses in while held', (tester) async {
      await pump(tester, PillButton(label: 'Go', onPressed: () {}));
      final gesture = await tester.startGesture(tester.getCenter(find.text('Go')));
      await tester.pumpAndSettle();
      expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, lessThan(1));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1);
    });

    for (final tone in PillTone.values) {
      testWidgets('${tone.name}: disabled while held, it springs back and throws nothing', (tester) async {
        Widget host(VoidCallback? onPressed) => PillButton(label: 'Go', tone: tone, onPressed: onPressed);
        await pump(tester, host(() {}));
        final gesture = await tester.startGesture(tester.getCenter(find.text('Go')));
        await tester.pumpAndSettle();
        expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, lessThan(1));
        await pump(tester, host(null));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1);
        await gesture.up();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('disabled: no gradient, no tap, TalkBack hears it is disabled', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, const PillButton(label: 'Submit', onPressed: null));
      expect(
        find.descendant(
          of: find.byType(PillButton),
          matching: find.byWidgetPredicate(
            (w) =>
                w is DecoratedBox && w.decoration is BoxDecoration && (w.decoration as BoxDecoration).gradient != null,
          ),
        ),
        findsNothing,
      );
      expect(
        tester.getSemantics(find.byType(FilledButton)),
        matchesSemantics(label: 'Submit', isButton: true, hasEnabledState: true, isEnabled: false, isFocusable: false),
      );
      handle.dispose();
    });

    testWidgets('loading: a spinner and no second tap', (tester) async {
      var taps = 0;
      await pump(tester, PillButton(label: 'Signing in', loading: true, onPressed: () => taps++));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.text('Signing in'), warnIfMissed: false);
      await tester.pump();
      expect(taps, 0);
    });

    testWidgets('secondary: card colour with brand words', (tester) async {
      await pump(tester, PillButton(label: 'Review', tone: PillTone.secondary, onPressed: () {}));
      expect(_colorOf(tester, 'Review'), lightTheme.colorScheme.primary);
    });

    testWidgets('a long label wraps at text scale 2.0 on 360 dp without overflow', (tester) async {
      tester.view.physicalSize = const Size(360, 690);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pump(
        tester,
        PillButton(
          label: 'পরীক্ষা শুরু করো, সময় চলবে ১ ঘণ্টা ৩০ মিনিট',
          icon: Icons.play_arrow_rounded,
          onPressed: () {},
        ),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('AppCard', () {
    testWidgets('a tappable card is one tap target', (tester) async {
      var taps = 0;
      await pump(tester, AppCard(onTap: () => taps++, child: const Text('2025-26 admission test')));
      await tester.tap(find.text('2025-26 admission test'));
      await tester.pumpAndSettle();
      expect(taps, 1);
      expect(find.descendant(of: find.byType(AppCard), matching: find.byType(InkWell)), findsOneWidget);
    });

    testWidgets('a plain card has no ripple and uses the card colour and border', (tester) async {
      await pump(tester, const AppCard(child: Text('Plain')), theme: darkTheme);
      expect(find.descendant(of: find.byType(AppCard), matching: find.byType(InkWell)), findsNothing);
      final material = tester.widget<Material>(
        find.descendant(of: find.byType(AppCard), matching: find.byType(Material)).first,
      );
      expect(material.color, BrandColors.dark.card);
      expect((material.shape! as RoundedRectangleBorder).side.color, BrandColors.dark.border);
    });
  });

  group('GradientHero', () {
    testWidgets('text inside is white, theme styles too', (tester) async {
      await pump(
        tester,
        GradientHero(
          child: Builder(
            builder: (context) => Column(
              children: [
                const Text('Plain words'),
                Text('Readiness 62%', style: Theme.of(context).textTheme.headlineSmall),
              ],
            ),
          ),
        ),
      );
      expect(_colorOf(tester, 'Plain words'), Colors.white);
      expect(_colorOf(tester, 'Readiness 62%'), Colors.white);
      final box = tester.widget<DecoratedBox>(
        find.descendant(of: find.byType(GradientHero), matching: find.byType(DecoratedBox)).first,
      );
      expect((box.decoration as BoxDecoration).gradient, BrandColors.light.heroGradient);
    });

    testWidgets('the decorative circles are hidden from TalkBack', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, const GradientHero(child: Text('Hello')));
      expect(find.bySemanticsLabel('Hello'), findsOneWidget);
      expect(find.descendant(of: find.byType(GradientHero), matching: find.byType(ExcludeSemantics)), findsNWidgets(2));
      handle.dispose();
    });
  });

  group('StatusChip', () {
    for (final (tone, expected) in [
      (ChipTone.success, AppPalette.correctLight),
      (ChipTone.danger, AppPalette.wrongLight),
      (ChipTone.warning, AppPalette.heldLight),
      (ChipTone.brand, AppPalette.indigo),
      (ChipTone.neutral, AppPalette.mutedLight),
    ]) {
      testWidgets('${tone.name}: icon and words in the tone colour', (tester) async {
        await pump(tester, StatusChip(label: 'Correct', icon: Icons.check_rounded, tone: tone));
        expect(find.byIcon(Icons.check_rounded), findsOneWidget);
        expect(_colorOf(tester, 'Correct'), expected);
        expect(tester.widget<Icon>(find.byIcon(Icons.check_rounded)).color, expected);
      });
    }
  });
}
