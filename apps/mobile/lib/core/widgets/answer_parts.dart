import 'package:material_ui/material_ui.dart';

import '../../app/theme/icons.dart';
import '../../app/theme/sheet.dart';
import '../../app/theme/tokens.dart';
import '../l10n/l10n.dart';
import '../subjects/subject_look.dart';
import 'option_bubble.dart';

// The parts an answered question is drawn with, shared by the review and the drill (D-045).

/// One option of an answered question, in the review, a drill and on a card: the correct one on green with a filled
/// letter, the student's wrong one on red, always with the words "Your answer" / "Correct answer" (Rule E5). [onTap]
/// while it can still be chosen.
class AnswerOption extends StatelessWidget {
  const AnswerOption({
    required this.letter,
    required this.child,
    this.correct = false,
    this.mine = false,
    this.unjudged = false,
    this.onTap,
    super.key,
  });

  final String letter;
  final Widget child;
  final bool correct;
  final bool mine;

  /// The student's choice on a question that isn't judged (held, or bonus without a key): in the pen's ink, neither
  /// green nor red.
  final bool unjudged;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final brand = BrandColors.of(context);
    final colors = AnswerColors.of(context);
    final sheet = SheetColors.read(context);
    final (ground, fill, onFill, ink) = switch ((correct, mine, unjudged)) {
      (true, _, _) => (colors.correctSoft, colors.correctFill, colors.onFill, colors.correct),
      (_, true, true) => (sheet.penSoft, sheet.pen, sheet.onPen, sheet.penInk),
      (_, true, _) => (colors.wrongSoft, colors.wrongFill, colors.onFill, colors.wrong),
      _ => (brand.card, null, null, brand.muted),
    };
    final tags = [if (mine) l10n.reviewYourAnswer, if (correct) l10n.reviewCorrectAnswer];
    final radius = BorderRadius.circular(32);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        container: true,
        button: onTap != null,
        label: onTap != null
            ? l10n.examOption(letter)
            : l10n.reviewOptionLabel(letter, [for (final t in tags) ', $t'].join()),
        child: Material(
          color: ground,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 64),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(9, 9, 18, 9),
                child: Row(
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(shape: BoxShape.circle, color: fill == null ? brand.ground : null),
                      child: OptionBubble(label: letter, filled: fill != null, fill: fill, onFill: onFill),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          child,
                          if (tags.isNotEmpty)
                            ExcludeSemantics(
                              child: Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Wrap(
                                  spacing: AppSpacing.md,
                                  children: [
                                    if (mine)
                                      _AnswerTag(
                                        icon: correct || unjudged ? AppIcons.person : AppIcons.close,
                                        color: ink,
                                        text: l10n.reviewYourAnswer,
                                      ),
                                    if (correct)
                                      _AnswerTag(icon: AppIcons.check, color: ink, text: l10n.reviewCorrectAnswer),
                                  ],
                                ),
                              ),
                            ),
                        ],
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

class _AnswerTag extends StatelessWidget {
  const _AnswerTag({required this.icon, required this.color, required this.text});

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, color: color, size: MediaQuery.textScalerOf(context).scale(16)),
      const SizedBox(width: 5),
      Flexible(
        child: Text(text, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: color)),
      ),
    ],
  );
}

/// The explanation, under the options on its subject's soft colour.
class ExplanationBox extends StatelessWidget {
  const ExplanationBox({required this.subject, required this.child, super.key});

  final String subject;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = SubjectLook.of(subject).colors(context);
    return DecoratedBox(
      key: const ValueKey('explanation-box'),
      decoration: BoxDecoration(color: colors.soft, borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Row(
                children: [
                  ExcludeSemantics(
                    child: Icon(
                      AppIcons.lightbulb,
                      color: colors.text,
                      size: MediaQuery.textScalerOf(context).scale(19),
                    ),
                  ),
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      context.l10n.reviewExplanation,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(color: colors.text),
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
