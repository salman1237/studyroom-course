import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/notice.dart';
import '../data/exam_controller.dart';
import '../data/exam_screens_data.dart';
import '../domain/exam_paper.dart';
import 'exam_text.dart';

/// The answer sheet (FR-4.3): every question as a numbered cell (answered, flagged, blank), filtered by subject. A tap
/// returns to the exam at that question (the route pops with its index).
class AnswerSheetScreen extends ConsumerStatefulWidget {
  const AnswerSheetScreen({required this.attemptId, super.key});

  final String attemptId;

  @override
  ConsumerState<AnswerSheetScreen> createState() => _AnswerSheetScreenState();
}

class _AnswerSheetScreenState extends ConsumerState<AnswerSheetScreen> {
  /// The subject shown; null for all.
  String? _subject;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final exam = ref.watch(examControllerProvider).value;
    final names = ref.watch(subjectNamesProvider).value;
    if (exam == null || exam.attemptId != widget.attemptId || exam.submitted) {
      return Scaffold(
        appBar: AppTopBar(title: l10n.omrTitle),
        body: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Notice(message: l10n.examNotRunning),
        ),
      );
    }
    final paper = exam.paper;
    final letters = optionLetters(context, paper.language);
    final subjects = <String>{for (final q in paper.questions) q.subject}.toList(); // in paper order
    final subject = subjects.contains(_subject) ? _subject : null;
    return Scaffold(
      appBar: AppTopBar(title: l10n.omrTitle),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l10n.examAnswered(exam.answeredCount, paper.questions.length),
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  const _Legend(),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                ChoiceChip(
                  label: Text(l10n.omrAllSubjects),
                  selected: subject == null,
                  onSelected: (_) => setState(() => _subject = null),
                ),
                for (final s in subjects)
                  ChoiceChip(
                    label: Text(subjectName(names, s, language)),
                    selected: subject == s,
                    onSelected: (_) => setState(() => _subject = s),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final (i, q) in paper.questions.indexed)
                  if (subject == null || q.subject == subject)
                    _Cell(
                      number: localDigits('${q.num}', language),
                      semanticsNumber: q.num,
                      letter: switch (exam.answers[q.id]) {
                        final choice? => letters[choices.indexOf(choice)],
                        null => null,
                      },
                      flagged: exam.flags.contains(q.id),
                      onTap: () => context.pop(i),
                    ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The three cell looks, with words (the cells say their state to TalkBack themselves).
class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final look = _CellLook.of(context);
    Widget item(_CellState state, IconData? icon, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(
            color: look.fill(state),
            border: Border.all(color: look.border(state), width: 2),
            borderRadius: BorderRadius.circular(6),
          ),
          child: icon == null ? null : Icon(icon, size: 14, color: look.flag),
        ),
        const SizedBox(width: AppSpacing.xs),
        Flexible(child: Text(text)), // wraps at large text sizes
      ],
    );
    return ExcludeSemantics(
      child: Wrap(
        spacing: AppSpacing.md,
        runSpacing: AppSpacing.xs,
        children: [
          item(_CellState.answered, null, l10n.omrLegendAnswered),
          item(_CellState.flagged, Icons.flag_rounded, l10n.omrLegendFlagged),
          item(_CellState.blank, null, l10n.omrLegendBlank),
        ],
      ),
    );
  }
}

enum _CellState { answered, flagged, blank }

/// The cell colours (D-045): answered in a brand tint, flagged with the amber "held" colour and a flag, blank plain.
class _CellLook {
  _CellLook.of(BuildContext context)
    : brand = BrandColors.of(context),
      primary = Theme.of(context).colorScheme.primary,
      outline = Theme.of(context).colorScheme.outline,
      flag = (Theme.of(context).extension<AnswerColors>() ?? AnswerColors.light).held;

  final BrandColors brand;
  final Color primary;

  /// A blank cell's edge: the theme outline, so blank cells still stand out from the ground (not the hairline).
  final Color outline;
  final Color flag;

  Color fill(_CellState s) =>
      s == _CellState.answered ? Color.alphaBlend(primary.withValues(alpha: 0.12), brand.card) : brand.card;

  Color border(_CellState s) => switch (s) {
    _CellState.answered => primary,
    _CellState.flagged => flag,
    _CellState.blank => outline,
  };
}

class _Cell extends StatelessWidget {
  const _Cell({
    required this.number,
    required this.semanticsNumber,
    required this.letter,
    required this.flagged,
    required this.onTap,
  });

  final String number;
  final int semanticsNumber;

  /// The chosen option's printed letter; null when blank.
  final String? letter;
  final bool flagged;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final look = _CellLook.of(context);
    final answered = letter != null;
    final state = switch ((answered, flagged)) {
      (true, true) => l10n.omrAnsweredFlagged,
      (true, false) => l10n.omrStateAnswered,
      (false, true) => l10n.omrStateFlagged,
      (false, false) => l10n.omrStateBlank,
    };
    // A flagged cell shows the flag's colour even when answered (the letter says it is answered).
    final border = flagged
        ? look.border(_CellState.flagged)
        : look.border(answered ? _CellState.answered : _CellState.blank);
    return Semantics(
      button: true,
      label: l10n.omrCell(semanticsNumber, state),
      excludeSemantics: true,
      child: Material(
        color: look.fill(answered ? _CellState.answered : _CellState.blank),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          side: BorderSide(color: border, width: answered || flagged ? 2 : 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 56, minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xs),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(number, style: theme.textTheme.labelLarge?.copyWith(color: look.brand.muted)),
                      if (flagged) Icon(Icons.flag_rounded, size: 14, color: look.flag),
                    ],
                  ),
                  Text(
                    letter ?? '–',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: answered ? look.primary : look.brand.muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
