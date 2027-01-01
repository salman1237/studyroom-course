import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/l10n/l10n.dart';
import 'nav_bar.dart';
import 'theme/icons.dart';

/// Bottom navigation (the floating [AppNavBar], D-045): Home · Papers · Practice · Progress · Universities (F076, Q-33). Each tab keeps its own navigation stack.
/// System back on another tab's root returns to Home first; back on Home leaves the app (Android convention).
class AppShell extends StatelessWidget {
  const AppShell({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final onHome = navigationShell.currentIndex == 0;
    return PopScope(
      canPop: onHome,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) navigationShell.goBranch(0);
      },
      child: Scaffold(
        body: navigationShell,
        bottomNavigationBar: AppNavBar(
          selectedIndex: navigationShell.currentIndex,
          onSelected: (index) =>
              navigationShell.goBranch(index, initialLocation: index == navigationShell.currentIndex),
          destinations: [
            AppNavDestination(icon: AppIcons.home, selectedIcon: AppIcons.home, label: l10n.navHome),
            AppNavDestination(icon: AppIcons.papers, selectedIcon: AppIcons.papers, label: l10n.navPapers),
            AppNavDestination(icon: AppIcons.practice, selectedIcon: AppIcons.practice, label: l10n.navPractice),
            AppNavDestination(icon: AppIcons.progress, selectedIcon: AppIcons.progress, label: l10n.navProgress),
            AppNavDestination(
              icon: AppIcons.universities,
              selectedIcon: AppIcons.universities,
              label: l10n.navUniversitiesShort,
              semanticLabel: l10n.navUniversities,
            ),
          ],
        ),
      ),
    );
  }
}
