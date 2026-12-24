import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/course_api.dart';
import '../../../core/auth/session.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/notice.dart';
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
            FilledButton(
              onPressed: gone ? () => context.push(Routes.target) : () => ref.invalidate(progressProvider),
              child: Text(gone ? l10n.homeChooseTarget : l10n.tryAgain),
            ),
          ],
        ),
      ),
    );
  }
}

/// [value] with exactly one decimal (it is already rounded so), in [language]'s digits.
String _percent(Exact value, String language) => localDigits(value.format(1), language);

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
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        if (view.offline) ...[Notice(message: l10n.homeOffline), const SizedBox(height: AppSpacing.md)],
        Semantics(
          header: true,
          child: Text(view.course.course.title.of(language), style: theme.textTheme.headlineSmall),
        ),
        const SizedBox(height: AppSpacing.lg),
        if (progress.isEmpty) ...[
          const _FirstStep(),
          const _LeaderboardLink(),
        ] else ...[
          _Readiness(progress),
          const SizedBox(height: AppSpacing.lg),
          _Weakest(progress.weakest),
          const SizedBox(height: AppSpacing.xl),
          _Subjects(progress.activity.subjects),
          const SizedBox(height: AppSpacing.xl),
          _Mocks(progress),
          const SizedBox(height: AppSpacing.lg),
          const _LeaderboardLink(),
        ],
      ],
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
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Card(
        child: ListTile(
          minTileHeight: AppSizes.minTapTarget + AppSpacing.sm,
          leading: const Icon(Icons.leaderboard_outlined),
          title: Text(l10n.leaderboardOpen),
          subtitle: Text(l10n.leaderboardOpenBody),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push(Routes.leaderboard),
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
    final onCard = theme.colorScheme.onPrimaryContainer;
    return Card(
      color: theme.colorScheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(l10n.homeFirstStepTitle, style: theme.textTheme.titleLarge?.copyWith(color: onCard)),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(l10n.progressEmptyBody, style: theme.textTheme.bodyLarge?.copyWith(color: onCard)),
            const SizedBox(height: AppSpacing.md),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton(onPressed: () => context.go(Routes.papers), child: Text(l10n.practiceGoToPapers)),
            ),
          ],
        ),
      ),
    );
  }
}

/// The estimate out of 100 ("—" before the first mock), always called an estimate, with what it is made of.
class _Readiness extends StatelessWidget {
  const _Readiness(this.progress);

  final Progress progress;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final value = progress.readiness;
    final average = progress.recentAverage;
    final activity = progress.activity;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              container: true,
              label: value == null ? l10n.homeReadinessSemanticsNone : l10n.homeReadinessSemantics(value),
              child: ExcludeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.homeReadinessLabel, style: theme.textTheme.titleMedium),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.end,
                      spacing: AppSpacing.sm,
                      children: [
                        Text(
                          value == null ? '—' : NumberFormat.decimalPattern(locale).format(value),
                          style: theme.textTheme.displaySmall,
                        ),
                        if (value != null) Text(l10n.homeReadinessOutOf, style: theme.textTheme.bodyMedium),
                      ],
                    ),
                    if (value == null) Text(l10n.homeReadinessEmpty),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            if (average != null)
              Text(
                l10n.progressRecentAverage(
                  localDigits('${progress.averagedMocks}', language),
                  _percent(average, language),
                ),
              ),
            Text(l10n.progressCoverage(_percent(activity.coveragePercent, language))),
            Text(l10n.progressMinutes(localDigits('${activity.minutesLast7Days}', language))),
            const SizedBox(height: AppSpacing.sm),
            Text(l10n.progressReadinessNote, style: theme.textTheme.bodySmall),
          ],
        ),
      ),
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
    final onCard = theme.colorScheme.onSecondaryContainer;
    return Card(
      color: theme.colorScheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(l10n.progressWeakestTitle, style: theme.textTheme.titleLarge?.copyWith(color: onCard)),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              l10n.progressWeakestBody(
                name,
                _percent(weakest.percent!, language),
                localDigits('${weakest.answered}', language),
              ),
              style: theme.textTheme.bodyLarge?.copyWith(color: onCard),
            ),
            const SizedBox(height: AppSpacing.md),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton.icon(
                icon: const Icon(Icons.edit_note_outlined),
                onPressed: () => context.go(Routes.practiceIn(weakest.subject)),
                label: Text(l10n.progressPractise(name)),
              ),
            ),
          ],
        ),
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
    final language = Localizations.localeOf(context).languageCode;
    final names = ref.watch(subjectNamesProvider).value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(l10n.progressSubjectsTitle, style: theme.textTheme.titleMedium)),
        const SizedBox(height: AppSpacing.sm),
        if (subjects.isEmpty) Text(l10n.progressSubjectsNone),
        for (final s in subjects)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            child: MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(subjectName(names, s.subject, language), style: theme.textTheme.titleSmall),
                  Text(
                    l10n.progressSubjectLine(
                      _percent(s.percent!, language),
                      localDigits('${s.right}', language),
                      localDigits('${s.answered}', language),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  ExcludeSemantics(
                    child: LinearProgressIndicator(
                      value: s.right / s.answered,
                      minHeight: 8,
                      borderRadius: BorderRadius.circular(4),
                      backgroundColor: theme.colorScheme.surfaceContainerHighest,
                    ),
                  ),
                ],
              ),
            ),
          ),
        Text(l10n.progressSubjectsNote, style: theme.textTheme.bodySmall),
      ],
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
        Semantics(header: true, child: Text(l10n.progressMocksTitle, style: theme.textTheme.titleMedium)),
        const SizedBox(height: AppSpacing.xs),
        Text(progress.mockCount == 0 ? l10n.progressNoMocksYet : l10n.progressMockCount(progress.mockCount)),
        const SizedBox(height: AppSpacing.sm),
        for (final s in progress.sets) _SetCard(s),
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                listed == null ? l10n.progressPaperGone : paperName(context, listed),
                style: theme.textTheme.titleMedium,
              ),
            ),
            if (listed != null) Text(listed.language == 'bn' ? l10n.targetVersionBn : l10n.targetVersionEn),
            Text(l10n.progressMockCount(set.mockCount)),
            const SizedBox(height: AppSpacing.xs),
            Text(l10n.progressBest(_value(context, set.best, language))),
            Text(l10n.progressLast(_value(context, set.last, language))),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: () => context.push(Routes.result(set.last.attemptId)),
                child: Text(l10n.progressSeeLast),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
