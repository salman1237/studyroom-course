import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/motion.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/content/rich_field.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/rich_question.dart';
import '../data/exam_controller.dart';
import '../data/exam_screens_data.dart';
import '../domain/exam_paper.dart';
import 'exam_text.dart';

/// The running exam (FR-4.2, FR-4.6): one question at a time with its subject, the time left and the answered count;
/// options with the Bangla or English letters of the paper's language (tap to choose, tap again to clear); flag; Previous/Next; the answer
/// sheet (FR-4.3); Submit with the count of blank questions. Every tap is saved by the exam controller before it
/// shows. Back asks before leaving; the timer keeps running. When the exam is handed in (Submit or time up) the
/// screen returns to Course home and says so.
class ExamScreen extends ConsumerStatefulWidget {
  const ExamScreen({required this.attemptId, super.key});

  final String attemptId;

  @override
  ConsumerState<ExamScreen> createState() => _ExamScreenState();
}

class _ExamScreenState extends ConsumerState<ExamScreen> {
  int _index = 0;
  bool _left = false;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Back from the background: read the clock now (time may be up), not at the next tick.
    _lifecycle = AppLifecycleListener(
      onResume: () => unawaited(ref.read(examControllerProvider.notifier).tick().catchError((_) {})),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  ExamState? _mine(AsyncValue<ExamState?> exam) {
    final s = exam.value;
    return s != null && s.attemptId == widget.attemptId ? s : null;
  }

  /// Handed in (Submit, or the timer, also with the answer sheet or a dialog open): its result, at once (FR-5.1). It
  /// replaces the exam, so back goes home, never into a finished exam.
  void _handedIn(ExamState s) {
    if (_left) return;
    _left = true;
    context.go(Routes.result(s.attemptId));
  }

  Future<void> _leave() async {
    final l10n = context.l10n;
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true, // large text: the buttons stay reachable
        title: Text(l10n.examLeaveTitle),
        content: Text(l10n.examLeaveBody),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(l10n.examStay)),
          TextButton(onPressed: () => Navigator.of(context).pop(true), child: Text(l10n.examLeave)),
        ],
      ),
    );
    if (leave == true && mounted && !_left) {
      _left = true;
      context.go(Routes.home);
    }
  }

  Future<void> _change(Future<bool> Function() save) async {
    try {
      await save();
    } on Object {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(context.l10n.examSaveFailed)));
    }
  }

  Future<void> _submit(ExamState s) async {
    final l10n = context.l10n;
    final blank = s.paper.questions.where((q) => !s.answers.containsKey(q.id)).length;
    final submit = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true, // large text: the buttons stay reachable
        title: Text(l10n.examSubmitTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(blank > 0 ? l10n.examSubmitBlank(blank) : l10n.examSubmitAllAnswered),
            const SizedBox(height: AppSpacing.sm),
            Text(l10n.examSubmitNote),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(l10n.examKeepAnswering)),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: Text(l10n.examSubmit)),
        ],
      ),
    );
    if (submit != true || !mounted) return;
    try {
      await ref.read(examControllerProvider.notifier).submit(); // the listener leaves once it is handed in
    } on Object {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.examSubmitFailed)));
    }
  }

  Future<void> _openSheet() async {
    final picked = await context.push<int>(Routes.answerSheet(widget.attemptId));
    if (picked != null && mounted) setState(() => _index = picked);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    ref.listen(examControllerProvider, (previous, next) {
      final before = _mine(previous ?? const AsyncLoading());
      final after = _mine(next);
      if (before != null && !before.submitted && after != null && after.submitted) _handedIn(after);
    });
    final exam = ref.watch(examControllerProvider);
    final s = _mine(exam);
    if (s != null && !s.submitted) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) unawaited(_leave());
        },
        child: _Running(
          exam: s,
          index: _index.clamp(0, s.paper.questions.length - 1),
          onIndex: (i) => setState(() => _index = i),
          onChoose: (q, choice) => _change(() => ref.read(examControllerProvider.notifier).choose(q, choice)),
          onFlag: (q) => _change(() => ref.read(examControllerProvider.notifier).toggleFlag(q)),
          onLeave: _leave,
          onSheet: _openSheet,
          onSubmit: () => _submit(s),
        ),
      );
    }
    return Scaffold(
      appBar: AppTopBar(title: l10n.examTitle),
      body: SafeArea(
        child: switch (exam) {
          AsyncLoading() when exam.value == null => Center(
            child: Semantics(label: l10n.examLoading, child: const CircularProgressIndicator()),
          ),
          _ => Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Notice(message: exam.hasError ? l10n.examOpenFailed : l10n.examNotRunning, isError: exam.hasError),
                const SizedBox(height: AppSpacing.md),
                if (exam.hasError)
                  PillButton(label: l10n.tryAgain, onPressed: () => ref.invalidate(examControllerProvider)),
                TextButton(onPressed: () => context.go(Routes.home), child: Text(l10n.examBackHome)),
              ],
            ),
          ),
        },
      ),
    );
  }
}

