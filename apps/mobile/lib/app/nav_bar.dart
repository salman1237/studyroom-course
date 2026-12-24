import 'package:material_ui/material_ui.dart';

import 'theme/motion.dart';
import 'theme/tokens.dart';

/// One tab of [AppNavBar].
@immutable
class AppNavDestination {
  const AppNavDestination({required this.icon, required this.selectedIcon, required this.label});

  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

/// The floating bottom bar (D-045): a rounded bar above the screen's edge; a gradient bubble springs to the tapped
/// tab and its icon lifts. Every tab keeps its label and is the bar's full height (well over 48 dp). With Reduce
/// Motion the bubble moves without animating. The bar grows with the text size instead of clipping its labels.
class AppNavBar extends StatelessWidget {
  const AppNavBar({required this.selectedIndex, required this.onSelected, required this.destinations, super.key});

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final List<AppNavDestination> destinations;

  static const double _bubbleWidth = 56;
  static const double _bubbleHeight = 32;
  static const double _inset = 6;
  static const double _top = 10;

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
                      top: _top,
                      left: _inset + tabWidth * selectedIndex + (tabWidth - _bubbleWidth) / 2,
                      width: _bubbleWidth,
                      height: _bubbleHeight,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: brand.accentGradient,
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                          boxShadow: brand.glow,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: _inset),
                      // Every tab is as tall as the tallest and lays out from the top, so the selected icon sits in the
                      // bubble at any text size, also when one label has to shrink to fit.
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
    final bangla = Localizations.localeOf(context).languageCode == 'bn';
    final labelStyle = theme.textTheme.labelSmall!.copyWith(
      fontSize: bangla ? 13 : 11,
      color: selected ? brand.navActiveLabel : brand.navInactive,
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
            padding: const EdgeInsets.fromLTRB(2, AppNavBar._top, 2, AppSpacing.md),
            child: Column(
              children: [
                SizedBox(
                  height: AppNavBar._bubbleHeight,
                  child: Center(
                    child: AnimatedScale(
                      scale: selected ? 1.08 : 1,
                      duration: lift,
                      curve: AppCurves.spring,
                      child: AnimatedSlide(
                        offset: selected ? const Offset(0, -0.04) : Offset.zero,
                        duration: lift,
                        curve: AppCurves.spring,
                        child: Icon(
                          selected ? destination.selectedIcon : destination.icon,
                          size: 22,
                          color: selected ? Colors.white : brand.navInactive,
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
                    duration: AppMotion.of(context, AppDurations.tap),
                    style: labelStyle,
                    child: Text(destination.label, maxLines: 1, softWrap: false),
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
