import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/motion.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/course_api.dart';
import '../../../core/auth/session.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/fill_bar.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/readiness_ring.dart';
import '../../../core/widgets/rise.dart';
import '../../../core/widgets/segmented_choice.dart';
import '../../../core/widgets/status_chip.dart';
import '../../../domain/exact.dart';
import '../../course_home/data/course_home_data.dart';
import '../../course_home/domain/home.dart';
import '../../exam/data/exam_screens_data.dart';
import '../../papers/presentation/paper_text.dart';
import '../../reminders/data/streak_data.dart';
import '../../result/presentation/result_screen.dart' show markText;
import '../data/progress_data.dart';
import '../domain/progress.dart';

/// Progress (FR-7.1–FR-7.4; Redesign 2.0, F097): the course and the streak, readiness (an estimate) on a card with
/// its inputs, the questions answered a day or a week, the weakest subject with a Practise button (only after 10
/// answers in it), accuracy by subject, and each paper's mocks with the best and last mark. Every number comes from
/// the attempts stored on this phone; a new student sees the first step instead.
class ProgressScreen extends ConsumerWidget {
  const ProgressScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final view = ref.watch(progressProvider);
    return Scaffold(
      appBar: AppTopBar(title: l10n.progressTitle),
      body: SafeArea(
        child: switch (view) {
          AsyncData(:final value) => _Progress(value),
          AsyncError(:final error) => _Failed(error),
          _ => Center(
            child: Semantics(label: l10n.progressLoading, child: const CircularProgressIndicator()),
          ),
        },
      ),
    );
  }
}

class _Failed extends ConsumerWidget {
  const _Failed(this.error);

  final Object error;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final gone = error is CourseApiNotFound; // the chosen course is no longer served: choose again
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Notice(
              message: switch (error) {
                CourseApiNotFound() => l10n.homeTargetGone,
                CourseApiUnavailable() => l10n.homeLoadFailedOffline,
                _ => l10n.homeLoadFailed,
              },
              isError: true,
            ),
            const SizedBox(height: AppSpacing.lg),
            PillButton(
              icon: gone ? Icons.school_rounded : Icons.refresh_rounded,
              label: gone ? l10n.homeChooseTarget : l10n.tryAgain,
              onPressed: gone ? () => context.push(Routes.target) : () => ref.invalidate(progressProvider),
            ),
          ],
        ),
      ),
    );
  }
}

/// [value] with exactly one decimal (it is already rounded so), in [language]'s digits.
String _percent(Exact value, String language) => localDigits(value.format(1), language);

/// The text scale is large (above 1.5): side-by-side parts stack instead.
bool _large(BuildContext context) => MediaQuery.textScalerOf(context).scale(1) > 1.5;

class _Progress extends StatelessWidget {
  const _Progress(this.view);

  final ProgressView view;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final progress = view.progress;
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.xl),
      children: [
        if (view.offline) ...[Notice(message: l10n.homeOffline), const SizedBox(height: AppSpacing.md)],
        Wrap(
          key: const Key('progress-header'),
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.sm,
          children: [
            Semantics(
              header: true,
              child: Text(
                view.course.course.title.of(language),
                style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            const _StreakPill(),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        if (progress.isEmpty) ...[
          const Rise(child: _FirstStep()),
          const _LeaderboardLink(),
        ] else ...[
          Rise(child: _Readiness(progress)),
          const SizedBox(height: AppSpacing.lg),
          Rise(delay: Rise.stagger, child: _AnsweredChart(progress.activity.answeredBy)),
          const SizedBox(height: AppSpacing.lg),
          Rise(delay: Rise.stagger * 2, child: _Weakest(progress.weakest)),
          const SizedBox(height: AppSpacing.lg),
          Rise(delay: Rise.stagger * 3, child: _Subjects(progress.activity.subjects)),
          const SizedBox(height: AppSpacing.xl),
          _Mocks(progress),
          const _LeaderboardLink(),
        ],
      ],
    );
  }
}

/// A rounded square with an icon on a faint tint of [color] (decoration: the words beside it carry the meaning).
class _IconBadge extends StatelessWidget {
  const _IconBadge(this.icon, this.color);

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final size = 40 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.5);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Icon(icon, color: color, size: size * 0.55),
    );
  }
}

