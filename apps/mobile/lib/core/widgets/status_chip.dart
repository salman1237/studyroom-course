import 'package:material_ui/material_ui.dart';

import '../../app/theme/tokens.dart';

enum ChipTone { neutral, brand, success, warning, danger }

/// A small pill with an icon and words (D-045). The tone sets the colour, but the meaning is always in the icon and
/// the words too (Rule E5). The colours are the answer-state tokens, so they meet 4.5:1 on their tint (NFR-A3).
class StatusChip extends StatelessWidget {
  const StatusChip({required this.label, required this.icon, this.tone = ChipTone.neutral, super.key});

  final String label;
  final IconData icon;
  final ChipTone tone;

  /// The tint behind the words, laid over the card colour inside the chip, so the words read the same on a card
  /// or on the grey ground: every tone keeps 4.5:1.
  static const double tintAlpha = 0.06;

  /// The chip's own opaque background for [color].
  static Color backgroundOf(BuildContext context, Color color) =>
      Color.alphaBlend(color.withValues(alpha: tintAlpha), BrandColors.of(context).card);

  static Color colorOf(BuildContext context, ChipTone tone) {
    final theme = Theme.of(context);
    final answers = theme.extension<AnswerColors>() ?? AnswerColors.light;
    return switch (tone) {
      ChipTone.neutral => BrandColors.of(context).muted,
      ChipTone.brand => theme.colorScheme.primary,
      ChipTone.success => answers.correct,
      ChipTone.warning => answers.held,
      ChipTone.danger => answers.wrong,
    };
  }

  @override
  Widget build(BuildContext context) {
    final color = colorOf(context, tone);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: backgroundOf(context, color),
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: AppSpacing.xs),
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
