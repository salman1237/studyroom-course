import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/icons.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/bubbles/bubble_field.dart';
import '../../../core/bubbles/bubble_glyphs.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/subjects/subject_look.dart';
import '../../../core/widgets/answer_parts.dart';
import '../../../core/widgets/ask_sheet.dart';
import '../../../core/widgets/bubble_message.dart';
import '../../../core/widgets/figure_row.dart';
import '../../../core/widgets/foot_bar.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/practice_note.dart';
import '../../../core/widgets/rich_question.dart';
import '../../../core/widgets/round_icon_button.dart';
import '../../../core/widgets/sheet_hero.dart';
import '../../../core/widgets/sheet_page.dart';
import '../../../core/widgets/status_chip.dart';
import '../../../core/widgets/step_bubbles.dart';
import '../../../domain/grading.dart' show Outcome;
import '../../exam/data/exam_screens_data.dart';
import '../../exam/presentation/exam_text.dart';
import '../../practice/presentation/answered_foot.dart';
import '../data/bank_controller.dart';
import '../data/bank_hand_in.dart';
import '../domain/bank.dart';
import 'bank_screen.dart';

/// A practice from the question bank (F112): one question at a time, the answer and the explanation after each, as in a
/// drill; "Answer not verified yet" stands on every question whose answer isn't Campus365's own, before and after it is
/// answered. The end sums up what was done here and says the XP it earned.
class BankRunScreen extends ConsumerStatefulWidget {
  const BankRunScreen({super.key});

  @override
  ConsumerState<BankRunScreen> createState() => _BankRunScreenState();
}

class _BankRunScreenState extends ConsumerState<BankRunScreen> {
  bool _loading = false;
  String? _error;

  Future<void> _leave() async {
    final l10n = context.l10n;
    final end = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      builder: (context) => AskSheet(
        title: l10n.drillEndTitle,
        body: l10n.bankEndBody,
        buttons: [
          PillButton(label: l10n.drillKeepGoing, onPressed: () => Navigator.of(context).pop(false)),
          PillButton(
            key: const Key('bank-end'),
            label: l10n.drillEnd,
            tone: PillTone.secondary,
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
    if (!(end ?? false) || !mounted) return;
    ref.read(bankControllerProvider.notifier).end();
    if (ref.read(bankControllerProvider) == null) _close(); // nothing answered: nothing to sum up
  }

  Future<void> _more() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ref.read(bankControllerProvider.notifier).more();
    } on BankEmpty {
      if (mounted) _error = context.l10n.bankNone;
    } on Object catch (error) {
      if (mounted) _error = bankProblem(context, error);
    }
    if (mounted) setState(() => _loading = false);
  }

  void _close() => context.canPop() ? context.pop() : context.go(Routes.bank);

  @override
  Widget build(BuildContext context) {
    final run = ref.watch(bankControllerProvider);
    final controller = ref.read(bankControllerProvider.notifier);
    return PopScope(
      canPop: run == null || run.finished,
      onPopInvokedWithResult: (didPop, _) => didPop ? controller.clear() : _leave(),
      child: Scaffold(
        body: switch (run) {
          null => SafeArea(
            child: Center(
              child: SingleChildScrollView(
                child: BubbleMessage(
                  picture: BubblePictures.cards,
                  title: context.l10n.drillGone,
                  action: PillButton(label: context.l10n.bankBack, expand: false, onPressed: _close),
                ),
              ),
            ),
          ),
          BankRun(finished: true) => _Summary(
            run: run,
            loading: _loading,
            error: _error,
            onMore: _more,
            onBack: _close,
          ),
          _ => _Question(
            key: ValueKey('${run.seed}-${run.page}-${run.index}'), // a new question starts at the top
            run: run,
            onAnswer: controller.answer,
            onNext: controller.next,
            onLeave: _leave,
          ),
        },
      ),
    );
  }
}

/// Where a question came (F121, the client's "university, year and unit tags"): how many times when it was more than once,
/// then a tag for each test, newest first, three of them until the rest are asked for. Nothing when the bank doesn't say.
class AskedTags extends StatefulWidget {
  const AskedTags({required this.asked, required this.times, super.key});

  final List<BankAsked> asked;
  final int times;

  static const shown = 3;

