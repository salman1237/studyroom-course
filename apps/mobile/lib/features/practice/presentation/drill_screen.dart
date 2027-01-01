import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/icons.dart';
import '../../../app/theme/sheet.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/auth/session.dart';
import '../../../core/bubbles/bubble_field.dart';
import '../../../core/bubbles/bubble_glyphs.dart';
import '../../../core/content/rich_field.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/subjects/subject_look.dart';
import '../../../core/widgets/answer_parts.dart';
import '../../../core/widgets/ask_sheet.dart';
import '../../../core/widgets/bubble_message.dart';
import '../../../core/widgets/demo_badge.dart';
import '../../../core/widgets/figure_row.dart';
import '../../../core/widgets/foot_bar.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/rich_question.dart';
import '../../../core/widgets/round_icon_button.dart';
import '../../../core/widgets/sheet_hero.dart';
import '../../../core/widgets/sheet_page.dart';
import '../../../core/widgets/step_bubbles.dart';
import '../../../domain/grading.dart' show Outcome;
import '../../exam/data/exam_screens_data.dart';
import '../../exam/domain/exam_paper.dart';
import '../../exam/presentation/exam_text.dart';
import '../../papers/presentation/paper_text.dart';
import '../data/drill_controller.dart';
import '../data/practice_data.dart';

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
  bool _startingMore = false;

  /// The route has been popped; the screen stays mounted while it slides out.
  bool _left = false;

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
    final end = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (context) => AskSheet(
        title: l10n.drillEndTitle,
        body: l10n.drillEndBody,
        buttons: [
          PillButton(label: l10n.drillKeepGoing, onPressed: () => Navigator.of(context).pop(false)),
          PillButton(label: l10n.drillEnd, tone: PillTone.secondary, onPressed: () => Navigator.of(context).pop(true)),
        ],
      ),
    );
    if (end ?? false) await ref.read(drillControllerProvider.notifier).end();
  }

  /// Another drill in the same subject, or another quick quiz, from the papers on this phone now; back to Practice if
  /// it can't be started. This screen can't be left meanwhile: a drill opening after it has gone would be open with
  /// no screen, and Practice starts nothing while a drill is open.
  Future<void> _more(DrillState drill) async {
    if (_startingMore) return;
    setState(() => _startingMore = true);
    var started = false;
    final controller = ref.read(drillControllerProvider.notifier);
    try {
      final setup = await ref.read(practiceSetupProvider.future);
      if (!mounted) return;
      if (setup.courseId == drill.courseId) {
        await controller.start(
          courseId: drill.courseId,
          subject: drill.subject,
          count: drill.count,
          papers: setup.papers,
          texts: setup.texts,
        );
        started = true;
      }
    } on Object {
      started = false;
    }
    if (!mounted || _left) {
      // Left by the system's back in the same breath: the drill that opened has no screen, so it ends at once.
      if (started) await controller.end();
      controller.clear();
      return;
    }
    setState(() => _startingMore = false);
    if (!started) _close();
  }

  void _close() {
    if (_startingMore) return; // tapped in the same breath as Once more
    ref.read(drillControllerProvider.notifier).clear();
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(Routes.practice);
    }
  }

  @override
  Widget build(BuildContext context) {
    final drill = ref.watch(drillControllerProvider);
    final open = drill != null && !drill.finished;
    return PopScope(
      canPop: !open && !_startingMore,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          _left = true;
          ref.read(drillControllerProvider.notifier).clear();
        } else if (!_startingMore) {
          _leave();
        }
      },
      child: Scaffold(
        body: switch (drill) {
          null => SafeArea(child: _Gone(onBack: _close)),
          DrillState(finished: true) => _Summary(
            drill: drill,
            starting: _startingMore,
            onMore: () => _more(drill),
            onBack: _close,
          ),
          _ => _Question(
            key: ValueKey(drill.index), // a new question starts at the top
            drill: drill,
            saveFailed: _saveFailed,
            onAnswer: _answer,
            onNext: () => ref.read(drillControllerProvider.notifier).next(),
            onLeave: _leave,
          ),
        },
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
    required this.onLeave,
    super.key,
  });

  final DrillState drill;
  final bool saveFailed;
  final void Function(String? choice) onAnswer;
  final VoidCallback onNext;
  final VoidCallback onLeave;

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
    final colors = AnswerColors.of(context);
    final guest = ref.watch(sessionProvider).value is GuestSession;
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
                          key: const ValueKey('drill-progress'),
                          current: drill.index,
                          colors: [
                            for (var i = 0; i < drill.questions.length; i++)
                              if (!drill.answers.containsKey(i))
                                null
                              else
                                switch (drill.outcomes[i]) {
                                  Outcome.right => colors.correctFill,
                                  Outcome.wrong => colors.wrongFill,
                                  _ => brand.muted, // skipped
                                },
                          ],
                        ),
                      ),
                      if (guest) ...[const SizedBox(width: AppSpacing.sm), const DemoBadge()], // FR-1.2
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
                            subjectName(names, q.question.subject, language),
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: SubjectLook.of(q.question.subject).colors(context).text,
                            ),
                          ),
                          Semantics(
                            header: true,
                            child: Text(
                              l10n.drillProgress(
                                localDigits('${drill.index + 1}', language),
                                localDigits('${drill.questions.length}', language),
                              ),
                              style: theme.textTheme.bodyMedium?.copyWith(color: brand.muted),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      // Normal weight, as in the exam and the review: bold would make the maths bold.
                      if (stem != null)
                        RichQuestion(stem, style: theme.textTheme.bodyLarge?.copyWith(fontSize: 19, height: 1.5)),
                      if (q.question.json['svg'] != null) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Notice(message: l10n.figureNotShown), // never a figure question without saying so
                      ],
                      const SizedBox(height: 20),
                      for (final (i, c) in q.question.options.indexed) // A-D, or A-E on a five-option question (F105)
                        AnswerOption(
                          key: ValueKey('drill-option-$c'),
                          letter: letters[i],
                          mine: done && choice == c,
                          correct: done && q.question.isRight(c),
                          onTap: done ? null : () => onAnswer(c),
                          child: switch (_option(q.question, c)) {
                            final field? => RichQuestion(
                              field,
                              style: theme.textTheme.bodyLarge?.copyWith(fontSize: 17.5, height: 1.45),
                            ),
                            null => const SizedBox.shrink(),
                          },
                        ),
                      if (saveFailed) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Notice(message: l10n.drillSaveFailed, isError: true),
                      ],
                      if (done) ...[
                        const SizedBox(height: AppSpacing.xs),
                        ExplanationBox(
                          subject: q.question.subject,
                          child: explanation != null
                              ? RichQuestion(explanation, style: theme.textTheme.bodyMedium?.copyWith(height: 1.6))
                              : Text(
                                  rawExplanation == null ? l10n.reviewNoExplanation : l10n.reviewExplanationUnreadable,
                                  style: theme.textTheme.bodyMedium?.copyWith(color: brand.muted),
                                ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        l10n.drillFrom(q.paper.sourceIn(language)),
                        style: theme.textTheme.bodySmall?.copyWith(color: brand.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (done)
          _Answered(
            outcome: outcome,
            letters: [
              for (final (i, c) in q.question.options.indexed)
                if (q.question.isRight(c)) letters[i],
            ],
            last: drill.last,
            onNext: onNext,
          )
        else
          FootBar(
            children: [PillButton(label: l10n.drillSkip, tone: PillTone.secondary, onPressed: () => onAnswer(null))],
          ),
      ],
    );
  }
}

