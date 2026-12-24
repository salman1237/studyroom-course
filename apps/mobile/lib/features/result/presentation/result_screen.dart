import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/motion.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/gradient_hero.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/rise.dart';
import '../../../domain/exact.dart';
import '../../exam/data/exam_controller.dart';
import '../../exam/data/exam_screens_data.dart';
import '../../exam/presentation/exam_text.dart';
import '../data/result_data.dart';
import '../domain/attempt_result.dart';

/// A submitted attempt's result (FR-5.1, Exam_Engine_Spec §5): mark, percent, right/wrong/blank/held, per subject,
/// time taken and the change since the last attempt of the same paper; the phone's grading at once, then
/// course-service's when it arrives (shown as it is, without alarm).
class ResultScreen extends ConsumerStatefulWidget {
  const ResultScreen({required this.attemptId, super.key});

  final String attemptId;

  @override
  ConsumerState<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends ConsumerState<ResultScreen> {
  @override
  void initState() {
    super.initState();
    // Course home's "handed in by the timer" notice has done its job once the result is open.
    Future.microtask(() {
      if (mounted) ref.read(handInNoticeProvider.notifier).seen(widget.attemptId);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final view = ref.watch(resultProvider(widget.attemptId));
    return PopScope(
      canPop: false, // back goes home: the exam it came from is over
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.go(Routes.home);
      },
      child: Scaffold(
        appBar: AppTopBar(
          title: null, // in the body: "Result" beside the Demo badge was cut at text scale 2.0
          leading: IconButton(
            icon: const Icon(Icons.close),
            tooltip: l10n.examBackHome,
            onPressed: () => context.go(Routes.home),
          ),
        ),
        body: SafeArea(
          child: switch (view) {
            // Read again when the server's result arrives: the last one stays on screen meanwhile, so nothing
            // flickers to a spinner and the mark is never counted up a second time.
            AsyncValue(:final value?) when !view.hasError => _Result(view: value),
            AsyncError(:final error) => _Failed(
              message: error is ResultNotFound ? l10n.resultNotFound : l10n.resultLoadFailed,
              onRetry: error is ResultNotFound ? null : () => ref.invalidate(resultProvider(widget.attemptId)),
            ),
            _ => Center(
              child: Semantics(label: l10n.resultLoading, child: const CircularProgressIndicator()),
            ),
          },
        ),
      ),
    );
  }
}

class _Result extends ConsumerWidget {
  const _Result({required this.view});

  final ResultView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final result = view.result;
    String digits(Object value) => localDigits('$value', language);
    final canReview = view.paper != null;
    var step = 0;
    Widget rise(Widget child) => Rise(delay: Rise.stagger * step++, child: child);
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        Semantics(
          header: true,
          child: Text(l10n.resultTitle, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
        ),
        const SizedBox(height: AppSpacing.xs),
        if (view.paper case final paper?)
          Text(paper.sourceIn(language), style: theme.textTheme.bodySmall?.copyWith(color: brand.muted)),
        if (view.timeUp) ...[const SizedBox(height: AppSpacing.md), Notice(message: l10n.examTimeUpSubmitted)],
        const SizedBox(height: AppSpacing.lg),
        if (result == null) ...[
          Notice(message: view.status == ResultStatus.demo ? l10n.resultNotMarkedDemo : l10n.resultNotMarked),
          const SizedBox(height: AppSpacing.lg),
          _Status(status: view.status),
        ] else ...[
          rise(
            _MarkHero(
              result: result,
              previous: view.previous,
              otherRelease: view.previousOtherRelease,
              status: view.status,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          rise(_Counts(result: result)),
          const SizedBox(height: AppSpacing.lg),
          rise(_BySubject(result: result, digits: digits)),
        ],
        const SizedBox(height: AppSpacing.xl),
        // Review needs the paper as it ran (F040); one this build can't read has nothing to show.
        if (canReview) ...[
          PillButton(
            label: l10n.reviewOpen,
            icon: Icons.fact_check_outlined,
            onPressed: () => context.push(Routes.review(view.exam.attemptId)),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        PillButton(
          label: l10n.examBackHome,
          tone: canReview ? PillTone.secondary : PillTone.primary,
          onPressed: () => context.go(Routes.home),
        ),
      ],
    );
  }
}

/// The mark on the gradient hero: it counts up from zero once (none under Reduce Motion), then stands as reported.
class _MarkHero extends StatelessWidget {
  const _MarkHero({required this.result, required this.previous, required this.otherRelease, required this.status});

  final AttemptResult result;
  final AttemptResult? previous;
  final bool otherRelease;
  final ResultStatus status;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final language = Localizations.localeOf(context).languageCode;
    final mark = markText(result.mark, language);
    final percent = l10n.resultPercentValue(localDigits(result.percent, language));
    return GradientHero(
      // Built inside the hero, so every style read here is its white one.
      child: Builder(
        builder: (context) {
          final theme = Theme.of(context);
          final soft = theme.textTheme.bodyMedium;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.resultMark,
                style: theme.textTheme.labelLarge?.copyWith(letterSpacing: 1.2, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: AppSpacing.xs),
              Semantics(
                container: true,
                label: '${l10n.resultMarkValue(mark)}, $percent',
                excludeSemantics: true,
                child: Wrap(
                  spacing: AppSpacing.md,
                  crossAxisAlignment: WrapCrossAlignment.end,
                  children: [
                    CountingMark(
                      mark: result.mark,
                      style: theme.textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -1),
                    ),
                    Text(percent, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(l10n.resultCounted(result.scoredTotal), style: soft),
              Text(
                l10n.resultTimeTaken(timeLeftText(Duration(seconds: result.timeTakenSeconds), language)),
                style: soft,
              ),
              const SizedBox(height: AppSpacing.md),
              _Comparison(result: result, previous: previous, otherRelease: otherRelease),
              const SizedBox(height: AppSpacing.md),
              _Status(status: status, onHero: true),
            ],
          );
        },
      ),
    );
  }
}

/// A reported mark that counts up from zero the first time it is shown, in [AppDurations.fill]. Every step is the
/// mark scaled exactly ([countingMark]), and the last is the reported text itself. A mark that changes while shown
/// (the server's arriving) is put in place at once; under Reduce Motion there is no counting at all.
class CountingMark extends StatefulWidget {
  const CountingMark({required this.mark, this.style, super.key});

  final String mark;
  final TextStyle? style;

  @override
  State<CountingMark> createState() => _CountingMarkState();
}

class _CountingMarkState extends State<CountingMark> with SingleTickerProviderStateMixin {
  late final AnimationController _count = AnimationController(vsync: this, duration: AppDurations.fill, value: 1);
  var _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!AppMotion.reduced(context)) _count.forward(from: 0);
  }

  @override
  void didUpdateWidget(CountingMark old) {
    super.didUpdateWidget(old);
    if (old.mark != widget.mark) _count.value = 1;
  }

  @override
  void dispose() {
    _count.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final language = Localizations.localeOf(context).languageCode;
    return AnimatedBuilder(
      animation: _count,
      builder: (context, _) => Text(
        markText(countingMark(widget.mark, AppCurves.enter.transform(_count.value)), language),
        style: widget.style?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
      ),
    );
  }
}

/// [mark] scaled by [t] (0 to 1) exactly, at the mark's own places, for counting up: no double touches the mark.
/// At 1 it is [mark] as reported. A step that rounds to zero is written without a sign.
String countingMark(String mark, double t) {
  final exact = Exact.tryParse(mark);
  if (t >= 1 || exact == null) return mark;
  final places = mark.contains('.') ? mark.length - mark.indexOf('.') - 1 : 0;
  final part = exact * Exact.fraction(BigInt.from((t.clamp(0, 1) * 1000).round()), BigInt.from(1000));
  final size = (part.isNegative ? -part : part).halfUp(places);
  return part.isNegative && size != Exact.zero ? '-${size.format(places)}' : size.format(places);
}

/// Right, wrong, blank and held (and bonus when there are any), as tiles: each with its colour, icon and word
/// (Rule E5). Two to a row; one at large text.
class _Counts extends StatelessWidget {
  const _Counts({required this.result});

  final AttemptResult result;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).extension<AnswerColors>()!;
    final c = result.counts;
    final tiles = [
      _CountTile(icon: Icons.check_circle, color: colors.correct, label: l10n.resultRight, count: c.right),
      _CountTile(icon: Icons.cancel, color: colors.wrong, label: l10n.resultWrong, count: c.wrong),
      _CountTile(icon: Icons.remove_circle_outline, color: colors.blank, label: l10n.resultBlank, count: c.blank),
      _CountTile(icon: Icons.hourglass_top, color: colors.held, label: l10n.resultHeld, count: c.held),
      if (c.bonus > 0)
        _CountTile(icon: Icons.card_giftcard, color: colors.correct, label: l10n.resultBonus, count: c.bonus),
    ];
    final columns = MediaQuery.textScalerOf(context).scale(1) > 1.5 ? 1 : 2;
    return LayoutBuilder(
      builder: (context, box) {
        final width = (box.maxWidth - AppSpacing.md * (columns - 1)) / columns;
        return Wrap(
          key: const ValueKey('result-counts'),
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.md,
          children: [for (final tile in tiles) SizedBox(width: width, child: tile)],
        );
      },
    );
  }
}

