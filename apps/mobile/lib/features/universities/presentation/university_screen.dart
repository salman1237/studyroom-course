import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/platform/links.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/gradient_hero.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/status_chip.dart';
import '../data/guide_repository.dart';
import '../domain/guide.dart';
import 'guide_text.dart';

/// A university's page (F076, FR-21): overview, admission units (seats, fees, application window, exam date,
/// circular), location with "Open in Maps" (Q-35), how to get there with costs, halls and living, departments,
/// rankings, and links and helplines. Each section shows its sources and when they were checked; a section the
/// guide has no sourced facts for says "Not yet collected" (Q-36).
class UniversityScreen extends ConsumerWidget {
  const UniversityScreen({required this.universityId, super.key});

  final String universityId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final guide = ref.watch(guideProvider);
    final university = guide.value?.guide.byId(universityId);
    final language = Localizations.localeOf(context).languageCode;
    return Scaffold(
      appBar: AppTopBar(
        title: university == null ? l10n.uniTitle : (university.shortOf(language) ?? university.name.of(language)),
      ),
      body: SafeArea(
        child: switch (guide) {
          AsyncData() when university != null => _Page(university),
          AsyncData() => Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Notice(message: l10n.uniNotFound),
            ),
          ),
          AsyncError(:final error) => Center(
            child: Padding(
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
          ),
          _ => const Center(child: CircularProgressIndicator()),
        },
      ),
    );
  }
}

class _Page extends ConsumerWidget {
  const _Page(this.u);

  final University u;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final language = Localizations.localeOf(context).languageCode;
    final today = GuideDate.of(ref.watch(guideClockProvider)());
    final profile = u.profile;
    final links = [
      if (profile.website case final url?) _LinkRow(icon: Icons.language_rounded, label: l10n.uniWebsite, uri: url),
      if (profile.wikipedia case final url?)
        _LinkRow(icon: Icons.menu_book_rounded, label: l10n.uniWikipedia, uri: url),
      for (final h in profile.helplines) ...[
        if (h.phone case final phone?)
          _LinkRow(
            icon: Icons.call_rounded,
            label: '${h.label.of(language)} · ${localDigits(phone, language)}',
            semantics: l10n.uniCall('${h.label.of(language)}, ${localDigits(phone, language)}'),
            uri: telUri(phone),
          ),
        if (h.email case final email?)
          _LinkRow(
            icon: Icons.mail_rounded,
            label: '${h.label.of(language)} · $email',
            semantics: l10n.uniEmail('${h.label.of(language)}, $email'),
            uri: mailUri(email),
          ),
      ],
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.lg, AppSpacing.lg, AppSpacing.xxl * 3),
      children: [
        _Hero(u),
        _Section(
          title: l10n.uniSectionAdmission,
          sources: const [],
          children: u.units.isEmpty
              ? null
              : [
                  for (final unit in u.units) ...[_UnitCard(u, unit, today), const SizedBox(height: AppSpacing.sm)],
                ],
        ),
        _Section(
          title: l10n.uniSectionLocation,
          sources: u.location == null ? const [] : u.sourcesOf(u.location!.sources),
          children: switch (u.location) {
            null => null,
            final location => [
              Text(location.address.of(language)),
              // the district is in English only in the guide: in Bangla, the division alone (D-056)
              Text(
                language == 'bn'
                    ? l10n.division(location.division)
                    : '${location.district}, ${l10n.division(location.division)}',
              ),
              const SizedBox(height: AppSpacing.sm),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: PillButton(
                  label: l10n.uniOpenInMaps,
                  icon: Icons.map_rounded,
                  onPressed: () => openLink(
                    context,
                    ref,
                    mapsUri(location.lat, location.lng, u.name.of(language)),
                    copy: '${location.address.of(language)} (${location.lat}, ${location.lng})',
                    copiedMessage: l10n.uniAddressCopied,
                  ),
                ),
              ),
            ],
          },
        ),
        _Section(
          title: l10n.uniSectionTravel,
          sources: u.sourcesOf({for (final r in u.transport) ...r.sources}.toList()),
          children: u.transport.isEmpty
              ? null
              : [
                  for (final route in u.transport) _RouteTile(route),
                  const SizedBox(height: AppSpacing.xs),
                  _Note(l10n.uniApproximate),
                ],
        ),
        _Section(
          title: l10n.uniSectionLiving,
          sources: u.sourcesOf({...?u.halls?.sources, ...?u.living?.sources}.toList()),
          children: u.halls == null && u.living == null
              ? null
              : [
                  if (u.halls case final halls?) ...[
                    if (halls.count case final count?) Text(l10n.uniHalls(count)),
                    if (halls.capacity case final capacity?) Text(l10n.uniHallCapacity(capacity)),
                    if (halls.note case final note?) Text(note.of(language)),
                  ],
                  if (u.living case final living?) ...[
                    if (u.halls != null) const SizedBox(height: AppSpacing.sm),
                    if (l10n.costRange(living.monthlyMinBdt, living.monthlyMaxBdt) case final cost?)
                      Text(
                        living.monthlyMinBdt != null && living.monthlyMaxBdt != null
                            ? l10n.uniLivingMonthly(living.monthlyMinBdt!, living.monthlyMaxBdt!)
                            : cost,
                      ),
                    Text(living.note.of(language)),
                    const SizedBox(height: AppSpacing.xs),
                    _Note(l10n.uniApproximate),
                  ],
                ],
        ),
        _Section(
          title: l10n.uniSectionDepartments,
          sources: u.departments == null ? const [] : u.sourcesOf(u.departments!.sources),
          children: u.departments == null ? null : [_Departments(u.departments!.items)],
        ),
        _Section(
          title: l10n.uniSectionRankings,
          sources: u.sourcesOf({for (final r in u.rankings) ...r.sources}.toList()),
          children: u.rankings.isEmpty
              ? null
              : [
                  for (final r in u.rankings)
                    Text(l10n.uniRanking(r.name, localDigits('${r.year}', language), localDigits(r.rank, language))),
                ],
        ),
        _Section(
          title: l10n.uniSectionLinks,
          sources: const [], // the profile's sources, already under the name at the top
          children: links.isEmpty ? null : links,
        ),
      ],
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero(this.u);

  final University u;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final white = theme.textTheme.bodyMedium?.copyWith(color: Colors.white);
    final short = u.shortOf(language);
    final p = u.profile;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GradientHero(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(u.name.of(language), style: theme.textTheme.headlineSmall?.copyWith(color: Colors.white)),
              ),
              if (short != null) Text(short, style: white),
              const SizedBox(height: AppSpacing.sm),
              Text(
                [
                  l10n.ownership(p.ownership),
                  l10n.category(p.category),
                  if (p.established case final year?) l10n.uniEstablished(localDigits('$year', language)),
                ].join(' · '),
                style: white,
              ),
              if (p.admissionTest case final test?) Text(l10n.admissionTest(test), style: white),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        SourceLines(u.sourcesOf(p.sources)),
      ],
    );
  }
}

