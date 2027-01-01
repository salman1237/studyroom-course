// F047, F109: the shared widgets of the look: pill button, panel, sheet, status chip.
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/theme/icons.dart';
import 'package:studyroom_course/app/theme/sheet.dart';
import 'package:studyroom_course/app/theme/theme.dart';
import 'package:studyroom_course/app/theme/tokens.dart';
import 'package:studyroom_course/core/widgets/app_card.dart';
import 'package:studyroom_course/core/widgets/pill_button.dart';
import 'package:studyroom_course/core/widgets/sheet_hero.dart';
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
    Color? fillOf(WidgetTester tester) =>
        tester.widget<FilledButton>(find.byType(FilledButton)).style?.backgroundColor?.resolve(const {});

    testWidgets("primary: the pen's ink, flat, at least 56 dp, calls back", (tester) async {
      var taps = 0;
      await pump(tester, PillButton(label: 'Start the mock', icon: AppIcons.arrowForward, onPressed: () => taps++));
      expect(tester.getSize(find.byType(PillButton)).height, greaterThanOrEqualTo(AppSizes.buttonHeight));
      final sheet = lightTheme.extension<SheetColors>()!;
      expect(_colorOf(tester, 'Start the mock'), sheet.onPen);
      expect(fillOf(tester), sheet.pen);
      await tester.tap(find.text('Start the mock'));
      await tester.pumpAndSettle();
      expect(taps, 1);
    });

    testWidgets("ink: the dark ink on a sheet by day and on a cover at night; the sheet's own colour on a dark sheet", (
      tester,
    ) async {
      Widget on({Color? cover}) => SheetHero(
        color: cover,
        child: PillButton(label: 'Go', tone: PillTone.ink, onPressed: () {}),
      );
      await pump(tester, on());
      expect((fillOf(tester), _colorOf(tester, 'Go')), (SheetPalette.onSheet, Colors.white));
      await pump(tester, on(), theme: darkTheme);
      await tester.pumpAndSettle();
      expect((fillOf(tester), _colorOf(tester, 'Go')), (SheetColor.pencil.color, SheetPalette.onSheet));
      await pump(tester, on(cover: SheetPalette.covers[1]), theme: darkTheme);
      await tester.pumpAndSettle();
      expect((fillOf(tester), _colorOf(tester, 'Go')), (SheetPalette.onSheet, Colors.white));
    });

    testWidgets('danger: the wrong-answer red with its own words', (tester) async {
      await pump(tester, PillButton(label: 'Delete', tone: PillTone.danger, onPressed: () {}));
      expect((fillOf(tester), _colorOf(tester, 'Delete')), (AnswerColors.light.wrongFill, AnswerColors.light.onFill));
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

    testWidgets('disabled: grey, no tap, TalkBack hears it is disabled', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, const PillButton(label: 'Hand in', onPressed: null));
      expect(_colorOf(tester, 'Hand in'), lightTheme.colorScheme.onSurfaceVariant);
      expect(
        tester.getSemantics(find.byType(FilledButton)),
        matchesSemantics(label: 'Hand in', isButton: true, hasEnabledState: true, isEnabled: false, isFocusable: false),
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

    testWidgets('secondary: an outline round plain words', (tester) async {
      await pump(tester, PillButton(label: 'Review', tone: PillTone.secondary, onPressed: () {}));
      expect(find.byType(OutlinedButton), findsOneWidget);
      expect(_colorOf(tester, 'Review'), BrandColors.light.ink);
    });

    testWidgets('a long label wraps at text scale 2.0 on 360 dp without overflow', (tester) async {
      tester.view.physicalSize = const Size(360, 690);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pump(
        tester,
        PillButton(
          label: 'পরীক্ষা শুরু করো, সময় চলবে ১ ঘণ্টা ৩০ মিনিট',
          icon: AppIcons.arrowForward,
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

    testWidgets(
      'a plain card is a flat panel: no ripple, no border, no shadow; the chosen one has the pen\'s outline',
      (tester) async {
        await pump(tester, const AppCard(child: Text('Plain')), theme: darkTheme);
        expect(find.descendant(of: find.byType(AppCard), matching: find.byType(InkWell)), findsNothing);
        final material = tester.widget<Material>(
          find.descendant(of: find.byType(AppCard), matching: find.byType(Material)).first,
        );
        expect(material.color, BrandColors.dark.card);
        expect((material.shape! as RoundedRectangleBorder).side, BorderSide.none);
        expect(material.elevation, 0);
        await pump(tester, const AppCard(highlighted: true, child: Text('Chosen')));
        await tester.pumpAndSettle(); // the theme changes over
        final chosen = tester.widget<Material>(
          find.descendant(of: find.byType(AppCard), matching: find.byType(Material)).first,
        );
        expect((chosen.shape! as RoundedRectangleBorder).side.color, lightTheme.extension<SheetColors>()!.pen);
      },
    );
  });

  group('SheetHero', () {
    for (final (name, theme, cover, ground, ink) in [
      ('by day', lightTheme, null, SheetColor.pencil.color, SheetPalette.onSheet),
      ('by night', darkTheme, null, darkTheme.extension<SheetColors>()!.hero, Colors.white),
      ('a cover by night', darkTheme, SheetPalette.covers[1], SheetPalette.covers[1], SheetPalette.onSheet),
    ]) {
      testWidgets("$name: the sheet's ground with its own ink, in theme styles and icons too", (tester) async {
        await pump(
          tester,
          SheetHero(
            color: cover,
            child: Builder(
              builder: (context) => Column(
                children: [
                  const Text('Plain words'),
                  Text('62%', style: Theme.of(context).textTheme.headlineSmall),
                  const Icon(AppIcons.check),
                ],
              ),
            ),
          ),
          theme: theme,
        );
        expect(_colorOf(tester, 'Plain words'), ink);
        expect(_colorOf(tester, '62%'), ink);
        expect(IconTheme.of(tester.element(find.byIcon(AppIcons.check))).color, ink);
        final sheet = tester.widget<Material>(
          find.descendant(of: find.byType(SheetHero), matching: find.byType(Material)).first,
        );
        expect(sheet.color, ground);
      });
    }
  });

  group('StatusChip', () {
    for (final (tone, expected) in [
      (ChipTone.success, AppPalette.correctLight),
      (ChipTone.danger, AppPalette.wrongLight),
      (ChipTone.warning, AppPalette.heldLight),
      (ChipTone.brand, lightTheme.colorScheme.onPrimaryContainer),
      (ChipTone.neutral, AppPalette.mutedLight),
    ]) {
      testWidgets('${tone.name}: icon and words in the tone colour', (tester) async {
        await pump(tester, StatusChip(label: 'Correct', icon: AppIcons.check, tone: tone));
        expect(find.byIcon(AppIcons.check), findsOneWidget);
        expect(_colorOf(tester, 'Correct'), expected);
        expect(tester.widget<Icon>(find.byIcon(AppIcons.check)).color, expected);
      });
    }
  });
}
