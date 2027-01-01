import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../bank/presentation/bank_target_screens.dart';
import '../../onboarding/data/target_controller.dart';
import '../../../app/routes.dart';
import '../../../app/theme/icons.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/course_api.dart';
import '../../../core/auth/session.dart';
import '../../../core/bubbles/bubble_field.dart';
import '../../../core/bubbles/bubble_glyphs.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/subjects/subject_badge.dart';
import '../../../core/subjects/subject_look.dart';
import '../../../core/widgets/bubble_message.dart';
import '../../../core/widgets/figure_row.dart';
import '../../../core/widgets/fill_bar.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/round_icon_button.dart';
import '../../../core/widgets/sheet_hero.dart';
import '../../../core/widgets/sheet_page.dart';
import '../../../core/widgets/status_chip.dart';
import '../../../core/widgets/tab_title.dart';
import '../../../domain/exact.dart';
import '../../course_home/domain/home.dart';
import '../../exam/data/exam_screens_data.dart';
import '../../papers/presentation/paper_text.dart';
import '../../reminders/data/streak_data.dart';
import '../../result/presentation/result_screen.dart' show markText;
import '../data/progress_data.dart';
import '../domain/progress.dart';
import 'answer_calendar.dart';

/// Progress (FR-7.1–FR-7.4; Redesign 3.0, F109): readiness (an estimate) in bubbles on the student's sheet with its
/// three inputs, the weakest subject to practise (only after 10 answers in it), seven weeks of answers as a calendar
/// with the streak, the mocks with each paper's best and last mark, and every subject's share right. Every number comes
/// from the attempts stored on this phone; a new student sees the first step instead.
class ProgressScreen extends ConsumerWidget {
  const ProgressScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(bankTargetProvider) case final code?) return BankProgress(code); // F114
    final l10n = context.l10n;
    final view = ref.watch(progressProvider);
    return Scaffold(
      body: switch (view) {
        AsyncData(:final value) => SheetPage(child: _Progress(value)),
        AsyncError(:final error) => TabFrame(title: l10n.progressTitle, child: _Failed(error)),
        _ => TabFrame(
          title: l10n.progressTitle,
          child: Center(
            child: Semantics(label: l10n.progressLoading, child: const CircularProgressIndicator()),
          ),
        ),
      },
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
        child: BubbleMessage(
          picture: error is CourseApiUnavailable ? BubblePictures.cloud : BubblePictures.cross,
          announce: true,
          title: switch (error) {
            CourseApiNotFound() => l10n.homeTargetGone,
            CourseApiUnavailable() => l10n.homeLoadFailedOffline,
            _ => l10n.homeLoadFailed,
          },
          action: PillButton(
            label: gone ? l10n.homeChooseTarget : l10n.tryAgain,
            expand: false,
            onPressed: gone ? () => context.push(Routes.target) : () => ref.invalidate(progressProvider),
          ),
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
    final progress = view.progress;
    return ListView(
      padding: const EdgeInsets.only(bottom: AppSpacing.xl),
      children: [
        _Hero(view),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (view.offline) ...[Notice(message: l10n.homeOffline), const SizedBox(height: AppSpacing.lg)],
              if (!progress.isEmpty) ...[
                _Inputs(progress),
                const SizedBox(height: 30),
                _Weakest(progress.weakest),
                const SizedBox(height: 30),
                const _WeeksHeading(),
                const SizedBox(height: AppSpacing.md),
                AnswerCalendar(progress.activity.answeredBy),
                const SizedBox(height: 30),
                _Mocks(progress),
                const SizedBox(height: 30),
                _Subjects(progress.activity.subjects),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// The sheet: the title with the leaderboard's button (FR-8.1, signed in only), the estimate out of 100 in bubbles,
/// always called an estimate; before the first mock an empty sheet, and before any answer the first step (FR-7.4).
class _Hero extends ConsumerWidget {
  const _Hero(this.view);

  final ProgressView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final language = Localizations.localeOf(context).languageCode;
    final progress = view.progress;
    final value = progress.readiness;
    final signedIn = ref.watch(sessionProvider).value is SignedIn;
    return SheetHero(
      key: const Key('readiness-card'),
      borderRadius: BorderRadius.zero,
      padding: const EdgeInsets.only(bottom: AppSpacing.xl),
      child: Builder(
        builder: (context) {
          final text = Theme.of(context).textTheme;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, AppSpacing.sm, 14, AppSpacing.sm),
                child: TabTitle(
                  l10n.progressTitle,
                  trailing: [
                    if (signedIn)
                      RoundIconButton(
                        key: const Key('leaderboard-link'),
                        icon: AppIcons.trophy,
                        tooltip: l10n.leaderboardOpen,
                        ground: Colors.white.withValues(
                          alpha: Theme.of(context).brightness == Brightness.dark ? 0.12 : 0.55,
                        ),
                        onPressed: () => context.push(Routes.leaderboard),
                      ),
                  ],
                ),
              ),
              BubbleField(
                writeBubbles(value == null ? '' : localDigits('$value', language), width: 20),
                margin: 1,
                marks: true,
                animate: true,
                semanticLabel: value == null ? l10n.homeReadinessSemanticsNone : l10n.homeReadinessSemantics(value),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      progress.isEmpty
                          ? l10n.progressSheetFills
                          : value == null
                          ? l10n.homeReadinessEmpty
                          : l10n.progressReady,
                      style: text.displaySmall,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      progress.isEmpty ? l10n.progressEmptyBody : l10n.progressReadinessNote,
                      style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w500),
                    ),
                    if (progress.isEmpty) ...[
                      const SizedBox(height: 18),
                      PillButton(
                        label: l10n.progressFirstMock,
                        tone: PillTone.ink,
                        onPressed: () => context.go(Routes.papers),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// What the estimate is made of: the average of the last mocks ("–" before one), the questions right at least once,
/// the minutes of the last 7 days.
class _Inputs extends StatelessWidget {
  const _Inputs(this.progress);

  final Progress progress;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final language = Localizations.localeOf(context).languageCode;
    final average = progress.recentAverage;
    return FigureRow(key: const Key('readiness-inputs'), [
      if (average != null)
        Figure(
          value: l10n.practicePercent(_percent(average, language)),
          label: l10n.progressAverageShort(progress.averagedMocks),
        ),
      Figure(
        value: l10n.practicePercent(_percent(progress.activity.coveragePercent, language)),
        label: l10n.progressCoverageShort,
      ),
      Figure(value: localDigits('${progress.activity.minutesLast7Days}', language), label: l10n.progressMinutesShort),
    ]);
  }
}

/// FR-7.3: the weakest subject on its own colour, named only after [weakestMinAnswers] answers in it; a tap practises
/// it.
class _Weakest extends ConsumerWidget {
  const _Weakest(this.weakest);

  final SubjectTally? weakest;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final language = Localizations.localeOf(context).languageCode;
    final weakest = this.weakest;
    if (weakest == null) {
      return Notice(message: l10n.progressWeakestNotYet(localDigits('$weakestMinAnswers', language)));
    }
    final brand = BrandColors.of(context);
    final look = SubjectLook.of(weakest.subject);
    final colors = look.colors(context);
    void practise() => context.go(Routes.practiceIn(weakest.subject));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(l10n.progressWeakestTitle, style: text.titleLarge)),
        const SizedBox(height: AppSpacing.md),
        MergeSemantics(
          child: Semantics(
            button: true,
            child: Material(
              key: const Key('weakest-card'),
              color: colors.soft,
              borderRadius: BorderRadius.circular(28),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: practise,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 92,
                        child: BubbleField(
                          placeBubbles(look.picture, 12, 11),
                          on: colors.fill,
                          second: brand.ink,
                          ring: colors.fill.withValues(alpha: 0.26),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.lg),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              subjectName(ref.watch(subjectNamesProvider).value, weakest.subject, language),
                              style: text.headlineSmall,
                            ),
                            Text(
                              l10n.progressWeakestLine(
                                _percent(weakest.percent!, language),
                                localDigits('${weakest.answered}', language),
                              ),
                              style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Container(
                        width: AppSizes.minTapTarget,
                        height: AppSizes.minTapTarget,
                        decoration: BoxDecoration(shape: BoxShape.circle, color: colors.text),
                        child: Icon(AppIcons.arrowForward, color: brand.ground, size: 22),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// "7 weeks", with the study streak (F059) once there is one; nothing while it is 0 or can't be read.
class _WeeksHeading extends ConsumerWidget {
  const _WeeksHeading();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final days = ref.watch(streakProvider).value?.days ?? 0;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.md,
      children: [
        Semantics(header: true, child: Text(l10n.progressSevenWeeks, style: Theme.of(context).textTheme.titleLarge)),
        if (days > 0)
          StatusChip(
            key: const Key('progress-streak'),
            label: l10n.streakDays(days),
            icon: AppIcons.streak,
            tone: ChipTone.warning,
          ),
      ],
    );
  }
}

/// Every subject's share right; a tap practises it.
class _Subjects extends ConsumerWidget {
  const _Subjects(this.subjects);

  final List<SubjectTally> subjects;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final muted = BrandColors.of(context).muted;
    final language = Localizations.localeOf(context).languageCode;
    final names = ref.watch(subjectNamesProvider).value;
    return Column(
      key: const Key('subjects-card'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(l10n.progressSubjectsTitle, style: text.titleLarge)),
        const SizedBox(height: AppSpacing.xs),
        if (subjects.isEmpty) Text(l10n.progressSubjectsNone, style: text.bodyLarge),
        for (final s in subjects)
          MergeSemantics(
            child: Semantics(
              button: true,
              child: InkWell(
                onTap: () => context.go(Routes.practiceIn(s.subject)),
                borderRadius: BorderRadius.circular(18),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  child: Row(
                    children: [
                      SubjectBadge(s.subject),
                      const SizedBox(width: 13),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              spacing: AppSpacing.sm,
                              children: [
                                Text(subjectName(names, s.subject, language), style: text.titleMedium),
                                Text(
                                  l10n.practicePercent(_percent(s.percent!, language)),
                                  key: Key('progress-percent-${s.subject}'),
                                  style: text.titleMedium,
                                ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            FillBar(
                              key: Key('progress-bar-${s.subject}'),
                              value: s.right / s.answered,
                              color: SubjectLook.of(s.subject).colors(context).fill,
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              l10n.progressSubjectCounts(s.right, s.answered),
                              style: text.bodySmall?.copyWith(color: muted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        const SizedBox(height: AppSpacing.xs),
        Text(l10n.progressSubjectsNote, style: text.bodySmall?.copyWith(color: muted)),
      ],
    );
  }
}

/// The mocks: the last ones side by side in bubbles, then each paper with its best and last mark; a tap opens the last
/// result.
class _Mocks extends StatelessWidget {
  const _Mocks(this.progress);

  final Progress progress;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final muted = BrandColors.of(context).muted;
    final language = Localizations.localeOf(context).languageCode;
    final ordered = oldestFirst(progress.activity.mocks);
    final recent = ordered.skip(ordered.length > MocksChart.shown ? ordered.length - MocksChart.shown : 0);
    final percents = [for (final m in recent) shownPercent(m.percent).halfUp(1).format(1)];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.md,
          children: [
            Semantics(header: true, child: Text(l10n.progressMocksTitle, style: text.titleLarge)),
            if (progress.mockCount > 0)
              Text(l10n.progressMockCount(progress.mockCount), style: text.bodyMedium?.copyWith(color: muted)),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        if (progress.mockCount == 0)
          Text(l10n.progressNoMocksYet, style: text.bodyLarge?.copyWith(color: muted))
        else ...[
          MocksChart(
            key: const Key('mocks-chart'),
            percents: [for (final p in percents) double.parse(p)], // only to draw, never shown or compared
            semanticLabel: l10n.progressMocksChart(
              localDigits('${percents.length}', language),
              percents.map((p) => l10n.practicePercent(localDigits(p, language))).join(', '),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final s in progress.sets) _SetRow(s),
        ],
      ],
    );
  }
}

class _SetRow extends StatelessWidget {
  const _SetRow(this.set);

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
    final text = Theme.of(context).textTheme;
    final brand = BrandColors.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final listed = set.set;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: brand.border)),
      ),
      child: MergeSemantics(
        child: Semantics(
          button: true,
          hint: l10n.progressSeeLast,
          child: InkWell(
            key: ValueKey('progress-set-${set.noteCode}'),
            onTap: () => context.push(Routes.result(set.last.attemptId)),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          listed == null ? l10n.progressPaperGone : paperName(context, listed),
                          style: text.titleMedium,
                        ),
                        Text(
                          [
                            if (listed != null) listed.language == 'bn' ? l10n.targetVersionBn : l10n.targetVersionEn,
                            l10n.progressMockCount(set.mockCount),
                          ].join(' · '),
                          style: text.bodyMedium?.copyWith(color: brand.muted),
                        ),
                        Text(l10n.progressBest(_value(context, set.best, language)), style: text.bodyMedium),
                        Text(l10n.progressLast(_value(context, set.last, language)), style: text.bodyMedium),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Icon(AppIcons.chevronRight, color: brand.muted),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