class _CountTile extends StatelessWidget {
  const _CountTile({required this.icon, required this.color, required this.label, required this.count});

  final IconData icon;
  final Color color;
  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final number = localDigits('$count', Localizations.localeOf(context).languageCode);
    return Semantics(
      container: true,
      label: context.l10n.resultCountLabel(label, number),
      excludeSemantics: true,
      child: AppCard(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: color, size: MediaQuery.textScalerOf(context).scale(18)),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    label,
                    style: theme.textTheme.labelLarge?.copyWith(color: color, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(number, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
          ],
        ),
      ),
    );
  }
}

/// The change since the last attempt of the same paper (Exam_Engine_Spec §5), on the hero: "Updated paper" when its
/// release changed in between.
class _Comparison extends StatelessWidget {
  const _Comparison({required this.result, required this.previous, required this.otherRelease});

  final AttemptResult result;
  final AttemptResult? previous;
  final bool otherRelease;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final last = previous;
    if (last == null) return Text(l10n.resultFirstAttempt, style: theme.textTheme.bodyMedium);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.resultLastTime(markText(last.mark, language), localDigits(last.percent, language)),
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          children: [
            _HeroPill(
              icon: changeIcon(result.mark, last.mark),
              text: l10n.resultChange(localDigits(markChange(result.mark, last.mark), language)),
            ),
            if (otherRelease) _HeroPill(icon: Icons.update, text: l10n.resultUpdatedPaper),
          ],
        ),
      ],
    );
  }
}

