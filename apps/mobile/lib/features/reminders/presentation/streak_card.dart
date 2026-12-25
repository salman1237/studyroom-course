import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/app_card.dart';
import '../data/streak_data.dart';
import '../domain/streak.dart';

/// The study streak on Course home (FR-17, F059): days in a row with an answered question, and what today needs.
/// Encouragement only: nothing here is a mark. Hidden until it has been read.
class StreakCard extends ConsumerWidget {
  const StreakCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final streak = ref.watch(streakProvider).value;
    if (streak == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final active = streak.days > 0;
    final heading = active ? l10n.streakDays(streak.days) : l10n.streakNone;
    final line = switch (streak) {
      Streak(studiedToday: true) => l10n.streakDone,
      Streak(days: > 0) => l10n.streakKeep,
      _ => l10n.streakStart,
    };
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: MergeSemantics(
        child: Row(
          children: [
            ExcludeSemantics(
              child: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  gradient: active ? brand.heroGradient : null,
                  color: active ? null : theme.colorScheme.surfaceContainerHighest,
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.local_fire_department_rounded, color: active ? Colors.white : brand.muted),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(heading, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: AppSpacing.xs),
                  Text(line, style: theme.textTheme.bodyMedium?.copyWith(color: brand.muted)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