/// FR-8.1: the Campus365 Study Room leaderboard, signed in only (hidden in demo mode).
class _LeaderboardLink extends ConsumerWidget {
  const _LeaderboardLink();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(sessionProvider).value is! SignedIn) return const SizedBox.shrink();
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final circle = 44 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.5);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.lg),
      child: MergeSemantics(
        child: Semantics(
          button: true,
          child: AppCard(
            key: const Key('leaderboard-link'),
            onTap: () => context.push(Routes.leaderboard),
            child: Row(
              children: [
                Container(
                  width: circle,
                  height: circle,
                  decoration: BoxDecoration(shape: BoxShape.circle, gradient: brand.heroGradient),
                  child: Icon(Icons.leaderboard_rounded, color: Colors.white, size: circle * 0.5),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.leaderboardOpen,
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      Text(l10n.leaderboardOpenBody, style: theme.textTheme.bodyMedium?.copyWith(color: brand.muted)),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: brand.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// FR-7.4: a new student is shown where to start, not empty charts.
class _FirstStep extends StatelessWidget {
  const _FirstStep();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: _IconBadge(Icons.rocket_launch_rounded, theme.colorScheme.primary),
          ),
          const SizedBox(height: AppSpacing.md),
          Semantics(
            header: true,
            child: Text(
              l10n.homeFirstStepTitle,
              style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(l10n.progressEmptyBody, style: theme.textTheme.bodyLarge),
          const SizedBox(height: AppSpacing.lg),
          PillButton(
            icon: Icons.description_rounded,
            label: l10n.practiceGoToPapers,
            onPressed: () => context.go(Routes.papers),
          ),
        ],
      ),
    );
  }
}

/// The study streak (F059) as a pill beside the course, once there is one; nothing while it is 0 or can't be read.
class _StreakPill extends ConsumerWidget {
  const _StreakPill();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final days = ref.watch(streakProvider).value?.days ?? 0;
    if (days <= 0) return const SizedBox.shrink();
    return StatusChip(
      key: const Key('progress-streak'),
      label: context.l10n.streakDays(days),
      icon: Icons.local_fire_department_rounded,
      tone: ChipTone.warning,
    );
  }
}

/// The estimate out of 100 on the ring ("—" before the first mock), always called an estimate, with what it is
/// made of, on a card (F097).
class _Readiness extends StatelessWidget {
  const _Readiness(this.progress);

  final Progress progress;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final value = progress.readiness;
    final average = progress.recentAverage;
    final activity = progress.activity;
    final words = ExcludeSemantics(
      // The ring's own label says it in full.
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.homeReadinessLabel, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          Text(
            value == null ? l10n.homeReadinessEmpty : l10n.homeReadinessOutOf,
            style: theme.textTheme.bodyMedium?.copyWith(color: brand.muted),
          ),
        ],
      ),
    );
    final ring = ReadinessRing(value, onCard: true);
    return AppCard(
      key: const Key('readiness-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_large(context)) ...[
            words,
            const SizedBox(height: AppSpacing.lg),
            Align(alignment: AlignmentDirectional.centerStart, child: ring),
          ] else
            Row(
              children: [
                ring,
                const SizedBox(width: AppSpacing.lg),
                Expanded(child: words),
              ],
            ),
          const SizedBox(height: AppSpacing.lg),
          if (average != null)
            _InputLine(
              Icons.insights_rounded,
              l10n.progressRecentAverage(
                localDigits('${progress.averagedMocks}', language),
                _percent(average, language),
              ),
            ),
          _InputLine(Icons.menu_book_rounded, l10n.progressCoverage(_percent(activity.coveragePercent, language))),
          _InputLine(
            Icons.schedule_rounded,
            l10n.progressMinutes(localDigits('${activity.minutesLast7Days}', language)),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(l10n.progressReadinessNote, style: theme.textTheme.bodySmall?.copyWith(color: brand.muted)),
        ],
      ),
    );
  }
}

