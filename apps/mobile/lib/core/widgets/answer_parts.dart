import 'package:material_ui/material_ui.dart';

import '../../app/theme/tokens.dart';
import '../l10n/l10n.dart';

// The parts an answered question is drawn with, shared by the review and the drill (D-045).

/// An option's letter in a circle: filled with [color] where the option is marked (your answer, the correct one),
/// outlined otherwise. It grows with the text, so the letter always fits.
class AnswerLetter extends StatelessWidget {
  const AnswerLetter({required this.letter, required this.color, super.key});

  final String letter;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final size = 34 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0);
    final fill = color;
    final ink = fill == null ? brand.muted : inkOn(fill);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: fill,
        border: fill == null ? Border.all(color: theme.colorScheme.outline, width: 2) : null,
      ),
      child: Text(
        letter,
        style: theme.textTheme.titleSmall?.copyWith(color: ink, fontWeight: FontWeight.w800),
      ),
    );
  }
}

/// White or the dark ink, whichever stands out more on [fill] (a mid-tone answer colour fools a brightness guess).
Color inkOn(Color fill) {
  double contrast(Color a, Color b) {
    final (l1, l2) = (a.computeLuminance(), b.computeLuminance());
    return (l1 > l2 ? l1 + 0.05 : l2 + 0.05) / (l1 > l2 ? l2 + 0.05 : l1 + 0.05);
  }

  return contrast(Colors.white, fill) >= contrast(AppPalette.inkLight, fill) ? Colors.white : AppPalette.inkLight;
}

/// The explanation, in a soft primary-tinted box under the options.
class ExplanationBox extends StatelessWidget {
  const ExplanationBox({required this.child, super.key});

  /// [color] at 8% over the card: the gradient's two ends.
  static Color tintOf(BuildContext context, Color color) =>
      Color.alphaBlend(color.withValues(alpha: 0.08), BrandColors.of(context).card);

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final brand = BrandColors.of(context);
    return DecoratedBox(
      key: const ValueKey('explanation-box'),
      // Redesign 2.0: a soft violet-to-indigo tint with its edge (the words are checked on its darker end).
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [ExplanationBox.tintOf(context, AppPalette.violet), ExplanationBox.tintOf(context, scheme.primary)],
        ),
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: Color.alphaBlend(AppPalette.violet.withValues(alpha: 0.25), brand.card)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Row(
                children: [
                  ExcludeSemantics(
                    child: Icon(
                      Icons.lightbulb_outline,
                      color: scheme.primary,
                      size: MediaQuery.textScalerOf(context).scale(18),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Flexible(
                    child: Text(
                      context.l10n.reviewExplanation,
                      style: theme.textTheme.titleSmall?.copyWith(color: scheme.primary, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            child,
          ],
        ),
      ),
    );
  }
}

/// The question's subject, as a muted pill.
class SubjectPill extends StatelessWidget {
  const SubjectPill(this.name, {super.key});

  /// The muted colour at 10% over the card: visible on any surface, the words keep 4.5:1.
  static Color backgroundOf(BuildContext context) {
    final brand = BrandColors.of(context);
    return Color.alphaBlend(brand.muted.withValues(alpha: 0.10), brand.card);
  }

  final String name;

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    return DecoratedBox(
      // Its own tint over the card colour, so it shows on a card and on the grey ground alike.
      decoration: BoxDecoration(
        color: SubjectPill.backgroundOf(context),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: AppSpacing.xs),
        child: Text(
          name,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(color: brand.muted, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}
