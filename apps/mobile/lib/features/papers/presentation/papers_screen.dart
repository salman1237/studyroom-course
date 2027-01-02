import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../bank/presentation/bank_target_screens.dart';
import '../../../app/routes.dart';
import '../../../app/theme/icons.dart';
import '../../../app/theme/sheet.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/course_api.dart';
import '../../../core/bubbles/bubble_glyphs.dart';
import '../../../core/db/bundle_revision.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/bubble_message.dart';
import '../../../core/widgets/choice_row.dart';
import '../../../core/widgets/filter_pill.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/round_icon_button.dart';
import '../../../core/widgets/sheet_hero.dart';
import '../../../core/widgets/tab_title.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../course_home/data/course_home_data.dart';
import '../../exam/data/exam_controller.dart';
import '../../exam/data/exam_screens_data.dart';
import '../../onboarding/data/target_controller.dart';
import '../data/catalog.dart';
import '../data/papers_repository.dart';
import '../data/saved_papers.dart';
import '../domain/paper_rows.dart';
import 'paper_cover.dart';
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
  final courseId = courseIdOf(await target);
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

/// Past papers (FR-3.1, FR-3.2) as a shelf of covers (Redesign 3.0, F109): each with its year in bubbles, its set,
/// size, best score or that its mock runs, its bookmark, and whether it is on this phone; search, chips and sort (F093).
/// A cover opens the paper's page, which has the rest (its marking, held questions, twin and the common note).
class PapersScreen extends ConsumerWidget {
  const PapersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(bankTargetProvider) case final code?) return BankPapers(code); // F114
    final l10n = context.l10n;
    final list = ref.watch(papersListProvider);
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: switch (list) {
          // Read again (pull to refresh, a paper downloaded, a mock started or handed in): the list stays on screen
          // meanwhile, so the search, chip and sort the student set are kept.
          AsyncValue(:final value?) when !list.hasError => RefreshIndicator(
            onRefresh: () => ref.refresh(papersListProvider.future),
            child: _List(value),
          ),
          AsyncError(:final error) => _headed(l10n.papersTitle, _Failed(error)),
          _ => _headed(
            l10n.papersTitle,
            Center(
              child: Semantics(label: l10n.papersLoading, child: const CircularProgressIndicator()),
            ),
          ),
        },
      ),
    );
  }
}

