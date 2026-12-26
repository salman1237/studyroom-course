import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/course_api.dart';
import '../../../core/db/bundle_revision.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../l10n/generated/app_localizations.dart';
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
import '../data/saved_papers.dart';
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
  // A mock started or handed in changes its paper's badge and best score (results are stored with it).
  final running = ref.watch(examControllerProvider.select(runningExamOf));
  // A paper downloaded or deleted (Downloads, F063) changes which rows say "Saved on this phone".
  ref.watch(bundleRevisionProvider);
  final courseId = await target;
  if (courseId == null) throw StateError('Past papers without a target'); // the router never shows it then
  final catalog = await papers.course(courseId);
  final stored = await papers.downloaded();
  final activity = await source.read(courseId, catalog.value.sets);
  return PapersList(
    course: catalog.value.course,
    rows: paperRows(catalog.value.sets, stored, activity.mocks, running: running?.noteCode),
    offline: catalog.offline,
  );
}, retry: (_, _) => null);

/// Past papers (FR-3.1, FR-3.2, FR-3.4): year, set label, language, counts, duration, negative marking, best score,
/// downloaded state, an "Updated" badge and the source line; search, chips and sort (F093). A row opens the paper's
/// details (F093), whose Start opens the start sheet (F038).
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
          // Read again (pull to refresh, a paper downloaded, a mock started or handed in): the list stays on screen
          // meanwhile, so the search, chip and sort the student set are kept.
          AsyncValue(:final value?) when !list.hasError => RefreshIndicator(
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

class _List extends ConsumerStatefulWidget {
  const _List(this.list);

  final PapersList list;

  @override
  ConsumerState<_List> createState() => _ListState();
}

/// F093: search, the decade and Bookmarks chips and the sort order narrow and order the rows on this screen only (kept
/// while it is open, not stored).
class _ListState extends ConsumerState<_List> {
  final _search = TextEditingController();
  PaperFilter _filter = const AllPapers();
  PaperSort _sort = PaperSort.newest;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _showAll() => setState(() {
    _search.clear();
    _filter = const AllPapers();
  });

  /// What the student can read on a row, in both languages, so a search in either finds it: the paper's name, its
  /// academic year, set label and version (the version's words from both ARB files).
  String _words(PaperRow row) {
    final set = row.set;
    return [
      set.yearLabel.en,
      set.yearLabel.bn,
      set.academicYear,
      ?set.setLabel,
      paperName(context, set),
      for (final l10n in _bothLanguages) set.language == 'bn' ? l10n.targetVersionBn : l10n.targetVersionEn,
    ].join(' ');
  }

  @override
  Widget build(BuildContext context) {
    final list = widget.list;
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final saved = ref.watch(savedPapersProvider).value ?? const <String>{};
    final decades = decadesOf(list.rows);
    // A decade chip that is no longer offered (the list changed) shows every paper.
    final filter = switch (_filter) {
      DecadePapers(:final decade) when !decades.contains(decade) => const AllPapers(),
      final f => f,
    };
    final rows = visiblePapers(
      list.rows,
      filter: filter,
      saved: saved,
      query: _search.text,
      words: _words,
      sort: _sort,
    );
    final narrowed = filter != const AllPapers() || _search.text.trim().isNotEmpty;
    final muted = BrandColors.of(context).muted;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(), // pull to refresh even when the list is short
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        if (list.offline) ...[Notice(message: l10n.papersOffline), const SizedBox(height: AppSpacing.md)],
        Semantics(header: true, child: Text(list.course.title.of(language), style: theme.textTheme.titleLarge)),
        const SizedBox(height: AppSpacing.xs),
        Text(l10n.targetPaperCount(list.rows.length), style: theme.textTheme.bodyMedium?.copyWith(color: muted)),
        if (list.rows.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.lg),
          TextField(
            key: const Key('papers-search'),
            controller: _search,
            onChanged: (_) => setState(() {}),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: l10n.papersSearchHint,
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: l10n.papersSearchClear,
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => setState(_search.clear),
                    ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              _FilterChip(
                key: const Key('papers-filter-all'),
                label: l10n.papersFilterAll,
                selected: filter is AllPapers,
                onSelected: () => setState(() => _filter = const AllPapers()),
              ),
              for (final decade in decades)
                _FilterChip(
                  key: Key('papers-filter-$decade'),
                  label: l10n.papersDecade(localDigits('$decade', language)),
                  selected: filter == DecadePapers(decade),
                  onSelected: () => setState(() => _filter = DecadePapers(decade)),
                ),
              _FilterChip(
                key: const Key('papers-filter-bookmarks'),
                label: l10n.papersFilterBookmarks,
                icon: Icons.bookmark_rounded,
                selected: filter is SavedPapers,
                onSelected: () => setState(() => _filter = const SavedPapers()),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          // Side by side when both fit, the sort under the count at a large text size.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.sm,
            children: [
              Semantics(
                liveRegion: true,
                child: Text(
                  l10n.papersShown(rows.length, list.rows.length),
                  style: theme.textTheme.bodyMedium?.copyWith(color: muted),
                ),
              ),
              PopupMenuButton<PaperSort>(
                key: const Key('papers-sort'),
                tooltip: l10n.papersSortTooltip,
                initialValue: _sort,
                onSelected: (sort) => setState(() => _sort = sort),
                itemBuilder: (context) => [
                  for (final sort in PaperSort.values)
                    CheckedPopupMenuItem(value: sort, checked: sort == _sort, child: Text(_sortLabel(l10n, sort))),
                ],
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: AppSizes.minTapTarget),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.swap_vert_rounded, color: theme.colorScheme.primary),
                        const SizedBox(width: AppSpacing.xs),
                        Flexible(
                          child: Text(
                            _sortLabel(l10n, _sort),
                            style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.primary),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        if (list.rows.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
            child: Text(l10n.papersNone, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
          )
        else if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
            child: Column(
              children: [
                Text(
                  filter is SavedPapers && saved.isEmpty ? l10n.papersNoBookmarks : l10n.papersNoMatch,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge,
                ),
                if (narrowed) ...[
                  const SizedBox(height: AppSpacing.md),
                  PillButton(
                    key: const Key('papers-show-all'),
                    label: l10n.papersShowAll,
                    expand: false,
                    tone: PillTone.secondary,
                    onPressed: _showAll,
                  ),
                ],
              ],
            ),
          ),
        for (final (i, row) in rows.indexed)
          Padding(
            key: ValueKey(row.set.noteCode),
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

/// The app's strings in English and in Bangla, whichever language is shown.
final _bothLanguages = [lookupAppLocalizations(const Locale('en')), lookupAppLocalizations(const Locale('bn'))];

String _sortLabel(AppLocalizations l10n, PaperSort sort) => switch (sort) {
  PaperSort.newest => l10n.papersSortNewest,
  PaperSort.oldest => l10n.papersSortOldest,
};

class _FilterChip extends StatelessWidget {
  const _FilterChip({required this.label, required this.selected, required this.onSelected, this.icon, super.key});

  final String label;
  final bool selected;
  final VoidCallback onSelected;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => ChoiceChip(
    label: Text(label),
    avatar: icon == null || selected ? null : Icon(icon, size: 18),
    selected: selected,
    onSelected: (_) => onSelected(),
    materialTapTargetSize: MaterialTapTargetSize.padded, // at least 48 dp tall to tap
  );
}

/// The academic year in a tinted square ("2025" over "–26"): decoration, the card's name says it. Left out at a large
/// text size, where the words need the room.
class _YearBlock extends StatelessWidget {
  const _YearBlock(this.academicYear);

  final String academicYear;

  @override
  Widget build(BuildContext context) {
    final match = RegExp(r'^(\d{4})-(\d{2,4})$').firstMatch(academicYear.trim());
    if (match == null) return const SizedBox.shrink();
    final language = Localizations.localeOf(context).languageCode;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsetsDirectional.only(end: AppSpacing.md),
        child: SizedBox(
          width: 60,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm, horizontal: AppSpacing.xs),
              child: MediaQuery.withNoTextScaling(
                child: Column(
                  children: [
                    Text(
                      localDigits(match.group(1)!, language),
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: scheme.primary),
                    ),
                    Text(
                      '–${localDigits(match.group(2)!, language)}',
                      style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w700, color: scheme.primary),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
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
      onTap: () => context.push(Routes.paper(set.noteCode)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (MediaQuery.textScalerOf(context).scale(1) < 1.6) _YearBlock(set.academicYear),
          Expanded(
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
                            child: Text(
                              name,
                              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                            ),
                          ),
                          if (row.status == PaperStatus.inProgress)
                            StatusChip(
                              label: l10n.papersStatusInProgress,
                              icon: Icons.play_circle_rounded,
                              tone: ChipTone.brand,
                            ),
                          if (row.status == PaperStatus.done)
                            StatusChip(
                              label: l10n.papersStatusDone,
                              icon: Icons.check_circle_rounded,
                              tone: ChipTone.success,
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
                    negative == Exact.zero
                        ? l10n.papersNoNegative
                        : l10n.papersNegative(shortDecimal(negative, language)),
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
