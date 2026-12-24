import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/course_api.dart';
import '../../../core/auth/session.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/fill_bar.dart';
import '../../../core/widgets/gradient_hero.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/readiness_ring.dart';
import '../../../core/widgets/rise.dart';
import '../../../core/widgets/status_chip.dart';
import '../../../domain/exact.dart';
import '../../course_home/domain/home.dart';
import '../../exam/data/exam_screens_data.dart';
import '../../papers/presentation/paper_text.dart';
import '../../result/presentation/result_screen.dart' show markText;
import '../data/progress_data.dart';
import '../domain/progress.dart';

/// Progress (FR-7.1–FR-7.4): readiness (an estimate) with its inputs, the weakest subject with a Practise button
/// (only after 10 answers in it), accuracy by subject, and each paper's mocks with the best and last mark. Every
/// number comes from the attempts stored on this phone; a new student sees the first step instead.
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
        Semantics(
          header: true,
          child: Text(
            view.course.course.title.of(language),
            style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        if (progress.isEmpty) ...[
          const Rise(child: _FirstStep()),
          const _LeaderboardLink(),
        ] else ...[
          Rise(child: _Readiness(progress)),
          const SizedBox(height: AppSpacing.lg),
          Rise(delay: Rise.stagger, child: _Weakest(progress.weakest)),
          const SizedBox(height: AppSpacing.lg),
          Rise(delay: Rise.stagger * 2, child: _Subjects(progress.activity.subjects)),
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

/// The estimate out of 100 on the ring ("—" before the first mock), always called an estimate, with what it is
/// made of, on the brand gradient.
class _Readiness extends StatelessWidget {
  const _Readiness(this.progress);

  final Progress progress;

  @override
  Widget build(BuildContext context) {
    final value = progress.readiness;
    // Built inside the hero, so the words take its white text theme.
    return GradientHero(
      key: const Key('readiness-hero'),
      child: Builder(
        builder: (context) {
          final l10n = context.l10n;
          final theme = Theme.of(context);
          final language = Localizations.localeOf(context).languageCode;
          final average = progress.recentAverage;
          final activity = progress.activity;
          final words = ExcludeSemantics(
            // The ring's own label says it in full.
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.homeReadinessLabel,
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
                Text(value == null ? l10n.homeReadinessEmpty : l10n.homeReadinessOutOf),
              ],
            ),
          );
          final shown = ReadinessRing(value);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_large(context)) ...[
                words,
                const SizedBox(height: AppSpacing.lg),
                Align(alignment: AlignmentDirectional.centerStart, child: shown),
              ] else
                Row(
                  children: [
                    Expanded(child: words),
                    const SizedBox(width: AppSpacing.lg),
                    shown,
                  ],
                ),
              const SizedBox(height: AppSpacing.lg),
              if (average != null)
                _HeroLine(
                  Icons.insights_rounded,
                  l10n.progressRecentAverage(
                    localDigits('${progress.averagedMocks}', language),
                    _percent(average, language),
                  ),
                ),
              _HeroLine(Icons.menu_book_rounded, l10n.progressCoverage(_percent(activity.coveragePercent, language))),
              _HeroLine(
                Icons.schedule_rounded,
                l10n.progressMinutes(localDigits('${activity.minutesLast7Days}', language)),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(l10n.progressReadinessNote, style: theme.textTheme.bodySmall),
            ],
          );
        },
      ),
    );
  }
}

/// One of the readiness inputs on the hero: an icon (decoration) and the words.
class _HeroLine extends StatelessWidget {
  const _HeroLine(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.xs),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: MediaQuery.textScalerOf(context).scale(18)),
        const SizedBox(width: AppSpacing.sm),
        Expanded(child: Text(text)),
      ],
    ),
  );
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
                    Text(
                      subjectName(names, s.subject, language),
                      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      l10n.progressSubjectLine(
                        _percent(s.percent!, language),
                        localDigits('${s.right}', language),
                        localDigits('${s.answered}', language),
                      ),
                      style: theme.textTheme.bodyMedium?.copyWith(color: brand.muted),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    FillBar(key: Key('progress-bar-${s.subject}'), value: s.right / s.answered),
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