/// The tab's title over what stands in for the list.
Widget _headed(String title, Widget child) => Column(
  children: [
    Padding(padding: const EdgeInsets.fromLTRB(20, AppSpacing.sm, 20, 0), child: TabTitle(title)),
    Expanded(child: child),
  ],
);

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
            CourseApiUnavailable() => l10n.papersLoadFailedOffline,
            _ => l10n.papersLoadFailed,
          },
          action: PillButton(
            label: gone ? l10n.homeChooseTarget : l10n.tryAgain,
            expand: false,
            onPressed: gone ? () => context.push(Routes.target) : () => ref.invalidate(papersListProvider),
          ),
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
  bool _searching = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _showAll() => setState(() {
    _search.clear();
    _filter = const AllPapers();
  });

  Future<void> _chooseSort() async {
    final l10n = context.l10n;
    final picked = await showModalBottomSheet<PaperSort>(
      context: context,
      isScrollControlled: true, // large text
      useRootNavigator: true, // over the tabs
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(l10n.papersSortTitle, style: Theme.of(context).textTheme.headlineMedium),
              ),
              const SizedBox(height: AppSpacing.sm),
              for (final sort in PaperSort.values)
                ChoiceRow(
                  label: _sortLabel(l10n, sort),
                  selected: sort == _sort,
                  onTap: () => Navigator.of(context).pop(sort),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked != null && mounted) setState(() => _sort = picked);
  }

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
    final order = {for (final (i, row) in list.rows.indexed) row.set.noteCode: i};
    const side = 20.0;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(), // pull to refresh even when the list is short
      padding: const EdgeInsets.fromLTRB(side, AppSpacing.sm, side, AppSpacing.xl),
      children: [
        TabTitle(
          l10n.papersTitle,
          trailing: [
            if (list.rows.isNotEmpty) ...[
              RoundIconButton(
                key: const Key('papers-search-open'),
                icon: _searching ? AppIcons.close : AppIcons.search,
                tooltip: _searching ? l10n.papersSearchClear : l10n.papersSearchOpen,
                onPressed: () => setState(() {
                  _searching = !_searching;
                  if (!_searching) _search.clear();
                }),
              ),
              const SizedBox(width: AppSpacing.xs),
              RoundIconButton(
                key: const Key('papers-sort'),
                icon: AppIcons.sort,
                tooltip: '${l10n.papersSortTooltip}: ${_sortLabel(l10n, _sort)}',
                onPressed: _chooseSort,
              ),
            ],
          ],
        ),
        if (list.offline) ...[const SizedBox(height: AppSpacing.md), Notice(message: l10n.papersOffline)],
        if (list.rows.isNotEmpty) ...[
          if (_searching) ...[
            const SizedBox(height: AppSpacing.md),
            TextField(
              key: const Key('papers-search'),
              controller: _search,
              autofocus: true,
              onChanged: (_) => setState(() {}),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(hintText: l10n.papersSearchHint, prefixIcon: const Icon(AppIcons.search)),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              FilterPill(
                key: const Key('papers-filter-all'),
                label: l10n.papersFilterAll,
                selected: filter is AllPapers,
                onSelected: () => setState(() => _filter = const AllPapers()),
              ),
              for (final decade in decades)
                FilterPill(
                  key: Key('papers-filter-$decade'),
                  label: l10n.papersDecade(localDigits('$decade', language)),
                  selected: filter == DecadePapers(decade),
                  onSelected: () => setState(() => _filter = DecadePapers(decade)),
                ),
              FilterPill(
                key: const Key('papers-filter-bookmarks'),
                label: l10n.papersFilterBookmarks,
                icon: AppIcons.bookmark,
                selected: filter is SavedPapers,
                onSelected: () => setState(() => _filter = const SavedPapers()),
              ),
            ],
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        Semantics(
          liveRegion: true,
          child: Text(
            l10n.papersCount(list.course.title.of(language), rows.length),
            style: theme.textTheme.bodyMedium?.copyWith(color: muted),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        if (list.rows.isEmpty)
          BubbleMessage(picture: BubblePictures.search, title: l10n.papersNone)
        else if (rows.isEmpty)
          BubbleMessage(
            picture: filter is SavedPapers && saved.isEmpty ? BubblePictures.bookmark : BubblePictures.search,
            title: filter is SavedPapers && saved.isEmpty ? l10n.papersNoBookmarksTitle : l10n.papersNoMatchTitle,
            body: filter is SavedPapers && saved.isEmpty ? l10n.papersNoBookmarks : l10n.papersNoMatch,
            action: narrowed
                ? PillButton(
                    key: const Key('papers-show-all'),
                    label: l10n.papersShowAll,
                    expand: false,
                    tone: PillTone.secondary,
                    onPressed: _showAll,
                  )
                : null,
          )
        else
          _Shelf([
            for (final row in rows)
              _Cover(
                row,
                key: ValueKey(row.set.noteCode),
                index: order[row.set.noteCode]!,
                kept: saved.contains(row.set.noteCode),
                fresh: !list.offline,
              ),
          ]),
      ],
    );
  }
}

/// Two covers across, one with large text, more on a wide screen; rows as tall as their tallest cover.
class _Shelf extends StatelessWidget {
  const _Shelf(this.covers);

  final List<Widget> covers;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(1);
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 14.0;
        final columns = (constraints.maxWidth / (150 * scale.clamp(1.0, 2.0))).floor().clamp(1, 4);
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: 22,
          children: [for (final cover in covers) SizedBox(width: width, child: cover)],
        );
      },
    );
  }
}

/// The app's strings in English and in Bangla, whichever language is shown.
final _bothLanguages = [lookupAppLocalizations(const Locale('en')), lookupAppLocalizations(const Locale('bn'))];

String _sortLabel(AppLocalizations l10n, PaperSort sort) => switch (sort) {
  PaperSort.newest => l10n.papersSortNewest,
  PaperSort.oldest => l10n.papersSortOldest,
};

