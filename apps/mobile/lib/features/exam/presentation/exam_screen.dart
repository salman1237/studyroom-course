import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/motion.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/content/rich_field.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/auth/session.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/demo_badge.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/rich_question.dart';
import '../data/exam_controller.dart';
import '../data/exam_screens_data.dart';
import '../domain/exam_paper.dart';
import 'answer_sheet_screen.dart';
import 'exam_text.dart';

/// The running exam (FR-4.2, FR-4.6), Redesign 2.0 (F094): a header with Leave, the time-left pill and Submit over the
/// answered bar; one question at a time with its subject and a flag pill; option cards with the Bangla or English
/// letters of the paper's language (tap to choose, tap again or "Clear my answer" to clear); Previous, the answer
/// sheet (FR-4.3) and Next along the bottom. Submit asks first, with the count of blank questions. Every tap is saved
/// by the exam controller before it shows. Back asks before leaving; the timer keeps running. When the exam is handed
/// in (Submit or time up) the screen opens its result.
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

  /// The answer sheet, with this question ringed. It returns the question tapped there, or
  /// [AnswerSheetScreen.submitPicked] for its Submit exam, which asks here first as Submit does.
  Future<void> _openSheet() async {
    final s = _mine(ref.read(examControllerProvider));
    final at = s == null ? null : _index.clamp(0, s.paper.questions.length - 1); // as the exam shows it
    final picked = await context.push<int>(Routes.answerSheet(widget.attemptId, at: at));
    if (picked == null || !mounted) return;
    if (picked == AnswerSheetScreen.submitPicked) {
      final now = _mine(ref.read(examControllerProvider));
      if (now != null && !now.submitted) await _submit(now);
      return;
    }
    setState(() => _index = picked);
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
          onClear: (q) => _change(() => ref.read(examControllerProvider.notifier).clear(q)),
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
    required this.onClear,
    required this.onLeave,
    required this.onSheet,
    required this.onSubmit,
  });

  final ExamState exam;
  final int index;
  final ValueChanged<int> onIndex;
  final void Function(String questionId, String choice) onChoose;
  final ValueChanged<String> onFlag;
  final ValueChanged<String> onClear;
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
    final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.5;
    final flagButton = _FlagPill(flagged: flagged, onPressed: () => onFlag(q.id));
    final answeredLine = Text(
      l10n.examAnswered(exam.answeredCount, total),
      style: theme.textTheme.bodyMedium?.copyWith(color: brand.muted, fontWeight: FontWeight.w600),
    );
    final chosenNow = exam.answers[q.id];
    final guest = ref.watch(sessionProvider).value is GuestSession;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Only this band (Leave, the timer, Submit, the answered bar) and the bottom row stay fixed; the question's
            // number, subject and flag scroll with it, so large text leaves room to read it. The band wraps instead
            // of shrinking the timer (code review: it shrank to a few pixels at large text and in demo mode).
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
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.xs,
                      children: [
                        _SquareButton(icon: Icons.close, tooltip: l10n.examLeave, onPressed: onLeave),
                        // Demo mode says so on every screen (FR-1.2): here at large text, else beside the bar.
                        if (guest && largeText) const DemoBadge(),
                        _TimerPill(
                          time: time,
                          label: l10n.examTimeLeftLabel(time),
                          remaining: exam.remaining,
                          low: low,
                        ),
                        _HeaderSubmit(label: l10n.examSubmit, onPressed: onSubmit),
                      ],
                    ),
                    // The answered share as a bar with its words beside it; at large text the words move under the
                    // question's number and the bar (decoration only) is left out, to leave the question its room.
                    if (!largeText) ...[
                      const SizedBox(height: AppSpacing.sm),
                      Row(
                        children: [
                          if (guest) ...[const DemoBadge(), const SizedBox(width: AppSpacing.md)],
                          Expanded(
                            child: ExcludeSemantics(
                              child: _ProgressBar(fraction: total == 0 ? 0 : exam.answeredCount / total),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          // "5 / 120" here; TalkBack hears the words ("5 of 120 answered").
                          Semantics(
                            label: l10n.examAnswered(exam.answeredCount, total),
                            excludeSemantics: true,
                            child: Text(
                              l10n.examAnsweredShort(exam.answeredCount, total),
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: brand.muted,
                                fontWeight: FontWeight.w700,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                        ],
                      ),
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
                  // The subject, the number and the flag on one line (wrapping when they don't fit). At large text the
                  // flag goes under the options, so the question opens in view (code review: in Bangla at 2.0 the
                  // stem opened below the fold).
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.xs,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _SubjectChip(subjectName(names, q.subject, language)),
                          Semantics(
                            header: true,
                            child: Text(
                              l10n.examQuestionOf(q.num, lastNum),
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: brand.muted,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (!largeText) flagButton,
                    ],
                  ),
                  if (largeText) ...[const SizedBox(height: AppSpacing.xs), answeredLine],
                  SizedBox(height: largeText ? AppSpacing.sm : AppSpacing.lg),
                  _Field(
                    q,
                    'stem',
                    style: theme.textTheme.bodyLarge?.copyWith(height: 1.6, fontWeight: FontWeight.w600),
                  ),
                  // The question-level `svg` field isn't drawn yet (never set in the demo sets): say a figure is missing.
                  if (q.json['svg'] != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Notice(message: l10n.figureNotShown),
                  ],
                  if (notScoredNote(context, q) case final note?) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Notice(message: note), // F106: shown, never scored
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  for (final (i, choice) in q.options.indexed) // A-D, or A-E (F105)
                    _OptionTile(
                      question: q,
                      choice: choice,
                      letter: letters[i],
                      chosen: chosenNow == choice,
                      onTap: () => onChoose(q.id, choice),
                    ),
                  // Blank again in one tap, without finding the chosen option (F094); only once there is an answer.
                  if (chosenNow != null)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                        key: const ValueKey('exam-clear'),
                        onPressed: () => onClear(q.id),
                        style: TextButton.styleFrom(
                          foregroundColor: brand.muted,
                          minimumSize: const Size(AppSizes.minTapTarget, AppSizes.minTapTarget),
                        ),
                        icon: const Icon(Icons.backspace_outlined, size: 18),
                        label: Text(l10n.examClearAnswer),
                      ),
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
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    // "Previous" keeps its word only when the word fits its half of the row on one line (the phone
                    // check: on a 392 dp phone at text 1.0 it broke as "Previo/us"). Otherwise, and always at large
                    // text, it is a round arrow, with its name for TalkBack and as a tooltip; Next keeps its words.
                    final half = (constraints.maxWidth - AppSizes.buttonHeight - 2 * AppSpacing.sm) / 2;
                    final painter = TextPainter(
                      text: TextSpan(
                        text: l10n.examPrevious,
                        style: theme.textTheme.labelLarge?.copyWith(fontSize: 15),
                      ),
                      textDirection: Directionality.of(context),
                      textScaler: MediaQuery.textScalerOf(context),
                      locale: Localizations.localeOf(context),
                      maxLines: 1,
                    )..layout();
                    final word = painter.width;
                    painter.dispose();
                    // The arrow (20) and its gap (8), the padding at both sides and the border.
                    final wordFits = word + 20 + AppSpacing.sm + 2 * PillButton.sidePadding(dense: true) + 4 <= half;
                    return Row(
                      children: [
                        if (largeText || !wordFits)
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
                              dense: true,
                              onPressed: index > 0 ? () => onIndex(index - 1) : null,
                            ),
                          ),
                        const SizedBox(width: AppSpacing.sm),
                        _SquareButton(
                          key: const ValueKey('exam-sheet'),
                          icon: Icons.grid_view_rounded,
                          tooltip: l10n.examAnswerSheet,
                          onPressed: onSheet,
                          size: AppSizes.buttonHeight,
                          tinted: true,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: index < total - 1
                              ? PillButton(label: l10n.examNext, dense: true, onPressed: () => onIndex(index + 1))
                              : PillButton(label: l10n.examSubmit, dense: true, onPressed: onSubmit),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Submit in the header: the hero gradient (white words reach 4.5:1 on every stop, unlike the accent one), 48 dp tall
/// (shorter than a [PillButton], so the header leaves the question its room). The same submit as the last question's.
class _HeaderSubmit extends StatelessWidget {
  const _HeaderSubmit({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    final radius = BorderRadius.circular(AppRadius.sm + 2);
    return DecoratedBox(
      decoration: BoxDecoration(gradient: brand.heroGradient, borderRadius: radius),
      child: FilledButton(
        key: const ValueKey('exam-submit'),
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: Colors.transparent,
          foregroundColor: Colors.white,
          shadowColor: Colors.transparent,
          minimumSize: const Size(AppSizes.minTapTarget, AppSizes.minTapTarget),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          shape: RoundedRectangleBorder(borderRadius: radius),
        ),
        child: Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
      ),
    );
  }
}

/// A square icon button with rounded corners (Redesign 2.0): Leave in the header, the answer sheet in the bottom row
/// (brand-tinted). Named for TalkBack and as a tooltip; at least 48 dp.
class _SquareButton extends StatelessWidget {
  const _SquareButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.size = AppSizes.minTapTarget,
    this.tinted = false,
    super.key,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final double size;
  final bool tinted;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brand = BrandColors.of(context);
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon),
      color: tinted ? scheme.primary : brand.ink,
      constraints: BoxConstraints.tightFor(width: size, height: size),
      style: IconButton.styleFrom(
        backgroundColor: tinted
            ? Color.alphaBlend(scheme.primary.withValues(alpha: 0.12), brand.card)
            : Color.alphaBlend(brand.muted.withValues(alpha: 0.10), brand.card),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.sm + 2)),
      ),
    );
  }
}

