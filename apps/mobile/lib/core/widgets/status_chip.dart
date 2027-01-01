import 'package:material_ui/material_ui.dart';

import '../../app/theme/tokens.dart';

enum ChipTone { neutral, brand, success, warning, danger }

/// A small pill with an icon and words (D-045). The tone sets the colour, but the meaning is always in the icon and
/// the words too (Rule E5). The colours are the theme's tokens, so they meet 4.5:1 on their ground (NFR-A3).
class StatusChip extends StatelessWidget {
  const StatusChip({required this.label, required this.icon, this.tone = ChipTone.neutral, super.key});

  final String label;
  final IconData icon;
  final ChipTone tone;

  /// The chip's own opaque ground, so the words read the same on the paper or on a panel: every tone keeps 4.5:1.
  static Color groundOf(BuildContext context, ChipTone tone) {
    final theme = Theme.of(context);
    final answers = AnswerColors.of(context);
    return switch (tone) {
      ChipTone.neutral => theme.colorScheme.surfaceContainerHighest,
      ChipTone.brand => theme.colorScheme.primaryContainer,
      ChipTone.success => answers.correctSoft,
      ChipTone.warning => answers.heldSoft,
      ChipTone.danger => answers.wrongSoft,
    };
  }

  static Color colorOf(BuildContext context, ChipTone tone) {
    final theme = Theme.of(context);
    final answers = theme.extension<AnswerColors>() ?? AnswerColors.light;
    return switch (tone) {
      ChipTone.neutral => BrandColors.of(context).muted,
      ChipTone.brand => theme.colorScheme.onPrimaryContainer,
      ChipTone.success => answers.correct,
      ChipTone.warning => answers.held,
      ChipTone.danger => answers.wrong,
    };
  }

  @override
  Widget build(BuildContext context) {
    final color = colorOf(context, tone);
    return DecoratedBox(
      decoration: BoxDecoration(color: groundOf(context, tone), borderRadius: BorderRadius.circular(AppRadius.pill)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Grows with the text, so it still reads as a sign beside large words.
            Icon(icon, size: MediaQuery.textScalerOf(context).scale(16), color: color),
            const SizedBox(width: AppSpacing.xs),
            Flexible(
              child: Text(label, style: Theme.of(context).textTheme.labelMedium!.copyWith(color: color)),
            ),
          ],
        ),
      ),
    );
  }
}