/// White words on a faint white pill, for the hero.
class _HeroPill extends StatelessWidget {
  const _HeroPill({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.2),
      borderRadius: BorderRadius.circular(AppRadius.pill),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: AppSpacing.xs),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: MediaQuery.textScalerOf(context).scale(16), color: Colors.white),
          const SizedBox(width: AppSpacing.xs),
          Flexible(
            child: Text(
              text,
              style: Theme.of(context).textTheme.labelMedium
                  ?.copyWith(color: Colors.white, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Marks by subject, each with a bar of its right answers among those counted that fills in once.
class _BySubject extends StatelessWidget {
  const _BySubject({required this.result, required this.digits});

  final AttemptResult result;
  final String Function(Object) digits;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              context.l10n.resultBySubject,
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          for (final MapEntry(key: subject, value: line) in result.bySubject.entries)
            _SubjectRow(subject: subject, line: line, digits: digits),
        ],
      ),
    );
  }
}

/// The share of a subject's counted questions answered right, for its bar (0 when none were counted).
double subjectFill(SubjectLine line) {
  final counted = line.right + line.wrong + line.blank;
  return counted == 0 ? 0 : line.right / counted;
}

class _SubjectRow extends ConsumerWidget {
  const _SubjectRow({required this.subject, required this.line, required this.digits});

