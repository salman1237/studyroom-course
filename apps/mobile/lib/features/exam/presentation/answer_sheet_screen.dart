import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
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
            Text(l10n.examAnswered(exam.answeredCount, paper.questions.length), style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.sm),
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
            const SizedBox(height: AppSpacing.md),
            const _Legend(),
            const SizedBox(height: AppSpacing.md),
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

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    Widget item(Color fill, Color border, IconData? icon, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(
            color: fill,
            border: Border.all(color: border, width: 2),
            borderRadius: BorderRadius.circular(4),
          ),
          child: icon == null ? null : Icon(icon, size: 14, color: scheme.tertiary),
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
          item(scheme.primaryContainer, scheme.primary, null, l10n.omrLegendAnswered),
          item(scheme.surface, scheme.tertiary, Icons.flag, l10n.omrLegendFlagged),
          item(scheme.surface, scheme.outline, null, l10n.omrLegendBlank),
        ],
      ),
    );
  }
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
    final scheme = theme.colorScheme;
    final answered = letter != null;
    final state = switch ((answered, flagged)) {
      (true, true) => l10n.omrAnsweredFlagged,
      (true, false) => l10n.omrStateAnswered,
      (false, true) => l10n.omrStateFlagged,
      (false, false) => l10n.omrStateBlank,
    };
    return Semantics(
      button: true,
      label: l10n.omrCell(semanticsNumber, state),
      excludeSemantics: true,
      child: Material(
        color: answered ? scheme.primaryContainer : scheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          side: BorderSide(color: flagged ? scheme.tertiary : (answered ? scheme.primary : scheme.outline), width: 2),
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
                      Text(number, style: theme.textTheme.labelLarge),
                      if (flagged) Icon(Icons.flag, size: 14, color: scheme.tertiary),
                    ],
                  ),
                  Text(letter ?? '–', style: theme.textTheme.titleMedium),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