RichField? _option(ExamQuestion question, String choice) {
  final options = question.json['options'];
  return options is Map ? _field(options[choice]) : null;
}

RichField? _field(Object? raw) {
  if (raw == null) return null;
  try {
    return RichField.fromJson(raw);
  } on FormatException {
    return null; // ExamPaper.parse already refused a paper whose stem or options aren't rich fields
  }
}

/// The foot after an answer: right on green, wrong on red with the right letter, skipped on the quiet ground; and the
/// way on. Read out as soon as it appears: the student has just tapped an option.
class _Answered extends StatelessWidget {
  const _Answered({required this.outcome, required this.letters, required this.last, required this.onNext});

  final Outcome? outcome;

  /// The right option's letter, or letters.
  final List<String> letters;
  final bool last;
  final VoidCallback onNext;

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
      label: word == null ? l10n.reviewCorrect : '$word. $words',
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
                if (word != null) Text(word, style: text.labelLarge?.copyWith(color: ink, height: 1.1)),
                Text(words, style: text.headlineSmall?.copyWith(color: ink)),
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

/// The end of a drill: the right answers in bubbles on the sheet, a bubble for each question, and another of the same
/// kind or back.
class _Summary extends ConsumerWidget {
  const _Summary({required this.drill, required this.starting, required this.onMore, required this.onBack});