/// One paper: its cover, name and size. TalkBack hears it as one button with everything the cover shows.
class _Cover extends StatelessWidget {
  const _Cover(this.row, {required this.index, required this.kept, required this.fresh, super.key});

  final PaperRow row;

  /// Its place among the course's papers, newest first: its cover's colour, the same on its own page.
  final int index;
  final bool kept;

  /// Not a stored list shown offline: such a list may be older than a paper downloaded since, and claim a newer
  /// version that the phone already has.
  final bool fresh;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final brand = BrandColors.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final set = row.set;
    final percent = switch (row.best) {
      final best? => localDigits(best.halfUp(1).format(1), language),
      null => null,
    };
    final updated = fresh && row.updated;
    final facts = l10n.homePaperFacts(set.questionCount, set.durationMin);
    // A ranked mock is started on course-service (F050): a stored copy (without answers) can't start it.
    final (IconData icon, String stored) = switch (row) {
      _ when set.ranked => (AppIcons.wifi, l10n.papersRankedOnline),
      _ when updated => (AppIcons.history, l10n.papersUpdatedNote),
      PaperRow(downloaded: true) => (AppIcons.downloaded, l10n.papersDownloaded),
      _ => (AppIcons.download, fresh ? l10n.papersNotDownloaded : l10n.papersNeedsInternet),
    };
    final spoken = [
      paperName(context, set),
      set.language == 'bn' ? l10n.targetVersionBn : l10n.targetVersionEn,
      facts,
      if (row.status == PaperStatus.inProgress) l10n.papersStatusInProgress,
      if (percent != null) l10n.papersBest(percent) else l10n.papersNotTaken,
      if (set.ranked) l10n.papersRankedNote,
      if (kept) l10n.papersFilterBookmarks,
      stored,
    ].join(', ');
    void open() => context.push(Routes.paper(set.noteCode));
    return Semantics(
      container: true,
      button: true,
      label: spoken,
      onTap: open,
      excludeSemantics: true,
      child: InkWell(
        onTap: open,
        borderRadius: BorderRadius.circular(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SheetHero(
              color: SheetPalette.cover(index),
              borderRadius: BorderRadius.circular(24),
              padding: const EdgeInsets.only(top: AppSpacing.md, bottom: AppSpacing.md),
              child: Column(
                children: [
                  CoverYear(set.academicYear),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, AppSpacing.sm, 14, 0),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 30),
                      child: Row(
                        children: [
                          Expanded(
                            child: Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: switch (row) {
                                PaperRow(running: true) => _Badge(
                                  l10n.papersStatusInProgress,
                                  icon: AppIcons.timer,
                                  dark: true,
                                ),
                                _ when set.ranked => _Badge(l10n.papersRanked, icon: AppIcons.medal),
                                _ when percent != null => _Badge(l10n.papersPercent(percent), icon: AppIcons.check),
                                _ => null,
                              },
                            ),
                          ),
                          if (kept) const Icon(AppIcons.bookmark, size: 22),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 9),
            Text(paperYear(context, set), style: text.titleMedium),
            Text(facts, style: text.bodyMedium?.copyWith(color: brand.muted)),
            const SizedBox(height: 2),
            Row(
              children: [
                Icon(icon, size: MediaQuery.textScalerOf(context).scale(15), color: brand.muted),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    // The short form; TalkBack hears it in full.
                    switch (row) {
                      _ when set.ranked => stored,
                      _ when updated => l10n.papersUpdated,
                      PaperRow(downloaded: true) => l10n.papersOnPhone,
                      _ => fresh ? l10n.papersOpenToGet : stored,
                    },
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodySmall,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// A few words on a cover, white or in the ink.
class _Badge extends StatelessWidget {
  const _Badge(this.label, {required this.icon, this.dark = false});

  final String label;
  final IconData icon;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final (ground, ink) = dark ? (SheetPalette.onSheet, Colors.white) : (Colors.white, SheetPalette.onSheet);
    return DecoratedBox(
      decoration: ShapeDecoration(color: ground, shape: const StadiumBorder()),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: MediaQuery.textScalerOf(context).scale(16), color: ink),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(color: ink),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