  @override
  State<AskedTags> createState() => _AskedTagsState();
}

class _AskedTagsState extends State<AskedTags> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    if (widget.asked.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final rest = widget.asked.length - AskedTags.shown;
    final tags = _all || rest <= 0 ? widget.asked : widget.asked.take(AskedTags.shown).toList();
    return Wrap(
      key: const Key('bank-asked'),
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (widget.times >= 2)
          StatusChip(
            key: const Key('bank-came-times'),
            label: l10n.bankCameTimes(widget.times),
            icon: AppIcons.replay,
            tone: ChipTone.brand,
          ),
        for (final (i, a) in tags.indexed)
          Semantics(
            container: true,
            label: [if (i == 0) '${l10n.bankCameIn}:', localDigits('$a', language)].join(' '),
            excludeSemantics: true,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
                child: Text(localDigits(a.tag, language), style: theme.textTheme.labelLarge),
              ),
            ),
          ),
        if (!_all && rest > 0)
          TextButton(
            key: const Key('bank-asked-more'),
            onPressed: () => setState(() => _all = true),
            child: Text(l10n.bankTagsMore(rest)),
          ),
      ],
    );
  }
}

class _Question extends ConsumerWidget {
  const _Question({required this.run, required this.onAnswer, required this.onNext, required this.onLeave, super.key});