  final DrillState drill;

  /// Another drill is being drawn: nothing else can be tapped meanwhile.
  final bool starting;
  final VoidCallback onMore;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final colors = AnswerColors.of(context);
    final sheet = SheetColors.read(context);
    final language = Localizations.localeOf(context).languageCode;
    final names = ref.watch(subjectNamesProvider).value;
    final guest = ref.watch(sessionProvider).value is GuestSession;
    String n(int v) => localDigits('$v', language);
    final done = drill.answers.length;
    final again = drill.paper == null && (drill.subject != null || drill.quick);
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
                                  tooltip: drill.paper == null ? l10n.drillBackToPractice : l10n.drillBackToPaper,
                                  ground: Colors.transparent,
                                  onPressed: starting ? null : onBack,
                                ),
                                const SizedBox(width: AppSpacing.xs),
                                Expanded(
                                  child: Semantics(
                                    header: true,
                                    child: Text(l10n.drillSummaryTitle, style: onHero.titleLarge),
                                  ),
                                ),
                                if (guest) const DemoBadge(), // FR-1.2
                              ],
                            ),
                          ),
                          BubbleField(
                            writeBubbles(n(drill.right), width: 20),
                            margin: 1,
                            marks: true,
                            animate: true,
                            semanticLabel: l10n.drillSummaryRight(n(drill.right)),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 10, 20, 26),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(l10n.drillRightOf(done), style: onHero.displaySmall),
                                const SizedBox(height: 3),
                                if (done > 0)
                                  Text(
                                    drill.right * 10 >= done * 8
                                        ? l10n.drillGreat
                                        : drill.right * 2 >= done
                                        ? l10n.drillGood
                                        : l10n.drillAgainLine,
                                    style: onHero.bodyLarge?.copyWith(fontWeight: FontWeight.w500),
                                  ),
                              ],
                            ),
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
                      Text(switch ((drill.subject, drill.paper)) {
                        (final subject?, _) => subjectName(names, subject, language),
                        (null, final paper?) => paperName(context, paper),
                        (null, null) when drill.quick => l10n.practiceQuickTitle,
                        (null, null) => l10n.mistakesTitle,
                      }, style: text.titleLarge),
                      if (done < drill.questions.length)
                        Text(l10n.drillSummaryDone(n(done), n(drill.questions.length)), style: text.bodyMedium),
                      const SizedBox(height: AppSpacing.lg),
                      FigureRow([
                        Figure(value: n(drill.right), label: l10n.resultRight, color: colors.correct),
                        Figure(value: n(drill.wrong), label: l10n.resultWrong, color: colors.wrong),
                        Figure(value: n(drill.skipped), label: l10n.drillSkipped),
                      ]),
                      const SizedBox(height: AppSpacing.xl),
                      // The same three counts as a picture: which question went how.
                      ExcludeSemantics(
                        child: Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 14,
                          runSpacing: 14,
                          children: [
                            for (var i = 0; i < done; i++)
                              () {
                                final (fill, icon) = switch (drill.outcomes[i]) {
                                  Outcome.right => (colors.correctFill, AppIcons.check),
                                  Outcome.wrong => (colors.wrongFill, AppIcons.close),
                                  _ => (null, AppIcons.blank),
                                };
                                return Container(
                                  width: 52,
                                  height: 52,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: fill,
                                    border: fill == null ? Border.all(color: sheet.ring, width: 1.9) : null,
                                  ),
                                  child: Icon(
                                    icon,
                                    color: fill == null ? BrandColors.of(context).muted : colors.onFill,
                                  ),
                                );
                              }(),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          FootBar(
            children: [
              if (again)
                PillButton(
                  key: const ValueKey('drill-more'),
                  label: l10n.drillMore,
                  tone: PillTone.secondary,
                  loading: starting,
                  onPressed: onMore,
                ),
              // One paper practised from its details (F093) goes back to that paper.
              PillButton(
                key: const ValueKey('drill-back'),
                label: drill.paper == null ? l10n.drillDoneButton : l10n.drillBackToPaper,
                onPressed: starting ? null : onBack,
              ),
            ],
          ),
        ],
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
        child: Column(
          children: [
            const GuestBadge(), // FR-1.2
            BubbleMessage(
              picture: BubblePictures.bolt,
              title: l10n.drillGone,
              action: PillButton(label: l10n.drillBackToPractice, expand: false, onPressed: onBack),
            ),
          ],
        ),
      ),
    );
  }
}
