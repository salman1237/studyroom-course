import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/motion.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/content/rich_field.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/answer_parts.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/gradient_hero.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/rich_question.dart';
import '../../../core/widgets/status_chip.dart';
import '../../../domain/grading.dart' show Outcome;
import '../../exam/data/exam_screens_data.dart';
import '../../exam/domain/exam_paper.dart';
import '../../exam/presentation/exam_text.dart';
import '../../papers/presentation/paper_text.dart';
import '../data/drill_controller.dart';

/// A subject drill in instant explanation mode (FR-4.7): one question at a time; after an answer, right or wrong in
/// colour, icon and words, the correct option and the explanation; then the next. Not timed, not a mock. Leaving asks
/// first and keeps what was answered; the end shows a summary.
class DrillScreen extends ConsumerStatefulWidget {
  const DrillScreen({super.key});

  @override
  ConsumerState<DrillScreen> createState() => _DrillScreenState();
}

class _DrillScreenState extends ConsumerState<DrillScreen> {
  bool _saveFailed = false;

  Future<void> _answer(String? choice) async {
    setState(() => _saveFailed = false);
    try {
      await ref.read(drillControllerProvider.notifier).answer(choice);
    } on Object {
      if (mounted) setState(() => _saveFailed = true); // nothing shown as answered: it can be tried again
    }
  }

  Future<void> _leave() async {
    final l10n = context.l10n;
    final end = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.drillEndTitle),
        content: Text(l10n.drillEndBody),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(l10n.drillKeepGoing)),
          TextButton(onPressed: () => Navigator.of(context).pop(true), child: Text(l10n.drillEnd)),
        ],
      ),
    );
    if (end ?? false) await ref.read(drillControllerProvider.notifier).end();
  }

  void _close() {
    ref.read(drillControllerProvider.notifier).clear();
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(Routes.practice);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final drill = ref.watch(drillControllerProvider);
    final open = drill != null && !drill.finished;
    return PopScope(
      canPop: !open,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          ref.read(drillControllerProvider.notifier).clear();
        } else {
          _leave();
        }
      },
      child: Scaffold(
        appBar: AppTopBar(
          title: null, // the title is in the page: an app bar title is cut at text scale 2.0 (D-037)
          leading: open
              ? IconButton(icon: const Icon(Icons.close), tooltip: l10n.drillEnd, onPressed: _leave)
              : BackButton(onPressed: _close),
        ),
        body: SafeArea(
          child: switch (drill) {
            null => _Gone(onBack: _close),
            DrillState(finished: true) => _Summary(drill: drill, onBack: _close),
            _ => _Question(
              key: ValueKey(drill.index), // a new question starts at the top
              drill: drill,
              saveFailed: _saveFailed,
              onAnswer: _answer,
              onNext: () => ref.read(drillControllerProvider.notifier).next(),
            ),
          },
        ),
      ),
    );
  }
}

class _Question extends ConsumerWidget {
  const _Question({
    required this.drill,
    required this.saveFailed,
    required this.onAnswer,
    required this.onNext,
    super.key,
  });

