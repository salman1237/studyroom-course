import 'package:material_ui/material_ui.dart';

import '../../app/theme/tokens.dart';
import '../l10n/l10n.dart';

/// "Demo" pill shown on every screen in guest demo mode (FR-1.2). It never takes taps.
class DemoBadge extends StatelessWidget {
  const DemoBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    return IgnorePointer(
      child: Semantics(
        label: l10n.demoBadgeSemantics,
        excludeSemantics: true,
        child: DecoratedBox(
          decoration: BoxDecoration(color: scheme.tertiary, borderRadius: BorderRadius.circular(AppRadius.sm)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
            child: Text(
              l10n.demoBadge,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(color: scheme.onTertiary),
            ),
          ),
        ),
      ),
    );
  }
}