  final String subject;
  final SubjectLine line;
  final String Function(Object) digits;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final names = ref.watch(subjectNamesProvider).value;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            subjectName(names, subject, language),
            style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          Text(
            l10n.resultSubjectLine(
              markText(line.mark, language),
              digits(line.right),
              digits(line.wrong),
              digits(line.blank),
            ),
            style: theme.textTheme.bodyMedium?.copyWith(color: brand.muted),
          ),
          const SizedBox(height: AppSpacing.xs),
          // The words above say it all; the bar is only their picture.
          ExcludeSemantics(
            child: TweenAnimationBuilder<double>(
              key: ValueKey('subject-bar-$subject'),
              tween: Tween(begin: 0, end: subjectFill(line)),
              duration: AppMotion.of(context, AppDurations.fill),
              curve: AppCurves.enter,
              builder: (context, value, _) => _Bar(value: value),
            ),
          ),
        ],
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.value});

  final double value;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(AppRadius.pill),
    child: SizedBox(
      height: 8,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: BrandColors.of(context).border),
          FractionallySizedBox(
            alignment: AlignmentDirectional.centerStart,
            widthFactor: value.clamp(0, 1),
            child: DecoratedBox(decoration: BoxDecoration(gradient: BrandColors.of(context).accentGradient)),
          ),
        ],
      ),
    ),
  );
}

class _Status extends StatelessWidget {
  const _Status({required this.status, this.onHero = false});

  final ResultStatus status;

  /// On the hero: a white pill, as the canvas has it.
  final bool onHero;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final (icon, text) = switch (status) {
      ResultStatus.confirmed => (Icons.cloud_done_outlined, l10n.resultConfirmed),
      ResultStatus.waiting => (Icons.cloud_upload_outlined, l10n.resultWaiting),
      ResultStatus.waitingSignIn => (Icons.login, l10n.resultWaitingSignIn),
      ResultStatus.refused => (Icons.cloud_off_outlined, l10n.resultRefused),
      ResultStatus.demo => (Icons.phone_android, l10n.resultDemo),
    };
    if (onHero) {
      // Always white, so its words take the light theme's colours in dark mode too.
      final color = status == ResultStatus.confirmed ? AnswerColors.light.correct : AppPalette.mutedLight;
      return DecoratedBox(
        key: const ValueKey('result-status-pill'),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(AppRadius.md)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color, size: MediaQuery.textScalerOf(context).scale(18)),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  text,
                  style: theme.textTheme.labelLarge?.copyWith(color: color, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Row(
      children: [
        Icon(icon, color: BrandColors.of(context).muted),
        const SizedBox(width: AppSpacing.sm),
        Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
      ],
    );
  }
}

/// A reported mark as the student reads it: a real minus sign (as "−0.25 for each wrong answer" has), the language's
/// digits. The text itself is never parsed, so no double is involved.
String markText(String mark, String languageCode) =>
    localDigits(mark.startsWith('-') ? '\u2212${mark.substring(1)}' : mark, languageCode);

/// The arrow beside the change: up, down or flat as the mark went (the icon must say what the words say, Rule E5).
IconData changeIcon(String now, String before) {
  final change = Exact.tryParse(now)! - Exact.tryParse(before)!;
  if (change == Exact.zero) return Icons.trending_flat;
  return change.isNegative ? Icons.trending_down : Icons.trending_up;
}

/// "+3.75", "−1.25" or "0.00": the difference of two reported marks, at the places [now] is written with.
String markChange(String now, String before) {
  final places = now.contains('.') ? now.length - now.indexOf('.') - 1 : 0;
  final change = Exact.tryParse(now)! - Exact.tryParse(before)!;
  final size = (change.isNegative ? -change : change).halfUp(places).format(places);
  if (change == Exact.zero) return size;
  return change.isNegative ? '\u2212$size' : '+$size';
}

class _Failed extends StatelessWidget {
  const _Failed({required this.message, required this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Notice(message: message, isError: onRetry != null),
          const SizedBox(height: AppSpacing.md),
          if (onRetry case final retry?) PillButton(label: l10n.tryAgain, onPressed: retry),
          TextButton(onPressed: () => context.go(Routes.home), child: Text(l10n.examBackHome)),
        ],
      ),
    );
  }
}
