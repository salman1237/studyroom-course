import 'package:material_ui/material_ui.dart';

import '../../../app/theme/icons.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../domain/grading.dart' show Outcome;

/// The foot after an answer: right on green, wrong on red with the right letter, skipped on the quiet ground; and the
/// way on. Read out as soon as it appears: the student has just tapped an option.
class AnsweredFoot extends StatelessWidget {
  const AnsweredFoot({
    required this.outcome,
    required this.letters,
    required this.last,
    required this.onNext,
    this.note,
    super.key,
  });

  final Outcome? outcome;

  /// The right option's letter, or letters.
  final List<String> letters;
  final bool last;
  final VoidCallback onNext;

  /// A reservation about the answer ("Answer not verified yet", F112), under it and in what TalkBack says.
  final String? note;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final brand = BrandColors.of(context);
    final colors = AnswerColors.of(context);
    final answer = l10n.drillItIs(letters.join(', '));
    // The word stands over the answer: never the colour and a sign alone (Rule E5).
    final (ground, ink, icon, word, words) = switch (outcome) {
      Outcome.right => (colors.correctSoft, colors.correct, AppIcons.check, null, l10n.drillThatsRight),
      Outcome.wrong => (colors.wrongSoft, colors.wrong, AppIcons.close, l10n.reviewWrong, answer),
      _ => (brand.card, brand.ink, AppIcons.blank, l10n.drillSkipped, answer),
    };
    final stacked = MediaQuery.textScalerOf(context).scale(1) > 1.35;
    final said = Semantics(
      key: const ValueKey('drill-outcome'),
      container: true,
      liveRegion: true,
      label: [if (word == null) l10n.reviewCorrect else '$word. $words', ?note].join('. '),
      excludeSemantics: true,
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(shape: BoxShape.circle, color: ink),
            child: Icon(icon, size: 22, color: ground),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (word != null) ...[
                  Text(word, style: text.labelLarge?.copyWith(color: ink, height: 1.2)),
                  const SizedBox(height: 3),
                ],
                Text(words, style: text.headlineSmall?.copyWith(color: ink)),
                if (note case final note?)
                  Text(
                    note,
                    key: const ValueKey('answer-note'),
                    style: text.bodyMedium?.copyWith(color: brand.ink, fontWeight: FontWeight.w500),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    final next = PillButton(label: last ? l10n.drillSeeSummary : l10n.drillNext, expand: stacked, onPressed: onNext);
    return Material(
      color: ground,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: AppSpacing.md),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, AppSpacing.lg, 20, 0),
          child: stacked
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    said,
                    const SizedBox(height: AppSpacing.md),
                    next,
                  ],
                )
              : Row(
                  children: [
                    Expanded(child: said),
                    const SizedBox(width: AppSpacing.sm),
                    next,
                  ],
                ),
        ),
      ),
    );
  }
}