/// Flag for later, as a pill (Redesign 2.0): plain when off; amber with a filled flag and "Flagged" when on, so the
/// state is in the icon and the words too, never colour alone. TalkBack hears it as a toggle.
class _FlagPill extends StatelessWidget {
  const _FlagPill({required this.flagged, required this.onPressed});

  final bool flagged;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final brand = BrandColors.of(context);
    final amber = (Theme.of(context).extension<AnswerColors>() ?? AnswerColors.light).held;
    return Semantics(
      toggled: flagged,
      child: OutlinedButton.icon(
        key: const ValueKey('exam-flag'),
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(AppSizes.minTapTarget, AppSizes.minTapTarget),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.sm)),
          foregroundColor: flagged ? amber : brand.muted,
          backgroundColor: flagged ? Color.alphaBlend(amber.withValues(alpha: 0.12), brand.card) : brand.card,
          side: BorderSide(color: flagged ? amber.withValues(alpha: 0.6) : brand.border),
        ),
        icon: Icon(flagged ? Icons.flag_rounded : Icons.outlined_flag_rounded, size: 20),
        label: Text(flagged ? l10n.examFlagged : l10n.examFlag),
      ),
    );
  }
}

/// The time left in a pill: brand-tinted, red in the last 5 minutes (with its icon and words, never colour alone). The
/// design's blinking colon is left out (D-077): a mark that flickers every second pulls the eye from the question.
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
            color: Color.alphaBlend(color.withValues(alpha: widget.low ? 0.14 : 0.10), brand.card),
            borderRadius: BorderRadius.circular(AppRadius.pill),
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
    final primary = Theme.of(context).colorScheme.primary;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Color.alphaBlend(primary.withValues(alpha: 0.10), brand.card),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs + 2),
        child: Text(
          name,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(color: primary, fontWeight: FontWeight.w800),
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
        // The chosen card lifts a little on a spring (Redesign 2.0); at once under Reduce Motion.
        child: AnimatedScale(
          key: ValueKey('option-scale-$choice'),
          scale: chosen ? 1.015 : 1,
          duration: AppMotion.of(context, AppDurations.lift),
          curve: AppCurves.spring,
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
