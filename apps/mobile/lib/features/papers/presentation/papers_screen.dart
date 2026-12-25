import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/course_api.dart';
import '../../../core/db/bundle_revision.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/rise.dart';
import '../../../core/widgets/status_chip.dart';
import '../../../domain/exact.dart';
import '../../course_home/data/course_home_data.dart';
import '../../exam/data/exam_controller.dart';
import '../../exam/data/exam_screens_data.dart';
import '../../onboarding/data/target_controller.dart';
import '../data/catalog.dart';
import '../data/papers_repository.dart';
import '../domain/paper_rows.dart';
import 'paper_text.dart';

/// The chosen course's papers, with what is stored on this phone.
class PapersList {
  const PapersList({required this.course, required this.rows, required this.offline});

  final CourseSummary course;
  final List<PaperRow> rows;

  /// The stored course list, because course-service can't be reached.
  final bool offline;
}

/// Past papers for the chosen target. Throws what the papers repository throws.
final papersListProvider = FutureProvider.autoDispose<PapersList>((ref) async {
  // Every watch before the first await; then one load after the other, so a failure reaches the screen as itself.
  final target = ref.watch(targetProvider.future);
  final papers = ref.watch(papersRepositoryProvider);
  final source = ref.watch(courseActivitySourceProvider);
  // A mock handed in changes its paper's best score (results are stored with it).
  ref.watch(examControllerProvider.select(runningExamOf));
  // A paper downloaded or deleted (Downloads, F063) changes which rows say "Saved on this phone".
  ref.watch(bundleRevisionProvider);
  final courseId = await target;
  if (courseId == null) throw StateError('Past papers without a target'); // the router never shows it then
  final catalog = await papers.course(courseId);
  final stored = await papers.downloaded();
  final activity = await source.read(courseId, catalog.value.sets);
  return PapersList(
    course: catalog.value.course,
    rows: paperRows(catalog.value.sets, stored, activity.mocks),
    offline: catalog.offline,
  );
}, retry: (_, _) => null);

/// Past papers (FR-3.1, FR-3.2, FR-3.4): year, set label, language, counts, duration, negative marking, best score,
/// downloaded state, an "Updated" badge and the source line. Opening a paper is the start sheet's (F038).
class PapersScreen extends ConsumerWidget {
  const PapersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final list = ref.watch(papersListProvider);
    return Scaffold(
      appBar: AppTopBar(title: l10n.papersTitle),
      body: SafeArea(
        child: switch (list) {
          AsyncData(:final value) => RefreshIndicator(
            onRefresh: () => ref.refresh(papersListProvider.future),
            child: _List(value),
          ),
          AsyncError(:final error) => _Failed(error),
          _ => Center(
            child: Semantics(label: l10n.papersLoading, child: const CircularProgressIndicator()),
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
                CourseApiUnavailable() => l10n.papersLoadFailedOffline,
                _ => l10n.papersLoadFailed,
              },
              isError: true,
            ),
            const SizedBox(height: AppSpacing.lg),
            PillButton(
              label: gone ? l10n.homeChooseTarget : l10n.tryAgain,
              onPressed: gone ? () => context.push(Routes.target) : () => ref.invalidate(papersListProvider),
            ),
          ],
        ),
      ),
    );
  }
}

class _List extends StatelessWidget {
  const _List(this.list);

  final PapersList list;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final language = Localizations.localeOf(context).languageCode;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(), // pull to refresh even when the list is short
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        if (list.offline) ...[Notice(message: l10n.papersOffline), const SizedBox(height: AppSpacing.md)],
        Semantics(header: true, child: Text(list.course.title.of(language), style: theme.textTheme.titleLarge)),
        const SizedBox(height: AppSpacing.xs),
        Text(
          l10n.targetPaperCount(list.rows.length),
          style: theme.textTheme.bodyMedium?.copyWith(color: BrandColors.of(context).muted),
        ),
        const SizedBox(height: AppSpacing.lg),
        if (list.rows.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
            child: Text(l10n.papersNone, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
          ),
        for (final (i, row) in list.rows.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: Rise(
              delay: Rise.stagger * i,
              child: _PaperCard(row, list.course, showUpdated: !list.offline),
            ),
          ),
      ],
    );
  }
}

