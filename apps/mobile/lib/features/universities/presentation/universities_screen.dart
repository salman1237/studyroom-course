import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/icons.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/course_api.dart';
import '../../../core/bubbles/bubble_glyphs.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/bubble_message.dart';
import '../../../core/widgets/filter_pill.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/round_icon_button.dart';
import '../../../core/widgets/segmented_choice.dart';
import '../../../core/widgets/sheet_hero.dart';
import '../../../core/widgets/status_chip.dart';
import '../../../core/widgets/tab_title.dart';
import '../../onboarding/data/target_controller.dart';
import '../../course_home/data/course_home_data.dart';
import '../data/guide_repository.dart';
import '../domain/guide.dart';
import 'guide_text.dart';
import 'university_monogram.dart';

/// The Universities tab (F076, FR-21, Q-33; Redesign 3.0, F109): the admission dates (upcoming application windows and
/// exam dates, by date, the student's own exam on their sheet) and every university with search and filters. From
/// course-service's guide, or the copy stored on this phone.
class UniversitiesScreen extends ConsumerStatefulWidget {
  const UniversitiesScreen({super.key});

  @override
  ConsumerState<UniversitiesScreen> createState() => _UniversitiesScreenState();
}

class _UniversitiesScreenState extends ConsumerState<UniversitiesScreen> {
  var _routine = true;
  var _filter = const GuideFilter();
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final guide = ref.watch(guideProvider);
    return Scaffold(
      body: switch (guide) {
        AsyncData(:final value) => SafeArea(
          bottom: false,
          child: RefreshIndicator(onRefresh: () => ref.refresh(guideProvider.future), child: _body(value)),
        ),
        AsyncError(:final error) => TabFrame(title: l10n.uniTitle, child: _Failed(error)),
        _ => TabFrame(
          title: l10n.uniTitle,
          child: Center(
            child: Semantics(label: l10n.uniLoading, child: const CircularProgressIndicator()),
          ),
        ),
      },
    );
  }

  Widget _body(GuideCopy copy) {
    final l10n = context.l10n;
    final language = Localizations.localeOf(context).languageCode;
    final today = GuideDate.of(ref.watch(guideClockProvider)());
    final universities = copy.guide.universities;
    final List<Widget> content;
    if (universities.isEmpty) {
      content = [BubbleMessage(picture: BubblePictures.university, title: l10n.uniEmpty)];
    } else if (_routine) {
      content = _routineItems(admissionRoutine(universities, today), today, language);
    } else {
      content = _listItems(universities, today);
    }
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(), // pull to refresh even when the list is short
      padding: const EdgeInsets.fromLTRB(20, AppSpacing.sm, 20, AppSpacing.xl),
      children: [
        TabTitle(
          l10n.uniTitle,
          trailing: [
            if (!_routine && universities.isNotEmpty)
              RoundIconButton(
                key: const Key('uni-filter'),
                icon: AppIcons.filter,
                tooltip: l10n.uniFilterButton,
                selected: _filter.category != null || _filter.division != null,
                onPressed: _pickFilters,
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        SegmentedChoice<bool>(
          key: const Key('uni-tabs'),
          options: [
            SegmentOption(value: true, label: l10n.uniTabRoutine),
            SegmentOption(value: false, label: l10n.uniTabList),
          ],
          selected: _routine,
          onChanged: (routine) => setState(() => _routine = routine),
        ),
        const SizedBox(height: AppSpacing.md),
        if (copy.offline) ...[
          Notice(
            message: l10n.uniOffline(
              copy.fetchedAt == null ? '' : guideDate(GuideDate.of(copy.fetchedAt!.toLocal()), language),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        ...content,
      ],
    );
  }

  Future<void> _pickFilters() async {
    final picked = await showModalBottomSheet<GuideFilter>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true, // over the tabs
      builder: (context) => _FilterSheet(_filter),
    );
    if (picked != null && mounted) setState(() => _filter = picked);
  }

  List<Widget> _routineItems(List<RoutineEntry> entries, GuideDate today, String language) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    if (entries.isEmpty) return [BubbleMessage(picture: BubblePictures.calendar, title: l10n.uniRoutineEmpty)];
    // The exam of the student's own unit, the first still to come.
    final course = ref.watch(bankTargetProvider) == null ? ref.watch(courseHomeProvider).value?.course.course : null;
    final mine = course == null
        ? null
        : entries
              .where(
                (e) =>
                    e.kind == RoutineKind.exam &&
                    e.university.id == course.universityCode &&
                    e.unit.id == course.unitCode,
              )
              .firstOrNull;
    final items = <Widget>[];
    String? month;
    for (final group in routineDays(entries)) {
      final entry = group.first;
      final heading = guideMonthYear(entry.date, language);
      if (heading != month) {
        items.add(
          Padding(
            padding: EdgeInsets.only(top: month == null ? AppSpacing.xs : 26, bottom: 6),
            child: Semantics(header: true, child: Text(heading, style: text.headlineSmall)),
          ),
        );
        month = heading;
      }
      final isMine = mine != null && group.contains(mine);
      items.add(
        _RoutineRow(
          entries: isMine
              ? [
                  ...group.where((e) => e.university.id == mine.university.id), // the student's own leads its line
                  ...group.where((e) => e.university.id != mine.university.id),
                ]
              : group,
          today: today,
          mine: isMine,
        ),
      );
    }
    return [
      ...items,
      const SizedBox(height: 20),
      Text(l10n.uniRoutineIntro, style: text.bodySmall?.copyWith(color: BrandColors.of(context).muted)),
    ];
  }

  List<Widget> _listItems(List<University> universities, GuideDate today) {
    final l10n = context.l10n;
    final language = Localizations.localeOf(context).languageCode;
    final text = Theme.of(context).textTheme;
    final shown = _filter.apply(universities);
    String n(Ownership? o) =>
        localDigits('${_filter.copyWith(ownership: () => o).apply(universities).length}', language);
    return [
      TextField(
        controller: _search,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(hintText: l10n.uniSearchHint, prefixIcon: const Icon(AppIcons.search)),
        onChanged: (text) => setState(() => _filter = _filter.copyWith(query: text)),
      ),
      const SizedBox(height: AppSpacing.md),
      Wrap(
        spacing: AppSpacing.sm,
        children: [
          for (final o in [null, ...Ownership.values])
            FilterPill(
              label: '${o == null ? l10n.uniFilterAll : l10n.ownership(o)} (${n(o)})',
              selected: _filter.ownership == o,
              onSelected: () => setState(() => _filter = _filter.copyWith(ownership: () => o)),
            ),
        ],
      ),
      const SizedBox(height: AppSpacing.xs),
      Semantics(
        liveRegion: true,
        child: Text(
          [
            l10n.uniCount(shown.length),
            if (_filter.category case final c?) l10n.category(c),
            if (_filter.division case final d?) l10n.division(d),
          ].join(' · '),
          key: const Key('uni-count'),
          style: text.bodyMedium?.copyWith(color: BrandColors.of(context).muted),
        ),
      ),
      if (shown.isEmpty)
        BubbleMessage(
          picture: BubblePictures.search,
          title: l10n.uniNoMatch,
          action: PillButton(
            label: l10n.uniClearFilters,
            expand: false,
            onPressed: () => setState(() {
              _search.clear();
              _filter = const GuideFilter();
            }),
          ),
        ),
      for (final u in shown) _UniversityRow(u, today: today, key: ValueKey(u.id)),
    ];
  }
}

/// The kind of university and its division, chosen together and applied by "Show".
class _FilterSheet extends StatefulWidget {
  const _FilterSheet(this.filter);

  final GuideFilter filter;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late var _filter = widget.filter;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    Widget heading(String label) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Semantics(header: true, child: Text(label, style: text.headlineSmall)),
    );
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            heading(l10n.uniFilterCategory),
            Wrap(
              key: const Key('uni-filter-category'),
              spacing: AppSpacing.sm,
              children: [
                for (final c in [null, ...UniversityCategory.values])
                  FilterPill(
                    label: c == null ? l10n.uniFilterAny : l10n.category(c),
                    selected: _filter.category == c,
                    onSelected: () => setState(() => _filter = _filter.copyWith(category: () => c)),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            heading(l10n.uniFilterDivision),
            Wrap(
              key: const Key('uni-filter-division'),
              spacing: AppSpacing.sm,
              children: [
                for (final d in [null, ...Division.values])
                  FilterPill(
                    label: d == null ? l10n.uniFilterAny : l10n.division(d),
                    selected: _filter.division == d,
                    onSelected: () => setState(() => _filter = _filter.copyWith(division: () => d)),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            PillButton(label: l10n.uniFilterShow, onPressed: () => Navigator.of(context).pop(_filter)),
          ],
        ),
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
    return Center(
      child: SingleChildScrollView(
        child: BubbleMessage(
          picture: error is CourseApiUnavailable ? BubblePictures.cloud : BubblePictures.cross,
          announce: true,
          title: guideLoadFailed(l10n, error),
          action: PillButton(label: l10n.tryAgain, expand: false, onPressed: () => ref.invalidate(guideProvider)),
        ),
      ),
    );
  }
}

/// Large text: the seal makes way for the words.
bool _roomForMonogram(BuildContext context) => MediaQuery.textScalerOf(context).scale(1) < 1.6;

/// A date of the routine: the day, the university, what happens and for which unit, and the days left. The student's
/// own exam is on their sheet's colour and says so.
class _RoutineRow extends StatelessWidget {
  const _RoutineRow({required this.entries, required this.today, required this.mine});

  /// One day's units of one university, or of all that share the GST test.
  final List<RoutineEntry> entries;
  final GuideDate today;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final language = Localizations.localeOf(context).languageCode;
    final entry = entries.first;
    final u = entry.university;
    final shared = entries.map((e) => e.university.id).toSet().length; // more than one: the GST test
    final own = entries.where((e) => e.university.id == u.id).toList();
    final units = own.length > 1 && own.length == u.units.length
        ? l10n.uniAllUnits
        : own.map((e) => e.unit.name.of(language)).join(', ');
    final who = shared > 1 ? '${l10n.uniTestGst}, ${l10n.uniCount(shared)}' : null;
    final days = entry.date.daysFrom(today);
    final row = Builder(
      builder: (context) {
        final text = Theme.of(context).textTheme;
        return InkWell(
          onTap: () => context.push(Routes.university(u.id)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 78),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: mine ? 14 : 0, vertical: 10),
              child: Row(
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 44),
                    child: Text(
                      guideDay(entry.date, language),
                      textAlign: TextAlign.center,
                      style: text.headlineLarge,
                      textScaler: TextScaler.linear(MediaQuery.textScalerOf(context).scale(1).clamp(1, 1.4)),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  if (_roomForMonogram(context)) ...[
                    ExcludeSemantics(child: who == null ? UniversityMonogram(u, size: 46) : const _SharedSeal()),
                    const SizedBox(width: AppSpacing.md),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(mine ? l10n.uniYourExam : l10n.routineKind(entry.kind), style: text.titleMedium),
                        Text(
                          '${who ?? u.shortOf(language) ?? u.name.of(language)} · $units',
                          style: text.bodyMedium?.copyWith(height: 1.3),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  if (days <= 1)
                    Text(l10n.daysUntil(days), style: text.titleSmall)
                  else
                    Column(
                      children: [
                        Text(localDigits('$days', language), style: text.titleLarge?.copyWith(height: 1.2)),
                        Text(l10n.uniDaysWord(days), style: text.bodySmall),
                      ],
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
    return Semantics(
      key: ValueKey(
        'routine-${who == null ? u.id : 'gst'}-${entry.kind.name}-${entry.date.asDateTime.toIso8601String().substring(0, 10)}',
      ),
      container: true,
      button: true,
      // In words, the date whole: the row shows the day under its month's heading.
      label: [
        mine ? l10n.uniYourExam : l10n.routineKind(entry.kind),
        who ?? u.name.of(language),
        units,
        guideDate(entry.date, language),
        l10n.daysUntil(days),
      ].join(', '),
      onTap: () => context.push(Routes.university(u.id)),
      excludeSemantics: true,
      child: mine
          ? SheetHero(key: const Key('uni-your-exam'), padding: EdgeInsets.zero, child: row)
          : Material(type: MaterialType.transparency, child: row),
    );
  }
}

/// In place of a university's seal on a day many share: a building, no one's short name.
class _SharedSeal extends StatelessWidget {
  const _SharedSeal();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(color: colors.primaryContainer, shape: BoxShape.circle),
      child: Icon(AppIcons.universities, color: colors.onPrimaryContainer, size: 21),
    );
  }
}

/// A university of the list: its seal, its name, what kind it is and where, its units, and whether it takes
/// applications now.
class _UniversityRow extends StatelessWidget {
  const _UniversityRow(this.university, {required this.today, super.key});

  final University university;
  final GuideDate today;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final brand = BrandColors.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final u = university;
    final p = u.profile;
    final short = u.shortOf(language);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: brand.border)),
      ),
      child: MergeSemantics(
        child: Semantics(
          button: true,
          child: InkWell(
            onTap: () => context.push(Routes.university(u.id)),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 11),
              child: Row(
                children: [
                  if (_roomForMonogram(context)) ...[
                    ExcludeSemantics(child: UniversityMonogram(u)),
                    const SizedBox(width: 14),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(u.name.of(language), style: text.titleMedium?.copyWith(height: 1.3)),
                        if (short != null && !_roomForMonogram(context)) Text(short, style: text.bodyMedium),
                        Text(
                          [
                            l10n.ownership(p.ownership),
                            l10n.category(p.category),
                            if (u.location case final location?) l10n.division(location.division),
                            if (u.units.isNotEmpty) l10n.uniUnitCount(u.units.length),
                          ].join(' · '),
                          style: text.bodyMedium?.copyWith(color: brand.muted, height: 1.35),
                        ),
                        if (u.units.any((unit) => applicationOpen(unit, today))) ...[
                          const SizedBox(height: AppSpacing.xs),
                          StatusChip(label: l10n.uniApplyNow, icon: AppIcons.calendarOpen, tone: ChipTone.success),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Icon(AppIcons.chevronRight, color: brand.muted, size: 20),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
