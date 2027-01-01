import 'package:material_ui/material_ui.dart';

import 'theme/motion.dart';
import 'theme/sheet.dart';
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

/// The bottom bar as a row of the answer sheet (Redesign 3.0, F109): every tab is a printed bubble with its icon and its
/// name under it, and the open one is filled with the pen's ink. The ink fills the tapped bubble from its middle (at
/// once under Reduce Motion). Every tab keeps its label and is well over 48 dp tall. The bar grows with the text size
/// instead of clipping its labels.
class AppNavBar extends StatelessWidget {
  const AppNavBar({required this.selectedIndex, required this.onSelected, required this.destinations, super.key});

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final List<AppNavDestination> destinations;

  static const double _bubble = 42;
  static const double _inset = 6;

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, 14),
      child: Padding(
        padding: const EdgeInsets.only(top: AppSpacing.sm),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: brand.navSurface,
            borderRadius: BorderRadius.circular(AppRadius.bar),
            boxShadow: brand.navShadow,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: _inset),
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
    final sheet = SheetColors.read(context);
    final time = AppMotion.of(context, AppDurations.navSpring);
    return Semantics(
      selected: selected,
      button: true,
      hint: position,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.bar),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 80, minWidth: AppSizes.minTapTarget),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: AppSpacing.sm),
            child: Column(
              // From the top, so the bubbles stay in one row when a long name has shrunk.
              children: [
                SizedBox.square(
                  dimension: AppNavBar._bubble,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      if (!selected)
                        DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: sheet.ring, width: 1.7),
                          ),
                          child: const SizedBox.expand(),
                        ),
                      AnimatedScale(
                        scale: selected ? 1 : 0,
                        duration: time,
                        curve: AppCurves.enter,
                        child: DecoratedBox(
                          key: selected ? const ValueKey('nav-bubble') : null,
                          decoration: BoxDecoration(shape: BoxShape.circle, color: sheet.pen),
                          child: const SizedBox.expand(),
                        ),
                      ),
                      Icon(
                        selected ? destination.selectedIcon : destination.icon,
                        size: 22,
                        color: selected ? sheet.onPen : brand.ink,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 3),
                // A label wider than its tab (Bangla at a large text size) shrinks just enough to fit whole,
                // never cut off.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    destination.label,
                    semanticsLabel: destination.semanticLabel,
                    maxLines: 1,
                    softWrap: false,
                    style: Theme.of(context).textTheme.labelSmall!
                        .copyWith(color: selected ? sheet.penInk : brand.navInactive),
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