class _PaperCard extends StatelessWidget {
  const _PaperCard(this.row, this.course, {required this.showUpdated});

  final PaperRow row;
  final CourseSummary course;

  /// Not on a stored list shown offline: it may be older than a paper downloaded since, and claim a newer version
  /// that the phone already has.
  final bool showUpdated;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final set = row.set;
    final year = set.yearLabel.of(language);
    final name = paperName(context, set);
    final negative = row.negativeMarking;
    final best = row.best;
    final counts = [
      if (set.ranked) l10n.papersRankedNote,
      l10n.homePaperFacts(set.questionCount, set.durationMin),
      if (set.heldCount > 0) l10n.papersHeld(set.heldCount),
      if (set.bonusCount > 0) l10n.papersBonus(set.bonusCount),
    ];
    final twin = set.twinNoteCode == null ? null : (set.language == 'bn' ? l10n.papersTwinEn : l10n.papersTwinBn);
    final brand = BrandColors.of(context);
    final quiet = theme.textTheme.bodyMedium?.copyWith(color: brand.muted);
    final updated = showUpdated && row.updated;
    return AppCard(
      onTap: () => context.push(Routes.startPaper(set.noteCode)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(name, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                    ),
                    if (set.ranked)
                      // The note under the name says it in full for screen readers.
                      ExcludeSemantics(
                        child: StatusChip(
                          label: l10n.papersRanked,
                          icon: Icons.military_tech_rounded,
                          tone: ChipTone.warning,
                        ),
                      ),
                    if (updated)
                      // The note under the facts says it in full for screen readers.
                      ExcludeSemantics(
                        child: StatusChip(
                          label: l10n.papersUpdated,
                          icon: Icons.new_releases_rounded,
                          tone: ChipTone.brand,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              ExcludeSemantics(
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(shape: BoxShape.circle, gradient: brand.heroGradient),
                  child: const Icon(Icons.arrow_forward_rounded, size: 18, color: Colors.white),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(set.language == 'bn' ? l10n.targetVersionBn : l10n.targetVersionEn, style: quiet),
          for (final line in counts) Text(line, style: quiet),
          // Always readable: SetSummary refuses any other negative mark.
          if (negative != null)
            Text(
              negative == Exact.zero ? l10n.papersNoNegative : l10n.papersNegative(shortDecimal(negative, language)),
              style: quiet,
            ),
          if (twin != null) Text(twin, style: quiet),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              StatusChip(
                icon: best == null ? Icons.remove : Icons.emoji_events_rounded,
                tone: best == null ? ChipTone.neutral : ChipTone.success,
                label: best == null
                    ? l10n.papersNotTaken
                    : l10n.papersBest(localDigits(best.halfUp(1).format(1), language)),
              ),
              // A ranked mock is started on course-service (F050): a stored copy (without answers) can't start it.
              if (set.ranked)
                StatusChip(icon: Icons.wifi_rounded, tone: ChipTone.neutral, label: l10n.papersRankedOnline)
              else
                StatusChip(
                  icon: row.downloaded ? Icons.offline_pin_rounded : Icons.cloud_download_outlined,
                  tone: row.downloaded ? ChipTone.brand : ChipTone.neutral,
                  label: row.downloaded
                      ? l10n.papersDownloaded
                      : (showUpdated ? l10n.papersNotDownloaded : l10n.papersNeedsInternet),
                ),
            ],
          ),
          if (updated) _Fact(icon: Icons.update, text: l10n.papersUpdatedNote),
          const SizedBox(height: AppSpacing.md),
          Text(
            l10n.papersSource(course.title.of(language), year),
            style: theme.textTheme.bodySmall?.copyWith(color: brand.muted),
          ),
        ],
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.xs),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Grows with the text, so it still reads as a sign next to large text (the phone check at 2.0).
        ExcludeSemantics(child: Icon(icon, size: MediaQuery.textScalerOf(context).scale(20))),
        const SizedBox(width: AppSpacing.sm),
        Expanded(child: Text(text)),
      ],
    ),
  );
}
