import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../app/theme/sheet.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/bubbles/bubble_wall.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/brand_badge.dart';
import '../../../core/widgets/sheet_hero.dart';
import '../../../core/widgets/sheet_page.dart';

/// Shown for the moment the stored token is checked (FR-1.3; Redesign 3.0, F109): the student's sheet covered in
/// bubbles, some filled in the logo's colours, round the Campus365 logo and the app's name.
class LaunchScreen extends StatelessWidget {
  const LaunchScreen({super.key});

  static const _columns = 18;
  static const _colors = [SheetPalette.onSheet, PenColors.body, Color(0xFFFF4B5C), Color(0xFF12B76A), Colors.white];

  /// Which bubbles are filled is always the same, so the wall never flickers when it is drawn again.
  static double _chance(int n) {
    final x = math.sin(n * 12.9898) * 43758.5453;
    return x - x.floorToDouble();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final night = Theme.of(context).brightness == Brightness.dark;
    final sheet = SheetColors.read(context);
    return Scaffold(
      body: SheetPage(
        child: SheetHero(
          padding: EdgeInsets.zero,
          borderRadius: BorderRadius.zero,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final cell = constraints.maxWidth / _columns;
              final rows = (constraints.maxHeight / cell).ceil();
              return Stack(
                fit: StackFit.expand,
                children: [
                  OverflowBox(
                    alignment: Alignment.topCenter,
                    maxHeight: double.infinity,
                    child: BubbleWall(
                      columns: _columns,
                      rows: rows,
                      ring: sheet.heroRing,
                      fill: (column, row) {
                        // Room for the logo and the name in the middle.
                        final dx = (column - (_columns - 1) / 2) / (_columns / 2);
                        final dy = (row - (rows - 1) / 2) / (rows / 2) * 1.62;
                        if (math.sqrt(dx * dx + dy * dy) < 0.72) return null;
                        final chance = _chance(column * 13 + row * 41);
                        if (chance >= 0.2) return Colors.transparent;
                        final color = _colors[(chance * 25).floor() % _colors.length];
                        return night && color == SheetPalette.onSheet ? sheet.heroDot : color;
                      },
                    ),
                  ),
                  Center(
                    child: Semantics(
                      container: true,
                      explicitChildNodes: true, // the app's name after it, on its own
                      label: l10n.launchChecking,
                      liveRegion: true,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const BrandBadge(key: ValueKey('launch-logo'), size: 116, round: true),
                          const SizedBox(height: AppSpacing.lg),
                          Builder(
                            builder: (context) => Text(
                              l10n.appTitle,
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.displaySmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