class _Running extends ConsumerWidget {
  const _Running({
    required this.exam,
    required this.index,
    required this.onIndex,
    required this.onChoose,
    required this.onFlag,
    required this.onLeave,
    required this.onSheet,
    required this.onSubmit,
  });

  final ExamState exam;
  final int index;
  final ValueChanged<int> onIndex;
  final void Function(String questionId, String choice) onChoose;
  final ValueChanged<String> onFlag;
  final VoidCallback onLeave;
  final VoidCallback onSheet;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final paper = exam.paper;
    final q = paper.questions[index];
    final total = paper.questions.length;
    final names = ref.watch(subjectNamesProvider).value;
    final time = timeLeftText(exam.remaining, language);
    final low = exam.remaining <= const Duration(minutes: 5);
    final letters = optionLetters(context, paper.language);
    final flagged = exam.flags.contains(q.id);
    // The paper's own numbers (they can skip one, e.g. a question dropped by the university), out of its last one.
    final lastNum = paper.questions.map((x) => x.num).reduce((a, b) => a > b ? a : b);
    final answers = theme.extension<AnswerColors>() ?? AnswerColors.light;
    final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.5;
    final flagButton = Semantics(
      toggled: flagged,
      child: flagged
          ? FilledButton.tonalIcon(
              onPressed: () => onFlag(q.id),
              style: FilledButton.styleFrom(
                shape: const StadiumBorder(),
                backgroundColor: Color.alphaBlend(answers.held.withValues(alpha: 0.14), brand.card),
                foregroundColor: answers.held,
              ),
              icon: const Icon(Icons.flag_rounded),
              label: Text(l10n.examFlagged),
            )
          : OutlinedButton.icon(
              onPressed: () => onFlag(q.id),
              style: OutlinedButton.styleFrom(shape: const StadiumBorder()),
              icon: const Icon(Icons.outlined_flag_rounded),
              label: Text(l10n.examFlag),
            ),
    );
    return Scaffold(
      appBar: AppTopBar(
        title: l10n.examTitle,
        leading: IconButton(icon: const Icon(Icons.close), tooltip: l10n.examLeave, onPressed: onLeave),
        actions: [
          IconButton(icon: const Icon(Icons.grid_view_rounded), tooltip: l10n.examAnswerSheet, onPressed: onSheet),
        ],
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // The timer has a row of its own, never squeezed next to the app bar's buttons (code review: it shrank to
            // a few pixels at large text and in demo mode). It wraps instead of shrinking. Only this band (timer,
            // Submit, the answered bar) and the Previous/Next row stay fixed; the question's number, count, subject and
            // flag scroll with it, so large text leaves room to read it.
            DecoratedBox(
              key: const Key('exam-header'),
              decoration: BoxDecoration(
                color: brand.card,
                border: Border(bottom: BorderSide(color: brand.border)),
              ),
              child: Padding(
                // Tighter at large text, where every row of the question counts.
                padding: EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: largeText ? AppSpacing.xs : AppSpacing.sm,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: AppSpacing.md,
                      runSpacing: AppSpacing.xs,
                      children: [
                        _TimerPill(
                          time: time,
                          label: l10n.examTimeLeftLabel(time),
                          remaining: exam.remaining,
                          low: low,
                        ),
                        FilledButton.tonal(
                          key: const ValueKey('exam-submit'),
                          onPressed: onSubmit,
                          style: FilledButton.styleFrom(
                            shape: const StadiumBorder(),
                            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                          ),
                          child: Text(l10n.examSubmit),
                        ),
                      ],
                    ),
                    // How much is answered (the words are under the question); decoration only, so left out at
                    // large text to leave the question its room.
                    if (!largeText) ...[
                      const SizedBox(height: AppSpacing.sm),
                      ExcludeSemantics(child: _ProgressBar(fraction: total == 0 ? 0 : exam.answeredCount / total)),
                    ],
                  ],
                ),
              ),
            ),
            Expanded(
              child: ListView(
                key: ValueKey('question-${q.id}'), // a new question starts at its top
                padding: const EdgeInsets.all(AppSpacing.lg),
                children: [
                  // At large text the number and the subject share a line and the flag goes under the options, so the
                  // question opens in view (code review: in Bangla at 2.0 the stem opened below the fold).
                  Wrap(
                    spacing: AppSpacing.md,
                    runSpacing: AppSpacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          l10n.examQuestionOf(q.num, lastNum),
                          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                      if (largeText) _SubjectChip(subjectName(names, q.subject, language)),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    l10n.examAnswered(exam.answeredCount, total),
                    style: theme.textTheme.bodyMedium?.copyWith(color: brand.muted),
                  ),
                  if (!largeText) ...[
                    const SizedBox(height: AppSpacing.md),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: AppSpacing.md,
                      runSpacing: AppSpacing.sm,
                      children: [_SubjectChip(subjectName(names, q.subject, language)), flagButton],
                    ),
                  ],
                  SizedBox(height: largeText ? AppSpacing.sm : AppSpacing.lg),
                  _Field(q, 'stem', style: theme.textTheme.bodyLarge?.copyWith(height: 1.6)),
                  // The question-level `svg` field isn't drawn yet (never set in the demo sets): say a figure is missing.
                  if (q.json['svg'] != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Notice(message: l10n.figureNotShown),
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  for (final (i, choice) in choices.indexed)
                    _OptionTile(
                      question: q,
                      choice: choice,
                      letter: letters[i],
                      chosen: exam.answers[q.id] == choice,
                      onTap: () => onChoose(q.id, choice),
                    ),
                  if (largeText) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Align(alignment: AlignmentDirectional.centerStart, child: flagButton),
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  // Where the paper comes from, as the bundle words it (FR-3.4, Rule A4).
                  Text(paper.sourceIn(language), style: theme.textTheme.bodySmall?.copyWith(color: brand.muted)),
                ],
              ),
            ),
            DecoratedBox(
              key: const Key('exam-footer'),
              decoration: BoxDecoration(
                color: brand.card,
                border: Border(top: BorderSide(color: brand.border)),
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: largeText ? AppSpacing.xs : AppSpacing.sm,
                ),
                child: Row(
                  children: [
                    // At large text "Previous" can't share the row without wrapping onto lines of its own: it is a
                    // round arrow then, with its name for TalkBack and as a tooltip, and Next keeps its words.
                    if (largeText)
                      IconButton.outlined(
                        key: const ValueKey('exam-previous'),
                        tooltip: l10n.examPrevious,
                        iconSize: 28,
                        constraints: const BoxConstraints.tightFor(
                          width: AppSizes.buttonHeight,
                          height: AppSizes.buttonHeight,
                        ),
                        onPressed: index > 0 ? () => onIndex(index - 1) : null,
                        icon: const Icon(Icons.chevron_left_rounded),
                      )
                    else
                      Expanded(
                        child: PillButton(
                          key: const ValueKey('exam-previous'),
                          label: l10n.examPrevious,
                          tone: PillTone.secondary,
                          icon: Icons.chevron_left_rounded,
                          onPressed: index > 0 ? () => onIndex(index - 1) : null,
                        ),
                      ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: index < total - 1
                          ? PillButton(label: l10n.examNext, onPressed: () => onIndex(index + 1))
                          : PillButton(label: l10n.examSubmit, onPressed: onSubmit),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The time left in a pill: brand-tinted, red in the last 5 minutes (with its icon and words, never colour alone).
/// In the last 5 minutes it pulses once as it turns red and once at each whole minute after that: never endlessly,
/// and not at all under Reduce Motion.
class _TimerPill extends StatefulWidget {
  const _TimerPill({required this.time, required this.label, required this.remaining, required this.low});

  final String time;
  final String label;
  final Duration remaining;
  final bool low;

  @override
  State<_TimerPill> createState() => _TimerPillState();
}

class _TimerPillState extends State<_TimerPill> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(vsync: this, duration: AppDurations.fill);

  @override
  void didUpdateWidget(_TimerPill old) {
    super.didUpdateWidget(old);
    // Whole minutes as the clock reads them: 05:00 and 04:59 are both in the fifth minute, 04:00 starts the fourth.
    // So the pulse comes once as it turns red at 05:00, then at 04:00, 03:00 ..., never twice in a row.
    int minuteOf(Duration d) => (d.inSeconds + 59) ~/ 60;
    final turnedLow = widget.low && !old.low;
    final newMinute = widget.low && minuteOf(widget.remaining) != minuteOf(old.remaining);
    if ((turnedLow || newMinute) && !AppMotion.reduced(context)) _pulse.forward(from: 0);
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final color = widget.low ? theme.colorScheme.error : theme.colorScheme.primary;
    return Semantics(
      key: const ValueKey('exam-timer'),
      label: widget.label,
      excludeSemantics: true,
      child: AnimatedBuilder(
        animation: _pulse,
        // Up to 1.08 and back: a sine over the pulse's run.
        builder: (context, child) =>
            Transform.scale(scale: 1 + 0.08 * (_pulse.isAnimating ? _sinPulse(_pulse.value) : 0), child: child),
        child: AnimatedContainer(
          duration: AppMotion.of(context, AppDurations.medium),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs + 2),
          decoration: BoxDecoration(
            color: Color.alphaBlend(color.withValues(alpha: 0.10), brand.card),
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(color: color.withValues(alpha: 0.35)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(widget.low ? Icons.timer_rounded : Icons.timer_outlined, color: color),
              const SizedBox(width: AppSpacing.xs),
              Text(
                widget.time,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static double _sinPulse(double t) => t < 0.5 ? t * 2 : (1 - t) * 2;
}

/// The answered share of the paper as a thin gradient bar.
class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.fraction});

  final double fraction;

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: SizedBox(
        height: 6,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: brand.border),
            FractionallySizedBox(
              alignment: AlignmentDirectional.centerStart,
              widthFactor: fraction.clamp(0, 1),
              child: DecoratedBox(
                key: const Key('exam-progress'),
                decoration: BoxDecoration(gradient: brand.accentGradient),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SubjectChip extends StatelessWidget {
  const _SubjectChip(this.name);

  final String name;

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Color.alphaBlend(brand.muted.withValues(alpha: 0.10), brand.card),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs + 2),
        child: Text(
          name,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(color: brand.muted, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

/// A rich field of the question (`stem`, or an option's), read as the bundle stores it. ExamPaper.parse refuses a
/// paper whose stem or options aren't such fields, so the fallback (nothing) is never reached for a running exam.
class _Field extends StatelessWidget {
  const _Field(this.question, this.name, {this.choice, this.style});

  final ExamQuestion question;
  final String name;
  final String? choice;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final Object? raw = choice == null
        ? question.json[name]
        : (question.json['options'] as Map<String, Object?>?)?[choice];
    final RichField field;
    try {
      field = RichField.fromJson(raw);
    } on FormatException {
      return const SizedBox.shrink();
    }
    return RichQuestion(field, style: style);
  }
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({
    required this.question,
    required this.choice,
    required this.letter,
    required this.chosen,
    required this.onTap,
  });

  final ExamQuestion question;
  final String choice;
  final String letter;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final brand = BrandColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md - 2),
      child: Semantics(
        container: true,
        button: true,
        selected: chosen,
        label: chosen ? l10n.examOptionChosen(letter) : l10n.examOption(letter),
        child: AnimatedContainer(
          duration: AppMotion.of(context, AppDurations.tap),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.card - 4),
            boxShadow: chosen ? brand.glow : brand.cardShadow,
          ),
          child: Material(
            color: chosen ? Color.alphaBlend(scheme.primary.withValues(alpha: 0.08), brand.card) : brand.card,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.card - 4),
              side: BorderSide(color: chosen ? scheme.primary : brand.border, width: chosen ? 2 : 1),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: AppSizes.minTapTarget),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.md + 2),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ExcludeSemantics(
                        child: _Bubble(letter: letter, chosen: chosen),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: AppSpacing.xs),
                          child: _Field(question, 'options', choice: choice, style: theme.textTheme.bodyLarge),
                        ),
                      ),
                      if (chosen) ...[
                        const SizedBox(width: AppSpacing.sm),
                        ExcludeSemantics(child: Icon(Icons.check_circle_rounded, color: scheme.primary)),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The option's letter: an outlined circle, or the brand gradient with a white letter once chosen. It pops in once,
/// at the moment it is chosen: not when an answered question is shown again (not under Reduce Motion either).
class _Bubble extends StatefulWidget {
  const _Bubble({required this.letter, required this.chosen});

  final String letter;
  final bool chosen;

  static const double size = 36;

  @override
  State<_Bubble> createState() => _BubbleState();
}

class _BubbleState extends State<_Bubble> with SingleTickerProviderStateMixin {
  // At rest: full size. A pop runs it from the start.
  late final AnimationController _pop = AnimationController(vsync: this, duration: AppDurations.navSpring, value: 1);

  @override
  void didUpdateWidget(_Bubble old) {
    super.didUpdateWidget(old);
    if (widget.chosen && !old.chosen && !AppMotion.reduced(context)) _pop.forward(from: 0);
  }

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final chosen = widget.chosen;
    // Grows with the student's text size, so the printed letter keeps the size they asked for.
    final grow = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0);
    final circle = Container(
      width: _Bubble.size * grow,
      height: _Bubble.size * grow,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: chosen ? brand.heroGradient : null,
        color: chosen ? null : brand.card,
        border: chosen ? null : Border.all(color: brand.border, width: 1.5),
      ),
      child: Text(
        widget.letter,
        textScaler: TextScaler.linear(grow), // as the circle grows; TalkBack reads the option's own label
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w800,
          color: chosen ? Colors.white : brand.muted,
        ),
      ),
    );
    return AnimatedBuilder(
      animation: _pop,
      builder: (context, child) => Transform.scale(
        key: chosen ? const ValueKey('bubble-pop') : null,
        scale: 0.86 + 0.14 * AppCurves.spring.transform(_pop.value),
        child: child,
      ),
      child: circle,
    );
  }
}
