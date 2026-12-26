import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/filter_pill.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/rise.dart';
import '../../../core/widgets/segmented_choice.dart';
import '../../../core/widgets/status_chip.dart';
import '../data/guide_repository.dart';
import '../domain/guide.dart';
import 'guide_text.dart';
import 'university_monogram.dart';

/// The Universities tab (F076, FR-21, Q-33; F098 in the 2.0 look): Admission dates (upcoming application windows and
/// exam dates, by date) and every university with search and filters, as a segmented choice. From course-service's
/// guide, or the copy stored on this phone.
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
      appBar: AppTopBar(title: l10n.uniTitle),
      body: SafeArea(
        child: switch (guide) {
          AsyncData(:final value) => RefreshIndicator(
            onRefresh: () => ref.refresh(guideProvider.future),
            child: _body(value),
          ),
          AsyncError(:final error) => _Failed(error),
          _ => Center(
            child: Semantics(label: l10n.uniTitle, child: const CircularProgressIndicator()),
          ),
        },
      ),
    );
  }

  Widget _body(GuideCopy copy) {
    final l10n = context.l10n;
    final language = Localizations.localeOf(context).languageCode;
    final today = GuideDate.of(ref.watch(guideClockProvider)());
    final universities = copy.guide.universities;
    final header = <Widget>[
      if (copy.offline) ...[
        Notice(
          message: l10n.uniOffline(
            copy.fetchedAt == null ? '' : guideDate(GuideDate.of(copy.fetchedAt!.toLocal()), language),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
      ],
      SegmentedChoice<bool>(
        key: const Key('uni-tabs'),
        options: [
          SegmentOption(value: true, label: l10n.uniTabRoutine),
          SegmentOption(value: false, label: l10n.uniTabList),
        ],
        selected: _routine,
        onChanged: (routine) => setState(() => _routine = routine),
      ),
      const SizedBox(height: AppSpacing.lg),
    ];
    final List<Widget> content;
    if (universities.isEmpty) {
      content = [Notice(message: l10n.uniEmpty)];
    } else if (_routine) {
      content = _routineItems(admissionRoutine(universities, today), today, language);
    } else {
      content = _listItems(universities, today);
    }
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(), // pull to refresh even when the list is short
      padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.lg, AppSpacing.lg, AppSpacing.xxl * 3),
      children: [...header, ...content],
    );
  }

  List<Widget> _routineItems(List<RoutineEntry> entries, GuideDate today, String language) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    if (entries.isEmpty) return [Notice(message: l10n.uniRoutineEmpty)];
    final items = <Widget>[
      Text(l10n.uniRoutineIntro, style: theme.textTheme.bodyMedium?.copyWith(color: BrandColors.of(context).muted)),
      const SizedBox(height: AppSpacing.md),
    ];
    var i = 0;
    String? month;
    for (final entry in entries) {
      final heading = guideMonthYear(entry.date, language);
      if (heading != month) {
        month = heading;
        items.add(
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.md, bottom: AppSpacing.sm),
            child: Semantics(
              header: true,
              child: Text(heading, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            ),
          ),
        );
      }
      items
        ..add(
          Rise(
            delay: Rise.stagger * i++,
            child: _RoutineCard(entry: entry, today: today),
          ),
        )
        ..add(const SizedBox(height: AppSpacing.md));
    }
    return items;
  }

  List<Widget> _listItems(List<University> universities, GuideDate today) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final shown = _filter.apply(universities);
    return [
      TextField(
        controller: _search,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: l10n.uniSearchHint,
          prefixIcon: const Icon(Icons.search_rounded),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.md)),
        ),
        onChanged: (text) => setState(() => _filter = _filter.copyWith(query: text)),
      ),
      const SizedBox(height: AppSpacing.md),
      Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: [
          FilterPill(
            label: l10n.uniFilterAll,
            selected: _filter.ownership == null,
            onSelected: () => setState(() => _filter = _filter.copyWith(ownership: () => null)),
          ),
          for (final o in Ownership.values)
            FilterPill(
              label: l10n.ownership(o),
              selected: _filter.ownership == o,
              onSelected: () => setState(() => _filter = _filter.copyWith(ownership: () => o)),
            ),
          _PickerPill<UniversityCategory>(
            label: _filter.category == null ? l10n.uniFilterCategory : l10n.category(_filter.category!),
            selected: _filter.category,
            anyLabel: l10n.uniFilterAnyCategory,
            values: UniversityCategory.values,
            labelOf: l10n.category,
            onChosen: (c) => setState(() => _filter = _filter.copyWith(category: () => c)),
          ),
          _PickerPill<Division>(
            label: _filter.division == null ? l10n.uniFilterDivision : l10n.division(_filter.division!),
            selected: _filter.division,
            anyLabel: l10n.uniFilterAnyDivision,
            values: Division.values,
            labelOf: l10n.division,
            onChosen: (d) => setState(() => _filter = _filter.copyWith(division: () => d)),
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.md),
      Semantics(
        liveRegion: true,
        child: Text(
          l10n.uniCount(shown.length),
          style: theme.textTheme.bodyMedium?.copyWith(color: BrandColors.of(context).muted),
        ),
      ),
      const SizedBox(height: AppSpacing.sm),
      if (shown.isEmpty) ...[
        Notice(message: l10n.uniNoMatch),
        const SizedBox(height: AppSpacing.md),
        Center(
          child: PillButton(
            label: l10n.uniClearFilters,
            onPressed: () => setState(() {
              _search.clear();
              _filter = const GuideFilter();
            }),
          ),
        ),
      ],
      for (final (i, u) in shown.indexed) ...[
        Rise(
          key: ValueKey(u.id),
          delay: Rise.stagger * i,
          child: _UniversityCard(u, today: today),
        ),
        const SizedBox(height: AppSpacing.md),
      ],
    ];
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
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Notice(message: guideLoadFailed(l10n, error), isError: true),
            const SizedBox(height: AppSpacing.lg),
            PillButton(label: l10n.tryAgain, onPressed: () => ref.invalidate(guideProvider)),
          ],
        ),
      ),
    );
  }
}

