import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/tokens.dart';
import '../auth/session.dart';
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
        container: true, // read on its own, never joined to the title beside it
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

/// The [DemoBadge] in the demo, nothing for a signed-in student.
class GuestBadge extends ConsumerWidget {
  const GuestBadge({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      ref.watch(sessionProvider).value is GuestSession ? const DemoBadge() : const SizedBox.shrink();
}
