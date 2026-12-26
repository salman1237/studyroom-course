import 'package:material_ui/material_ui.dart';

import 'theme/motion.dart';
import 'theme/tokens.dart';

/// One tab of [AppNavBar].
@immutable
class AppNavDestination {
  const AppNavDestination({required this.icon, required this.selectedIcon, required this.label, this.semanticLabel});

  final IconData icon;
  final IconData selectedIcon;
  final String label;

  /// What TalkBack reads when the shown [label] is a short form ("Unis" for "Universities").
  final String? semanticLabel;
}

/// The floating bottom bar (D-045, Redesign 2.0 F090): a rounded bar above the screen's edge; a gradient pill as
/// tall as the tab springs to the tapped tab and holds its icon and its label, both white, and the icon lifts.
/// Every tab keeps its label and is the bar's full height (well over 48 dp). With Reduce Motion the pill moves
/// without animating. The bar grows with the text size instead of clipping its labels.
class AppNavBar extends StatelessWidget {
  const AppNavBar({required this.selectedIndex, required this.onSelected, required this.destinations, super.key});

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final List<AppNavDestination> destinations;

  /// The icon's row inside a tab.
  static const double _iconRow = 32;
  static const double _inset = 6;
  static const double _top = 10;

  /// Space between the pill and its tab's sides.
  static const double _pillGap = 2;

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    final spring = AppMotion.of(context, AppDurations.navSpring);
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.md),
      child: Padding(
        padding: const EdgeInsets.only(top: AppSpacing.sm),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: brand.navSurface,
            borderRadius: BorderRadius.circular(AppRadius.bar),
            border: Border.all(color: brand.border),
            boxShadow: brand.navShadow,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final tabWidth = (constraints.maxWidth - 2 * _inset) / destinations.length;
                return Stack(
                  children: [
                    AnimatedPositioned(
                      key: const ValueKey('nav-bubble'),
                      duration: spring,
                      curve: AppCurves.spring,
                      top: _inset,
                      bottom: _inset,
                      left: _inset + tabWidth * selectedIndex + _pillGap,
                      width: tabWidth - 2 * _pillGap,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: BrandColors.navPill,
                          borderRadius: BorderRadius.circular(AppRadius.card),
                          boxShadow: brand.glow,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: _inset),
                      // Every tab is as tall as the tallest and lays out from the top, so the selected icon and label sit
                      // in the pill at any text size, also when one label has to shrink to fit.
                      child: IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var i = 0; i < destinations.length; i++)
                              Expanded(
                                child: _NavTab(
                                  destination: destinations[i],
                                  selected: i == selectedIndex,
                                  position: MaterialLocalizations.of(context)
                                      .tabLabel(tabIndex: i + 1, tabCount: destinations.length),
                                  onTap: () => onSelected(i),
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
      ),
    );
  }
}

class _NavTab extends StatelessWidget {
  const _NavTab({required this.destination, required this.selected, required this.position, required this.onTap});

  final AppNavDestination destination;
  final bool selected;

  /// "Tab 2 of 4", as Material's bar announces it.
  final String position;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    final theme = Theme.of(context);
    final lift = AppMotion.of(context, AppDurations.lift);
    // The icon and label turn white only once the pill has settled back from its spring overshoot under them, and
    // grey as soon as it leaves, so they are never white on the bar's white or grey on the pill for more than a frame or two.
    final colourTime = AppMotion.of(context, AppDurations.navSpring);
    final colourCurve = selected ? const Threshold(0.8) : const Threshold(0);
    final bangla = Localizations.localeOf(context).languageCode == 'bn';
    final labelStyle = theme.textTheme.labelSmall!.copyWith(
      fontSize: bangla ? 13 : 11,
      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
      color: selected ? Colors.white : brand.navInactive,
    );
    return Semantics(
      selected: selected,
      button: true,
      hint: position,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 72, minWidth: AppSizes.minTapTarget),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppNavBar._pillGap + 2,
              AppNavBar._top,
              AppNavBar._pillGap + 2,
              AppSpacing.md,
            ),
            child: Column(
              children: [
                SizedBox(
                  height: AppNavBar._iconRow,
                  child: Center(
                    child: AnimatedScale(
                      scale: selected ? 1.08 : 1,
                      duration: lift,
                      curve: AppCurves.spring,
                      child: AnimatedSlide(
                        offset: selected ? const Offset(0, -0.04) : Offset.zero,
                        duration: lift,
                        curve: AppCurves.spring,
                        child: TweenAnimationBuilder<Color?>(
                          tween: ColorTween(end: selected ? Colors.white : brand.navInactive),
                          duration: colourTime,
                          curve: colourCurve,
                          builder: (context, colour, _) =>
                              Icon(selected ? destination.selectedIcon : destination.icon, size: 22, color: colour),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                // A label wider than its tab (Bangla at a large text size) shrinks just enough to fit whole,
                // never cut off.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: AnimatedDefaultTextStyle(
                    duration: colourTime,
                    curve: colourCurve,
                    style: labelStyle,
                    child: Text(
                      destination.label,
                      semanticsLabel: destination.semanticLabel,
                      maxLines: 1,
                      softWrap: false,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