/// A filter pill that opens a sheet with every choice and "any".
class _PickerPill<T> extends StatelessWidget {
  const _PickerPill({
    required this.label,
    required this.selected,
    required this.anyLabel,
    required this.values,
    required this.labelOf,
    required this.onChosen,
  });

  final String label;
  final T? selected;
  final String anyLabel;
  final List<T> values;
  final String Function(T) labelOf;
  final void Function(T?) onChosen;

  @override
  Widget build(BuildContext context) => FilterPill(
    label: label,
    selected: selected != null,
    onSelected: () async {
      final choice = await showModalBottomSheet<(T?,)>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (context) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final (value, text) in [(null, anyLabel), for (final v in values) (v, labelOf(v))])
                ListTile(
                  title: Text(text),
                  selected: value == selected,
                  trailing: value == selected ? const Icon(Icons.check_rounded) : null,
                  onTap: () => Navigator.of(context).pop((value,)),
                ),
            ],
          ),
        ),
      );
      if (choice != null) onChosen(choice.$1);
    },
  );
}

/// Large text: the monogram makes way for the words.
bool _roomForMonogram(BuildContext context) => MediaQuery.textScalerOf(context).scale(1) < 1.6;

/// A row of the list (F098): the monogram, the words, and a round arrow saying it opens.
class _Row extends StatelessWidget {
  const _Row({required this.university, required this.children});

  final University university;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    return MergeSemantics(
      child: AppCard(
        onTap: () => context.push(Routes.university(university.id)),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md + 2, vertical: AppSpacing.md),
        child: Row(
          children: [
            if (_roomForMonogram(context)) ...[UniversityMonogram(university), const SizedBox(width: AppSpacing.md)],
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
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
      ),
    );
  }
}

/// The short name under the name when the monogram that shows it is left out (large text).
Widget? _shortLine(BuildContext context, University u) {
  final short = u.shortOf(Localizations.localeOf(context).languageCode);
  if (short == null || _roomForMonogram(context)) return null;
  return Text(short, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: BrandColors.of(context).muted));
}

class _RoutineCard extends StatelessWidget {
  const _RoutineCard({required this.entry, required this.today});

  final RoutineEntry entry;
  final GuideDate today;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final muted = BrandColors.of(context).muted;
    final language = Localizations.localeOf(context).languageCode;
    final u = entry.university;
    final (icon, tone) = switch (entry.kind) {
      RoutineKind.exam => (Icons.edit_note_rounded, ChipTone.brand),
      RoutineKind.applicationCloses => (Icons.event_busy_rounded, ChipTone.warning),
      RoutineKind.applicationOpens => (Icons.event_available_rounded, ChipTone.success),
    };
    final days = entry.date.daysFrom(today);
    return _Row(
      university: u,
      children: [
        Text(u.name.of(language), style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
        ?_shortLine(context, u),
        Text(entry.unit.name.of(language), style: theme.textTheme.bodyMedium?.copyWith(color: muted)),
        const SizedBox(height: AppSpacing.xs),
        StatusChip(label: l10n.routineKind(entry.kind), icon: icon, tone: tone),
        const SizedBox(height: AppSpacing.xs),
        Text(
          '${guideDate(entry.date, language)} · ${l10n.daysUntil(days)}',
          style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}

class _UniversityCard extends StatelessWidget {
  const _UniversityCard(this.university, {required this.today});

  final University university;
  final GuideDate today;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final muted = BrandColors.of(context).muted;
    final language = Localizations.localeOf(context).languageCode;
    final u = university;
    final p = u.profile;
    final open = u.units.any((unit) => applicationOpen(unit, today));
    return _Row(
      university: u,
      children: [
        Text(u.name.of(language), style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
        ?_shortLine(context, u),
        Text(
          [
            l10n.ownership(p.ownership),
            l10n.category(p.category),
            if (u.location case final location?) l10n.division(location.division),
            if (p.established case final year?) l10n.uniEstablished(localDigits('$year', language)),
          ].join(' · '),
          style: theme.textTheme.bodySmall?.copyWith(color: muted),
        ),
        Text(
          u.units.isEmpty ? l10n.uniNoUnits : l10n.uniUnitCount(u.units.length),
          style: theme.textTheme.bodySmall?.copyWith(color: muted),
        ),
        if (open) ...[
          const SizedBox(height: AppSpacing.xs),
          StatusChip(label: l10n.uniApplyNow, icon: Icons.how_to_reg_rounded, tone: ChipTone.success),
        ],
      ],
    );
  }
}