  final DrillState drill;
  final bool saveFailed;
  final void Function(String? choice) onAnswer;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final names = ref.watch(subjectNamesProvider).value;
    final q = drill.current;
    final done = drill.currentDone;
    final choice = drill.answers[drill.index];
    final outcome = drill.outcomes[drill.index];
    final letters = optionLetters(context, q.paper.language);
    final stem = _field(q.question.json['stem']);
    final rawExplanation = q.question.json['explanation'];
    final explanation = _field(rawExplanation);
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        Semantics(
          header: true,
          child: Text(
            l10n.drillProgress(
              localDigits('${drill.index + 1}', language),
              localDigits('${drill.questions.length}', language),
            ),
            style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        // The heading says where the drill is; the bar only pictures it.
        ExcludeSemantics(child: _Progress(value: (drill.index + (done ? 1 : 0)) / drill.questions.length)),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SubjectPill(subjectName(names, q.question.subject, language)),
            if (done) _OutcomeLine(outcome: outcome),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          l10n.drillFrom(q.paper.sourceIn(language)),
          style: theme.textTheme.bodySmall?.copyWith(color: brand.muted),
        ),
        const SizedBox(height: AppSpacing.md),
        // Normal weight, as in the exam and the review: bold would make the maths bold.
        if (stem != null) RichQuestion(stem, style: theme.textTheme.bodyLarge?.copyWith(height: 1.5)),
        if (q.question.json['svg'] != null) ...[
          const SizedBox(height: AppSpacing.sm),
          Notice(message: l10n.figureNotShown), // as the exam and the review: never a figure question without saying so
        ],
        const SizedBox(height: AppSpacing.md),
        for (final (i, c) in q.question.options.indexed) // A-D, or A-E on a five-option question (F105)
          _Option(
            question: q.question,
            choice: c,
            letter: letters[i],
            done: done,
            mine: choice == c,
            outcome: outcome,
            onTap: () => onAnswer(c),
          ),
        if (saveFailed) ...[
          const SizedBox(height: AppSpacing.sm),
          Notice(message: l10n.drillSaveFailed, isError: true),
        ],
        const SizedBox(height: AppSpacing.md),
        if (!done)
          PillButton(label: l10n.drillSkip, tone: PillTone.secondary, onPressed: () => onAnswer(null))
        else ...[
          ExplanationBox(
            child: explanation != null
                ? RichQuestion(explanation, style: theme.textTheme.bodyMedium?.copyWith(height: 1.6))
                : Text(
                    rawExplanation == null ? l10n.reviewNoExplanation : l10n.reviewExplanationUnreadable,
                    style: theme.textTheme.bodyMedium?.copyWith(color: brand.muted),
                  ),
          ),
          const SizedBox(height: AppSpacing.lg),
          PillButton(label: drill.last ? l10n.drillSeeSummary : l10n.drillNext, onPressed: onNext),
        ],
      ],
    );
  }
}

RichField? _field(Object? raw) {
  if (raw == null) return null;
  try {
    return RichField.fromJson(raw);
  } on FormatException {
    return null; // ExamPaper.parse already refused a paper whose stem or options aren't rich fields
  }
}

/// Right / wrong / skipped in colour, icon and words (Rule E5).
class _OutcomeLine extends StatelessWidget {
  const _OutcomeLine({required this.outcome});

  final Outcome? outcome;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final (icon, tone, text) = switch (outcome) {
      Outcome.right => (Icons.check_circle, ChipTone.success, l10n.reviewCorrect),
      Outcome.wrong => (Icons.cancel, ChipTone.danger, l10n.reviewWrong),
      _ => (Icons.remove_circle_outline, ChipTone.neutral, l10n.drillSkipped),
    };
    // Read out as soon as it appears: the student has just tapped an option.
    return Semantics(
      container: true,
      liveRegion: true,
      label: text,
      excludeSemantics: true,
      child: StatusChip(label: text, icon: icon, tone: tone),
    );
  }
}

/// An option: tappable until the question is answered; then marked "Your answer" and "Correct answer" where they
/// apply.
class _Option extends StatelessWidget {
  const _Option({
    required this.question,
    required this.choice,
    required this.letter,
    required this.done,
    required this.mine,
    required this.outcome,
    required this.onTap,
  });

  final ExamQuestion question;
  final String choice;
  final String letter;
  final bool done;
  final bool mine;
  final Outcome? outcome;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final colors = theme.extension<AnswerColors>()!;
    final correct = done && question.isRight(choice);
    final mineColor = outcome == Outcome.right ? colors.correct : colors.wrong;
    final edge = correct ? colors.correct : (done && mine ? mineColor : brand.border);
    final marked = correct || (done && mine);
    final tags = [if (done && mine) l10n.reviewYourAnswer, if (correct) l10n.reviewCorrectAnswer];
    final options = question.json['options'];
    final field = options is Map ? _field(options[choice]) : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Semantics(
        container: true,
        button: !done,
        label: done ? l10n.reviewOptionLabel(letter, [for (final t in tags) ', $t'].join()) : l10n.examOption(letter),
        child: Material(
          color: marked ? Color.alphaBlend(edge.withValues(alpha: 0.08), brand.card) : brand.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
            side: BorderSide(color: edge, width: marked ? 2 : 1),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: done ? null : onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ExcludeSemantics(
                          child: AnswerLetter(letter: letter, color: marked ? edge : null),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: field == null
                              ? const SizedBox.shrink()
                              : RichQuestion(field, style: theme.textTheme.bodyLarge),
                        ),
                      ],
                    ),
                    if (tags.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.sm),
                      ExcludeSemantics(
                        child: Wrap(
                          spacing: AppSpacing.md,
                          runSpacing: AppSpacing.xs,
                          children: [
                            if (done && mine)
                              _Tag(
                                icon: correct ? Icons.person : Icons.close,
                                color: mineColor,
                                text: l10n.reviewYourAnswer,
                              ),
                            if (correct) _Tag(icon: Icons.check, color: colors.correct, text: l10n.reviewCorrectAnswer),
                          ],
                        ),
                      ),
                    ],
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