  final BankRun run;
  final void Function(String? choice) onAnswer;
  final VoidCallback onNext;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final brand = BrandColors.of(context);
    final colors = AnswerColors.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final q = run.current;
    final done = run.currentDone;
    final choice = run.answers[run.index];
    final letters = optionLetters(context, q.language);
    final options = q.options.entries.toList();
    return Column(
      children: [
        Expanded(
          child: SafeArea(
            bottom: false,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, AppSpacing.xs, 20, AppSpacing.xs),
                  child: Row(
                    children: [
                      RoundIconButton(
                        icon: AppIcons.close,
                        tooltip: l10n.drillEnd,
                        ground: Colors.transparent,
                        onPressed: onLeave,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: StepBubbles(
                          key: const ValueKey('bank-progress'),
                          current: run.index,
                          colors: [
                            for (var i = 0; i < run.questions.length; i++)
                              switch (run.outcome(i)) {
                                null => null,
                                BankOutcome.right => colors.correctFill,
                                BankOutcome.wrong => colors.wrongFill,
                                BankOutcome.skipped => brand.muted,
                              },
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, AppSpacing.md, 20, AppSpacing.xl),
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: AppSpacing.sm,
                        children: [
                          Text(
                            subjectName(ref.watch(subjectNamesProvider).value, q.subject, language),
                            style: text.titleMedium?.copyWith(color: SubjectLook.of(q.subject).colors(context).text),
                          ),
                          Semantics(
                            header: true,
                            child: Text(
                              l10n.drillProgress(
                                localDigits('${run.index + 1}', language),
                                localDigits('${run.questions.length}', language),
                              ),
                              style: text.bodyMedium?.copyWith(color: brand.muted),
                            ),
                          ),
                        ],
                      ),
                      if (q.asked.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.sm),
                        AskedTags(asked: q.asked, times: q.timesAsked),
                      ],
                      if (!q.verified) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: StatusChip(
                            key: const Key('bank-not-verified'),
                            label: l10n.bankNotVerified,
                            icon: AppIcons.info,
                            tone: ChipTone.warning,
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.md),
                      if (q.passage case final passage?) ...[
                        DecoratedBox(
                          key: const Key('bank-passage'),
                          decoration: BoxDecoration(
                            color: brand.card,
                            borderRadius: BorderRadius.circular(AppRadius.card),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Semantics(header: true, child: Text(l10n.bankPassage, style: text.titleSmall)),
                                const SizedBox(height: AppSpacing.xs),
                                RichQuestion(passage, style: text.bodyLarge?.copyWith(height: 1.55)),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                      ],
                      // Normal weight, as in the exam: bold would make the maths bold.
                      RichQuestion(q.stem, style: text.bodyLarge?.copyWith(fontSize: 19, height: 1.5)),
                      const SizedBox(height: 20),
                      for (final (i, MapEntry(key: letter, value: option)) in options.indexed)
                        AnswerOption(
                          key: ValueKey('bank-option-$letter'),
                          letter: letters[i],
                          mine: done && choice == letter,
                          correct: done && q.right.contains(letter),
                          onTap: done ? null : () => onAnswer(letter),
                          child: RichQuestion(option, style: text.bodyLarge?.copyWith(fontSize: 17.5, height: 1.45)),
                        ),
                      if (done) ...[
                        const SizedBox(height: AppSpacing.xs),
                        ExplanationBox(
                          subject: q.subject,
                          child: switch (q.explanation) {
                            final explanation? => RichQuestion(
                              explanation,
                              style: text.bodyMedium?.copyWith(height: 1.6),
                            ),
                            null => Text(
                              l10n.reviewNoExplanation,
                              style: text.bodyMedium?.copyWith(color: brand.muted),
                            ),
                          },
                        ),
                      ],
                      const SizedBox(height: AppSpacing.md),
                      const PracticeNote(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (done)
          AnsweredFoot(
            outcome: switch (run.outcome(run.index)) {
              BankOutcome.right => Outcome.right,
              BankOutcome.wrong => Outcome.wrong,
              _ => null,
            },
            letters: [
              for (final (i, MapEntry(key: letter)) in options.indexed)
                if (q.right.contains(letter)) letters[i],
            ],
            last: run.last,
            onNext: onNext,
            note: q.verified ? null : l10n.bankNotVerified, // beside the answer, wherever the page has scrolled
          )
        else
          FootBar(
            children: [PillButton(label: l10n.drillSkip, tone: PillTone.secondary, onPressed: () => onAnswer(null))],
          ),
      ],
    );
  }
}

/// The end: the right answers in bubbles on the sheet, the counts, how many answers aren't verified yet, and the next
/// questions or back.
class _Summary extends StatelessWidget {
  const _Summary({
    required this.run,
    required this.loading,
    required this.error,
    required this.onMore,
    required this.onBack,
  });

  final BankRun run;
  final bool loading;
  final String? error;
  final VoidCallback onMore;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final colors = AnswerColors.of(context);
    final muted = BrandColors.of(context).muted;
    final language = Localizations.localeOf(context).languageCode;
    String n(int v) => localDigits('$v', language);
    final done = run.answers.length;
    final outcomes = [for (final i in run.answers.keys) run.outcome(i)];
    int count(BankOutcome o) => outcomes.where((x) => x == o).length;
    return SheetPage(
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: AppSpacing.xl),
              children: [
                SheetHero(
                  borderRadius: BorderRadius.zero,
                  padding: EdgeInsets.zero,
                  child: Builder(
                    builder: (context) {
                      final onHero = Theme.of(context).textTheme;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(10, AppSpacing.xs, 18, AppSpacing.xs),
                            child: Row(
                              children: [
                                RoundIconButton(
                                  icon: AppIcons.close,
                                  tooltip: l10n.bankBack,
                                  ground: Colors.transparent,
                                  onPressed: onBack,
                                ),
                                const SizedBox(width: AppSpacing.xs),
                                Expanded(
                                  child: Semantics(
                                    header: true,
                                    child: Text(l10n.drillSummaryTitle, style: onHero.titleLarge),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          BubbleField(
                            writeBubbles(n(run.right), width: 20),
                            margin: 1,
                            marks: true,
                            animate: true,
                            semanticLabel: l10n.drillSummaryRight(n(run.right)),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 10, 20, 26),
                            child: Text(l10n.drillRightOf(done), style: onHero.displaySmall),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      FigureRow([
                        Figure(value: n(run.right), label: l10n.resultRight, color: colors.correct),
                        Figure(value: n(count(BankOutcome.wrong)), label: l10n.resultWrong, color: colors.wrong),
                        Figure(value: n(count(BankOutcome.skipped)), label: l10n.drillSkipped),
                      ]),
                      const _Earned(),
                      const SizedBox(height: AppSpacing.xl),
                      if (run.unverified > 0) ...[
                        Notice(message: l10n.bankSummaryUnverified(run.unverified)),
                        const SizedBox(height: AppSpacing.md),
                      ],
                      Text(l10n.bankPracticeOnly, style: text.bodyMedium?.copyWith(color: muted)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (error case final message?)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, AppSpacing.sm),
              child: Notice(message: message, isError: true),
            ),
          FootBar(
            children: [
              PillButton(
                key: const Key('bank-more'),
                label: l10n.drillMore,
                tone: PillTone.secondary,
                loading: loading,
                onPressed: onMore,
              ),
              PillButton(key: const Key('bank-done'), label: l10n.drillDoneButton, onPressed: onBack),
            ],
          ),
        ],
      ),
    );
  }
}

/// What the practice earned, once course-service has counted it; or that it will be counted later.
class _Earned extends ConsumerWidget {
  const _Earned();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final chip = switch (ref.watch(bankHandInProvider)) {
      (state: HandInState.done, :final xp) when xp > 0 => StatusChip(
        key: const Key('bank-xp'),
        label: l10n.xpEarned(xp),
        icon: AppIcons.xp,
        tone: ChipTone.brand,
      ),
      (state: HandInState.waiting, xp: _) => StatusChip(
        key: const Key('bank-xp-waiting'),
        label: l10n.xpWaiting,
        icon: AppIcons.cloudUpload,
        tone: ChipTone.warning,
      ),
      _ => null,
    };
    if (chip == null) return const SizedBox.shrink();
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.only(top: AppSpacing.lg),
        child: Align(alignment: AlignmentDirectional.centerStart, child: chip),
      ),
    );
  }
}