/// One of the readiness inputs: an icon (decoration) in the brand colour and the words.
class _InputLine extends StatelessWidget {
  const _InputLine(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.xs),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: MediaQuery.textScalerOf(context).scale(18), color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: AppSpacing.sm),
        Expanded(child: Text(text, style: Theme.of(context).textTheme.bodyMedium)),
      ],
    ),
  );
}

/// F097: the questions answered in the last 7 days or 7 weeks, one bar each, from the attempts handed in on this
/// phone ([answeredChart]); the total beside the period. The chosen bar's count shows above it (the newest at first).
/// Side by side the seven bars are too narrow for 48 dp targets each, so the chart is one target: a tap chooses the
/// bar under the finger, and TalkBack reads the chosen bar with its days and count and moves with a swipe up or down.
/// When a label wouldn't fit under its bar at its own size (Bangla day and month names, a large text scale), the bars
/// lie in rows instead, each a button, the count at the end. A bar changes height over [AppDurations.medium] (at once
/// under Reduce Motion); a day with answers is never drawn as empty.
class _AnsweredChart extends ConsumerStatefulWidget {
  const _AnsweredChart(this.answered);

  final List<AnsweredBatch> answered;

  @override
  ConsumerState<_AnsweredChart> createState() => _AnsweredChartState();
}