/// A titled section; [children] null → "Not yet collected" (Q-36). [sources] under the content.
class _Section extends StatelessWidget {
  const _Section({required this.title, required this.sources, required this.children});

  final String title;
  final List<GuideSource> sources;
  final List<Widget>? children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: Text(title, style: theme.textTheme.titleMedium)),
          const SizedBox(height: AppSpacing.sm),
          if (children == null)
            _Note(context.l10n.uniNotCollected)
          else ...[
            ...children!,
            if (sources.isNotEmpty) ...[const SizedBox(height: AppSpacing.xs), SourceLines(sources)],
          ],
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(text, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant));
  }
}

class _UnitCard extends StatelessWidget {
  const _UnitCard(this.u, this.unit, this.today);

  final University u;
  final AdmissionUnit unit;
  final GuideDate today;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final language = Localizations.localeOf(context).languageCode;
    String date(GuideDate d) => guideDate(d, language);
    final (opens, closes) = (unit.applicationOpens, unit.applicationCloses);
    final window = switch ((opens, closes)) {
      (final o?, final c?) => l10n.uniApplyWindow(date(o), date(c)),
      (null, final c?) => l10n.uniApplyCloses(date(c)),
      (final o?, null) => l10n.uniApplyOpens(date(o)),
      _ => null,
    };
    final StatusChip? state;
    if (applicationOpen(unit, today)) {
      state = StatusChip(label: l10n.uniApplyNow, icon: Icons.how_to_reg_rounded, tone: ChipTone.success);
    } else if (closes != null && closes < today) {
      state = StatusChip(label: l10n.uniApplyClosed, icon: Icons.event_busy_rounded);
    } else {
      state = null;
    }
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(unit.name.of(language), style: theme.textTheme.titleSmall),
          _Note(l10n.uniSession(localDigits(unit.session, language))),
          if (state != null) ...[const SizedBox(height: AppSpacing.xs), state],
          const SizedBox(height: AppSpacing.xs),
          if (window != null) Text(window),
          if (unit.examDate case final d?) Text(l10n.uniExamOn(date(d))),
          if (unit.examNote case final note?) _Note(note.of(language)),
          if (unit.seats case final seats?) Text(l10n.uniSeats(seats)),
          if (unit.applicationFeeBdt case final fee?) Text(l10n.uniFee(fee)),
          if (unit.eligibility case final e?) ...[const SizedBox(height: AppSpacing.xs), Text(e.of(language))],
          if (unit.circular case final url?)
            _LinkRow(icon: Icons.description_rounded, label: l10n.uniCircular, uri: url),
          SourceLines(u.sourcesOf(unit.sources)),
        ],
      ),
    );
  }
}

class _RouteTile extends StatelessWidget {
  const _RouteTile(this.route);

  final TravelRoute route;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final cost = l10n.costRange(route.costMinBdt, route.costMaxBdt);
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(travelIcon(route.mode), color: theme.colorScheme.primary),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${l10n.travelMode(route.mode)} · ${l10n.uniFrom(route.origin.of(language))}',
                    style: theme.textTheme.titleSmall,
                  ),
                  Text(route.description.of(language)),
                  if (cost != null) Text(cost, style: theme.textTheme.labelLarge),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Departments extends StatefulWidget {
  const _Departments(this.items);

  final List<GuideText> items;

  @override
  State<_Departments> createState() => _DepartmentsState();
}

class _DepartmentsState extends State<_Departments> {
  static const _first = 8;
  var _all = false;

  @override
  Widget build(BuildContext context) {
    final language = Localizations.localeOf(context).languageCode;
    final items = _all ? widget.items : widget.items.take(_first).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final d in items)
          Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Text('•  ${d.of(language)}')),
        if (!_all && widget.items.length > _first)
          TextButton(
            onPressed: () => setState(() => _all = true),
            child: Text(context.l10n.uniShowAllDepartments(widget.items.length)),
          ),
      ],
    );
  }
}

class _LinkRow extends ConsumerWidget {
  const _LinkRow({required this.icon, required this.label, required this.uri, this.semantics});

  final IconData icon;
  final String label;
  final Uri uri;
  final String? semantics;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Semantics(
      link: true,
      label: semantics,
      excludeSemantics: semantics != null,
      child: InkWell(
        onTap: () => openLink(context, ref, uri),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              Icon(icon, color: theme.colorScheme.primary),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(label, style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.primary)),
              ),
              Icon(Icons.open_in_new_rounded, size: 18, color: theme.colorScheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