class _Tag extends StatelessWidget {
  const _Tag({required this.icon, required this.color, required this.text});

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, color: color, size: MediaQuery.textScalerOf(context).scale(18)),
      const SizedBox(width: AppSpacing.xs),
      Flexible(
        child: Text(text, style: Theme.of(context).textTheme.labelLarge?.copyWith(color: color)),
      ),
    ],
  );
}

/// The end of a drill: how it went, then practise again or go back.
class _Summary extends ConsumerWidget {
  const _Summary({required this.drill, required this.onBack});

  final DrillState drill;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final colors = Theme.of(context).extension<AnswerColors>()!;
    final language = Localizations.localeOf(context).languageCode;
    final names = ref.watch(subjectNamesProvider).value;
    String n(int v) => localDigits('$v', language);
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        GradientHero(
          // Built inside the hero, so the words take its white text theme.
          child: Builder(
            builder: (context) {
              final onHero = Theme.of(context).textTheme;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      l10n.drillSummaryTitle,
                      style: onHero.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(switch ((drill.subject, drill.paper)) {
                    (final subject?, _) => subjectName(names, subject, language),
                    (null, final paper?) => paperName(context, paper),
                    (null, null) when drill.quick => l10n.practiceQuickTitle,
                    (null, null) => l10n.mistakesTitle,
                  }, style: onHero.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    l10n.drillSummaryDone(n(drill.answers.length), n(drill.questions.length)),
                    style: onHero.bodyMedium,
                  ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        _Count(icon: Icons.check_circle, color: colors.correct, text: l10n.drillSummaryRight(n(drill.right))),
        _Count(icon: Icons.cancel, color: colors.wrong, text: l10n.drillSummaryWrong(n(drill.wrong))),
        _Count(
          icon: Icons.remove_circle_outline,
          color: colors.blank,
          text: l10n.drillSummarySkipped(n(drill.skipped)),
        ),
        const SizedBox(height: AppSpacing.lg),
        // One paper practised from its details (F093) goes back to that paper.
        PillButton(label: drill.paper == null ? l10n.drillBackToPractice : l10n.drillBackToPaper, onPressed: onBack),
      ],
    );
  }
}

class _Count extends StatelessWidget {
  const _Count({required this.icon, required this.color, required this.text});

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: Semantics(
      container: true,
      label: text,
      excludeSemantics: true,
      child: AppCard(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          children: [
            Icon(icon, color: color, size: MediaQuery.textScalerOf(context).scale(24)),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text(text, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The share of the drill done, as a thin gradient bar.
class _Progress extends StatelessWidget {
  const _Progress({required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    return ClipRRect(
      key: const ValueKey('drill-progress'),
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: SizedBox(
        height: 6,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: brand.border),
            TweenAnimationBuilder<double>(
              tween: Tween(end: value.clamp(0, 1)),
              duration: AppMotion.of(context, AppDurations.medium),
              curve: AppCurves.standard,
              builder: (context, v, _) => FractionallySizedBox(
                alignment: AlignmentDirectional.centerStart,
                widthFactor: v,
                child: DecoratedBox(decoration: BoxDecoration(gradient: brand.accentGradient)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The drill is gone (signed out, or the app was reopened here): nothing to show.
class _Gone extends StatelessWidget {
  const _Gone({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.drillGone, textAlign: TextAlign.center),
            const SizedBox(height: AppSpacing.md),
            PillButton(label: l10n.drillBackToPractice, onPressed: onBack),
          ],
        ),
      ),
    );
  }
}