class _AnsweredChartState extends ConsumerState<_AnsweredChart> {
  var _period = ChartPeriod.days;
  var _chosen = chartBars - 1;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final number = NumberFormat.decimalPattern(locale);
    final bars = answeredChart(widget.answered, ref.watch(homeClockProvider)(), _period);
    final total = bars.fold(0, (sum, b) => sum + b.count);
    final most = bars.fold(0, (m, b) => b.count > m ? b.count : m);
    final days = _period == ChartPeriod.days;
    String spoken(AnsweredBar b) => days
        ? l10n.progressBarDay(DateFormat.MMMMEEEEd(locale).format(b.first), b.count)
        : l10n.progressBarWeek(
            DateFormat.MMMd(locale).format(b.first),
            DateFormat.MMMd(locale).format(b.last),
            b.count,
          );
    // Under a bar: the day's short name, else its narrow one when the seven stay told apart; a week's first day and
    // month on two lines. In a row: the short name, or the day and month on one line.
    List<String> labels(String Function(DateTime d) format) => [for (final b in bars) format(b.first)];
    final short = days
        ? labels(DateFormat.E(locale).format)
        : labels((d) => '${DateFormat.d(locale).format(d)}\n${DateFormat.MMM(locale).format(d)}');
    final narrow = days ? labels(DateFormat('EEEEE', locale).format) : const <String>[];
    final under = [short, if (narrow.toSet().length == chartBars) narrow];
    final inRow = days ? short : labels((d) => '${DateFormat.d(locale).format(d)} ${DateFormat.MMM(locale).format(d)}');
    final entries = [
      for (var i = 0; i < bars.length; i++)
        _BarEntry(
          index: i,
          inRow: inRow[i],
          spoken: spoken(bars[i]),
          count: number.format(bars[i].count),
          share: most == 0 ? 0 : bars[i].count / most,
          answered: bars[i].count > 0,
          chosen: i == _chosen,
          onTap: () => setState(() => _chosen = i),
        ),
    ];
    return AppCard(
      key: const Key('answered-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              l10n.progressAnsweredTitle,
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Semantics(
            label: l10n.progressChartPeriod,
            container: true,
            child: SegmentedChoice<ChartPeriod>(
              key: const Key('answered-period'),
              options: [
                SegmentOption(value: ChartPeriod.days, label: l10n.progressPeriodDays),
                SegmentOption(value: ChartPeriod.weeks, label: l10n.progressPeriodWeeks),
              ],
              selected: _period,
              onChanged: (p) => setState(() {
                _period = p;
                _chosen = chartBars - 1;
              }),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          MergeSemantics(
            child: Wrap(
              key: const Key('answered-total'),
              spacing: AppSpacing.sm,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                Text(
                  number.format(total),
                  style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                  child: Text(
                    days ? l10n.progressAnsweredInDays : l10n.progressAnsweredInWeeks,
                    style: theme.textTheme.bodyMedium?.copyWith(color: brand.muted),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          LayoutBuilder(
            builder: (context, constraints) {
              final fitting = _large(context)
                  ? null
                  : under.where((set) => _BarColumns.fit(context, set, constraints.maxWidth)).firstOrNull;
              return fitting == null
                  ? _BarRows(entries)
                  : _BarColumns(
                      entries,
                      labels: fitting,
                      chartLabel: l10n.progressAnsweredTitle,
                      onChoose: (i) => setState(() => _chosen = i),
                    );
            },
          ),
          if (total == 0) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(l10n.progressAnsweredNone, key: const Key('answered-none'), style: theme.textTheme.bodyMedium),
          ],
          const SizedBox(height: AppSpacing.sm),
          Text(l10n.progressAnsweredNote, style: theme.textTheme.bodySmall?.copyWith(color: brand.muted)),
        ],
      ),
    );
  }
}

/// One bar as drawn and read out: [share] of the tallest (0..1), [inRow] beside it in rows, [spoken] for TalkBack.
class _BarEntry {
  const _BarEntry({
    required this.index,
    required this.inRow,
    required this.spoken,
    required this.count,
    required this.share,
    required this.answered,
    required this.chosen,
    required this.onTap,
  });

  final int index;
  final String inRow;
  final String spoken;
  final String count;
  final double share;

  /// At least one answer: drawn at least [_BarColumns.minBar] / [_BarRows.minShare], never as empty.
  final bool answered;
  final bool chosen;
  final VoidCallback onTap;
}

/// A bar's fill: violet to indigo when chosen (their soft tints in dark mode), else the brand colour at
/// [otherBarAlpha]. Every bar keeps 3:1 on the card (a graphic that carries the count, NFR-A3).
BoxDecoration _barFill(BuildContext context, {required bool chosen, required bool vertical}) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return BoxDecoration(
    gradient: chosen
        ? LinearGradient(
            begin: vertical ? Alignment.topCenter : AlignmentDirectional.centerEnd,
            end: vertical ? Alignment.bottomCenter : AlignmentDirectional.centerStart,
            colors: chosenBarColors(dark: dark),
          )
        : null,
    color: chosen ? null : Theme.of(context).colorScheme.primary.withValues(alpha: otherBarAlpha),
    borderRadius: vertical
        ? const BorderRadius.vertical(top: Radius.circular(AppRadius.sm / 1.5), bottom: Radius.circular(4))
        : BorderRadius.circular(AppRadius.pill),
  );
}

/// The chosen bar's gradient, top (or end) first.
List<Color> chosenBarColors({required bool dark}) =>
    dark ? const [AppPalette.violetSoft, AppPalette.indigoSoft] : const [AppPalette.violet, AppPalette.indigo];

/// The other bars: the brand colour at this opacity over the card.
const otherBarAlpha = 0.7;

/// The bars side by side, the newest on the right, each [chartHeight] tall at most, as one tap target (see
/// [_AnsweredChart]).
class _BarColumns extends StatelessWidget {
  const _BarColumns(this.entries, {required this.labels, required this.chartLabel, required this.onChoose});

  final List<_BarEntry> entries;
  final List<String> labels;
  final String chartLabel;
  final ValueChanged<int> onChoose;

  static const double chartHeight = 120;

  /// The least height of a bar with answers.
  static const double minBar = 4;

  static const double _side = AppSpacing.xs;

  static TextStyle _labelStyle(BuildContext context) =>
      Theme.of(context).textTheme.labelSmall!.copyWith(fontWeight: FontWeight.w700);

  /// Every line of [labels] fits under its bar in [width] at its own size.
  static bool fit(BuildContext context, List<String> labels, double width) {
    final room = width / chartBars - 2 * _side;
    final style = _labelStyle(context);
    for (final line in labels.expand((l) => l.split('\n'))) {
      final painter = TextPainter(
        text: TextSpan(text: line, style: style, locale: Localizations.localeOf(context)),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      final wide = painter.width;
      painter.dispose();
      if (wide > room) return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final grow = AppMotion.of(context, AppDurations.medium);
    final chosen = entries.indexWhere((e) => e.chosen);
    void choose(int i) {
      if (i >= 0 && i < entries.length && i != chosen) onChoose(i);
    }

    return Semantics(
      key: const Key('answered-chart'),
      container: true,
      label: chartLabel,
      value: entries[chosen].spoken,
      increasedValue: chosen + 1 < entries.length ? entries[chosen + 1].spoken : null,
      decreasedValue: chosen > 0 ? entries[chosen - 1].spoken : null,
      onIncrease: chosen + 1 < entries.length ? () => choose(chosen + 1) : null,
      onDecrease: chosen > 0 ? () => choose(chosen - 1) : null,
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, constraints) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (details) => choose((details.localPosition.dx / constraints.maxWidth * entries.length).floor()),
          child: Row(
            key: const Key('answered-columns'),
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final e in entries)
                Expanded(
                  key: Key('answered-bar-${e.index}'),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: _side),
                    child: Column(
                      children: [
                        Visibility.maintain(
                          visible: e.chosen,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs, vertical: 2),
                            decoration: BoxDecoration(color: brand.ink, borderRadius: BorderRadius.circular(6)),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                e.count,
                                key: e.chosen ? const Key('answered-bubble') : null,
                                maxLines: 1,
                                style: _labelStyle(context).copyWith(color: brand.ground),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        SizedBox(
                          height: chartHeight,
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: TweenAnimationBuilder<double>(
                              tween: Tween(
                                begin: 0,
                                end: e.answered ? (e.share < minBar / chartHeight ? minBar / chartHeight : e.share) : 0,
                              ),
                              duration: grow,
                              curve: AppCurves.enter,
                              builder: (context, share, _) => FractionallySizedBox(
                                key: Key('answered-fill-${e.index}'),
                                heightFactor: share,
                                widthFactor: 1,
                                child: DecoratedBox(decoration: _barFill(context, chosen: e.chosen, vertical: true)),
                              ),
                            ),
                          ),
                        ),
                        Divider(height: 1, thickness: 1, color: brand.border),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          labels[e.index],
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          softWrap: false, // a line breaks only where the label has one (a week's day, then month)
                          style: _labelStyle(context)
                              .copyWith(color: e.chosen ? theme.colorScheme.primary : brand.muted),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The bars one under the other, each a button at least 48 dp tall: the days, then the count, over a bar of its
/// share.
class _BarRows extends StatelessWidget {
  const _BarRows(this.entries);

  final List<_BarEntry> entries;

  /// The least share drawn for a bar with answers.
  static const double minShare = 0.02;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final grow = AppMotion.of(context, AppDurations.medium);
    return Column(
      key: const Key('answered-rows'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final e in entries)
          Semantics(
            button: true,
            selected: e.chosen,
            label: e.spoken,
            onTap: e.onTap,
            excludeSemantics: true,
            child: InkWell(
              key: Key('answered-bar-${e.index}'),
              onTap: e.onTap,
              borderRadius: BorderRadius.circular(AppRadius.sm),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: AppSizes.minTapTarget),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: AppSpacing.sm,
                        children: [
                          Text(
                            e.inRow,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: e.chosen ? theme.colorScheme.primary : null,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(e.count, style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w800)),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        child: SizedBox(
                          height: 10,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              ColoredBox(color: brand.border),
                              TweenAnimationBuilder<double>(
                                tween: Tween(begin: 0, end: e.answered ? (e.share < minShare ? minShare : e.share) : 0),
                                duration: grow,
                                curve: AppCurves.enter,
                                builder: (context, share, _) => FractionallySizedBox(
                                  key: Key('answered-fill-${e.index}'),
                                  alignment: AlignmentDirectional.centerStart,
                                  widthFactor: share,
                                  child: DecoratedBox(decoration: _barFill(context, chosen: e.chosen, vertical: false)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// FR-7.3: the weakest subject, named only after [weakestMinAnswers] answers in it, with a way to practise it.
class _Weakest extends ConsumerWidget {
  const _Weakest(this.weakest);

  final SubjectTally? weakest;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final weakest = this.weakest;
    if (weakest == null) {
      return Notice(message: l10n.progressWeakestNotYet(localDigits('$weakestMinAnswers', language)));
    }
    final name = subjectName(ref.watch(subjectNamesProvider).value, weakest.subject, language);
    return AppCard(
      key: const Key('weakest-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _IconBadge(Icons.track_changes_rounded, StatusChip.colorOf(context, ChipTone.warning)),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    l10n.progressWeakestTitle,
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            l10n.progressWeakestBody(
              name,
              _percent(weakest.percent!, language),
              localDigits('${weakest.answered}', language),
            ),
            style: theme.textTheme.bodyLarge,
          ),
          const SizedBox(height: AppSpacing.lg),
          PillButton(
            icon: Icons.bolt_rounded, // as on the bottom bar's Practice tab
            label: l10n.progressPractise(name),
            onPressed: () => context.go(Routes.practiceIn(weakest.subject)),
          ),
        ],
      ),
    );
  }
}

class _Subjects extends ConsumerWidget {
  const _Subjects(this.subjects);

  final List<SubjectTally> subjects;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final names = ref.watch(subjectNamesProvider).value;
    return AppCard(
      key: const Key('subjects-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              l10n.progressSubjectsTitle,
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          if (subjects.isEmpty) Text(l10n.progressSubjectsNone),
          for (final s in subjects)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              child: MergeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            subjectName(names, s.subject, language),
                            style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Text(
                          l10n.practicePercent(_percent(s.percent!, language)),
                          key: Key('progress-percent-${s.subject}'),
                          style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    FillBar(key: Key('progress-bar-${s.subject}'), value: s.right / s.answered),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      l10n.progressSubjectCounts(s.right, s.answered),
                      style: theme.textTheme.bodyMedium?.copyWith(color: brand.muted),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: AppSpacing.xs),
          Text(l10n.progressSubjectsNote, style: theme.textTheme.bodySmall?.copyWith(color: brand.muted)),
        ],
      ),
    );
  }
}

class _Mocks extends StatelessWidget {
  const _Mocks(this.progress);

  final Progress progress;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            l10n.progressMocksTitle,
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          progress.mockCount == 0 ? l10n.progressNoMocksYet : l10n.progressMockCount(progress.mockCount),
          style: theme.textTheme.bodyMedium?.copyWith(color: BrandColors.of(context).muted),
        ),
        for (final s in progress.sets) ...[const SizedBox(height: AppSpacing.md), _SetCard(s)],
      ],
    );
  }
}

class _SetCard extends StatelessWidget {
  const _SetCard(this.set);

  final SetProgress set;

  /// "58.00 (64.4%)": the mark as reported and its percent; the percent alone when no mark is known.
  static String _value(BuildContext context, MockRecord m, String language) {
    final l10n = context.l10n;
    final percent = _percent(shownPercent(m.percent).halfUp(1), language);
    final mark = m.mark;
    if (mark == null) return l10n.progressPercentOnly(percent);
    return l10n.progressMarkPercent(markText(mark.fits(2) ? mark.format(2) : '$mark', language), percent);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final listed = set.set;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              listed == null ? l10n.progressPaperGone : paperName(context, listed),
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              if (listed != null)
                StatusChip(
                  label: listed.language == 'bn' ? l10n.targetVersionBn : l10n.targetVersionEn,
                  icon: Icons.translate_rounded,
                  tone: ChipTone.brand,
                ),
              StatusChip(label: l10n.progressMockCount(set.mockCount), icon: Icons.timer_outlined),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          _MarkLine(Icons.emoji_events_rounded, l10n.progressBest(_value(context, set.best, language))),
          _MarkLine(Icons.history_rounded, l10n.progressLast(_value(context, set.last, language))),
          const SizedBox(height: AppSpacing.sm),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: PillButton(
              tone: PillTone.secondary,
              expand: false,
              label: l10n.progressSeeLast,
              onPressed: () => context.push(Routes.result(set.last.attemptId)),
            ),
          ),
        ],
      ),
    );
  }
}

/// The best or last mark: an icon (decoration) in the brand colour and the words.
class _MarkLine extends StatelessWidget {
  const _MarkLine(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.xs),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: MediaQuery.textScalerOf(context).scale(18), color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: AppSpacing.sm),
        Expanded(child: Text(text, style: Theme.of(context).textTheme.bodyLarge)),
      ],
    ),
  );
}
