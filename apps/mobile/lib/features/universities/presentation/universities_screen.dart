import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/filter_pill.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/status_chip.dart';
import '../data/guide_repository.dart';
import '../domain/guide.dart';
import 'guide_text.dart';

/// The Universities tab (F076, FR-21, Q-33): the admission routine (upcoming application windows and exam dates, by
/// date) and every university with search and filters. From course-service's guide, or the copy stored on this phone.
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
      Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: [
          FilterPill(label: l10n.uniTabRoutine, selected: _routine, onSelected: () => setState(() => _routine = true)),
          FilterPill(label: l10n.uniTabList, selected: !_routine, onSelected: () => setState(() => _routine = false)),
        ],
      ),
      const SizedBox(height: AppSpacing.lg),
    ];
    final List<Widget> content;
    if (universities.isEmpty) {
      content = [Notice(message: l10n.uniEmpty)];
    } else if (_routine) {
      content = _routineItems(admissionRoutine(universities, today), today, language);
    } else {
      content = _listItems(universities, language);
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
      Text(l10n.uniRoutineIntro, style: theme.textTheme.bodyMedium),
      const SizedBox(height: AppSpacing.md),
    ];
    String? month;
    for (final entry in entries) {
      final heading = guideMonthYear(entry.date, language);
      if (heading != month) {
        month = heading;
        items.add(
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.md, bottom: AppSpacing.sm),
            child: Semantics(header: true, child: Text(heading, style: theme.textTheme.titleMedium)),
          ),
        );
      }
      items
        ..add(_RoutineCard(entry: entry, today: today))
        ..add(const SizedBox(height: AppSpacing.sm));
    }
    return items;
  }

  List<Widget> _listItems(List<University> universities, String language) {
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
      Semantics(liveRegion: true, child: Text(l10n.uniCount(shown.length), style: theme.textTheme.labelLarge)),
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
      for (final u in shown) ...[_UniversityCard(u), const SizedBox(height: AppSpacing.sm)],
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

class _RoutineCard extends StatelessWidget {
  const _RoutineCard({required this.entry, required this.today});

  final RoutineEntry entry;
  final GuideDate today;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final u = entry.university;
    final (icon, tone) = switch (entry.kind) {
      RoutineKind.exam => (Icons.edit_note_rounded, ChipTone.brand),
      RoutineKind.applicationCloses => (Icons.event_busy_rounded, ChipTone.warning),
      RoutineKind.applicationOpens => (Icons.event_available_rounded, ChipTone.success),
    };
    final days = entry.date.daysFrom(today);
    return MergeSemantics(
      child: AppCard(
        onTap: () => context.push(Routes.university(u.id)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              constraints: const BoxConstraints(minWidth: 56), // grows for a long month name (Bangla) or large text
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm, horizontal: AppSpacing.xs),
              decoration: BoxDecoration(
                color: theme.colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: Column(
                children: [
                  Text(
                    guideDay(entry.date, language),
                    style: theme.textTheme.titleLarge?.copyWith(color: theme.colorScheme.onPrimaryContainer),
                  ),
                  Text(
                    guideMonth(entry.date, language),
                    style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onPrimaryContainer),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  StatusChip(label: l10n.routineKind(entry.kind), icon: icon, tone: tone),
                  const SizedBox(height: AppSpacing.xs),
                  Text(u.name.of(language), style: theme.textTheme.titleSmall),
                  Text(entry.unit.name.of(language), style: theme.textTheme.bodyMedium),
                  Text(
                    '${guideDate(entry.date, language)} · ${l10n.daysUntil(days)}',
                    style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UniversityCard extends StatelessWidget {
  const _UniversityCard(this.university);

  final University university;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final u = university;
    final short = u.shortOf(language);
    return MergeSemantics(
      child: AppCard(
        onTap: () => context.push(Routes.university(u.id)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(u.name.of(language), style: theme.textTheme.titleSmall),
            if (short != null)
              Text(short, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                StatusChip(
                  label: l10n.ownership(u.profile.ownership),
                  icon: u.profile.ownership == Ownership.public
                      ? Icons.account_balance_rounded
                      : Icons.business_rounded,
                  tone: ChipTone.brand,
                ),
                StatusChip(label: l10n.category(u.profile.category), icon: Icons.school_rounded),
                if (u.location case final location?)
                  StatusChip(label: l10n.division(location.division), icon: Icons.place_rounded),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              u.units.isEmpty ? l10n.uniNoUnits : l10n.uniUnitCount(u.units.length),
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}
