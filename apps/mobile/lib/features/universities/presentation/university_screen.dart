import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/motion.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/platform/links.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/gradient_hero.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/rise.dart';
import '../../../core/widgets/segmented_choice.dart';
import '../../../core/widgets/status_chip.dart';
import '../data/guide_repository.dart';
import '../domain/guide.dart';
import 'guide_text.dart';
import 'university_monogram.dart';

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

/// The header chips' and website button's shade over the gradient (F098): darker, so their white words keep 4.5:1
/// on every stop (a white tint, as in the design, would take the fuchsia end below it).
const heroChipShade = AppPalette.heroShade;

enum _Tab { overview, admission, travel, living }

/// The page in four tabs (F098, Redesign 2.0): Overview (facts, departments, rankings, links), Admission (the units),
/// Travel (location, how to get there) and Living (halls, living costs). Admission first: what a student comes for.
class _Page extends ConsumerStatefulWidget {
  const _Page(this.u);

  final University u;

  @override
  ConsumerState<_Page> createState() => _PageState();
}

class _PageState extends ConsumerState<_Page> {
  var _tab = _Tab.admission;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final today = GuideDate.of(ref.watch(guideClockProvider)());
    final u = widget.u;
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.lg, AppSpacing.lg, AppSpacing.xxl * 3),
      children: [
        Rise(child: _Hero(u)),
        const SizedBox(height: AppSpacing.lg),
        Semantics(
          label: l10n.uniSectionsLabel,
          container: true,
          child: SegmentedChoice<_Tab>(
            key: const Key('uni-sections'),
            compact: true,
            options: [
              SegmentOption(value: _Tab.overview, label: l10n.uniTabOverview),
              SegmentOption(value: _Tab.admission, label: l10n.uniSectionAdmission),
              SegmentOption(value: _Tab.travel, label: l10n.uniTabTravel),
              SegmentOption(value: _Tab.living, label: l10n.uniTabLiving),
            ],
            selected: _tab,
            onChanged: (tab) => setState(() => _tab = tab),
          ),
        ),
        // A short fade between tabs (300 ms, none under Reduce Motion); the page itself rises in once.
        AnimatedSwitcher(
          key: const Key('uni-tab-switch'),
          duration: AppMotion.of(context, AppDurations.medium),
          switchInCurve: AppCurves.standard,
          layoutBuilder: (current, previous) => current ?? const SizedBox.shrink(),
          child: Column(
            key: ValueKey(_tab),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: switch (_tab) {
              _Tab.overview => _overview(context, u),
              _Tab.admission => [
                _Section(
                  sources: const [],
                  carded: false,
                  children: u.units.isEmpty
                      ? null
                      : [
                          for (final (i, unit) in u.units.indexed) ...[
                            if (i > 0) const SizedBox(height: AppSpacing.md),
                            _UnitCard(u, unit, today),
                          ],
                        ],
                ),
              ],
              _Tab.travel => _travel(context, ref, u),
              _Tab.living => [_living(context, u)],
            },
          ),
        ),
      ],
    );
  }
}

List<Widget> _overview(BuildContext context, University u) {
  final l10n = context.l10n;
  final language = Localizations.localeOf(context).languageCode;
  final p = u.profile;
  final links = [
    if (p.wikipedia case final url?) _LinkRow(icon: Icons.menu_book_rounded, label: l10n.uniWikipedia, uri: url),
    for (final h in p.helplines) ...[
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
  return [
    _Section(
      title: l10n.uniFactsTitle,
      sources: const [], // the profile's sources, under the header with the same facts
      children: [
        _FactRow(label: l10n.uniFactType, value: '${l10n.ownership(p.ownership)} · ${l10n.category(p.category)}'),
        if (p.established case final year?)
          _FactRow(label: l10n.uniFactEstablished, value: localDigits('$year', language)),
        if (p.admissionTest case final test?) _FactRow(label: l10n.uniFactTest, value: l10n.admissionTest(test)),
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
                _IconLine(
                  icon: Icons.emoji_events_rounded,
                  text: l10n.uniRanking(r.name, localDigits('${r.year}', language), localDigits(r.rank, language)),
                ),
            ],
    ),
    // The website is at the top; with nothing else to link, the section is left out rather than "not collected".
    if (links.isNotEmpty || p.website == null)
      _Section(
        title: l10n.uniSectionLinks,
        sources: const [], // the profile's sources, already under the header
        children: links.isEmpty ? null : links,
      ),
  ];
}

List<Widget> _travel(BuildContext context, WidgetRef ref, University u) {
  final l10n = context.l10n;
  final language = Localizations.localeOf(context).languageCode;
  return [
    _Section(
      title: l10n.uniSectionLocation,
      sources: u.location == null ? const [] : u.sourcesOf(u.location!.sources),
      children: switch (u.location) {
        null => null,
        final location => [
          _IconLine(icon: Icons.place_rounded, text: location.address.of(language)),
          // the district is in English only in the guide: in Bangla, the division alone (D-056)
          _IconLine(
            icon: Icons.map_rounded,
            text: language == 'bn'
                ? l10n.division(location.division)
                : '${location.district}, ${l10n.division(location.division)}',
          ),
          const SizedBox(height: AppSpacing.sm),
          PillButton(
            label: l10n.uniOpenInMaps,
            icon: Icons.near_me_rounded,
            tone: PillTone.secondary,
            onPressed: () => openLink(
              context,
              ref,
              mapsUri(location.lat, location.lng, u.name.of(language)),
              copy: '${location.address.of(language)} (${location.lat}, ${location.lng})',
              copiedMessage: l10n.uniAddressCopied,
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
              for (final (i, route) in u.transport.indexed) ...[
                if (i > 0) const Divider(height: AppSpacing.lg),
                _RouteTile(route),
              ],
              const SizedBox(height: AppSpacing.sm),
              _Note(l10n.uniApproximate),
            ],
    ),
  ];
}

Widget _living(BuildContext context, University u) {
  final l10n = context.l10n;
  final language = Localizations.localeOf(context).languageCode;
  return _Section(
    title: l10n.uniSectionLiving, // a heading to land on (the tab's name isn't one)
    sources: u.sourcesOf({...?u.halls?.sources, ...?u.living?.sources}.toList()),
    children: u.halls == null && u.living == null
        ? null
        : [
            if (u.halls case final halls?) ...[
              if (halls.count case final count?) _IconLine(icon: Icons.apartment_rounded, text: l10n.uniHalls(count)),
              if (halls.capacity case final capacity?)
                _IconLine(icon: Icons.bed_rounded, text: l10n.uniHallCapacity(capacity)),
              if (halls.note case final note?) _Block(Text(note.of(language))),
            ],
            if (u.living case final living?) ...[
              if (u.halls != null) const Divider(height: AppSpacing.lg),
              if (l10n.costRange(living.monthlyMinBdt, living.monthlyMaxBdt) case final cost?)
                _IconLine(
                  icon: Icons.payments_rounded,
                  text: living.monthlyMinBdt != null && living.monthlyMaxBdt != null
                      ? l10n.uniLivingMonthly(living.monthlyMinBdt!, living.monthlyMaxBdt!)
                      : cost,
                  strong: true,
                ),
              _Block(Text(living.note.of(language))),
              const SizedBox(height: AppSpacing.xs),
              _Note(l10n.uniApproximate),
            ],
          ],
  );
}

/// The name on the brand gradient (F098): the monogram, the name (and in the other language when it differs), what
/// kind of university, since when and where, and the website.
class _Hero extends ConsumerWidget {
  const _Hero(this.u);

  final University u;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final p = u.profile;
    final name = u.name.of(language);
    final other = language == 'bn' ? u.name.en : u.name.bn;
    final roomy = MediaQuery.textScalerOf(context).scale(1) < 1.6;
    final short = u.shortOf(language);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GradientHero(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (roomy) ...[
                    // Silent: the app bar above already says the short name.
                    ExcludeSemantics(child: UniversityMonogram(u, size: 64, onHero: true)),
                    const SizedBox(width: AppSpacing.md + 2),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          container: true, // the name alone is the heading, not the chips with it
                          child: Text(
                            name,
                            style: theme.textTheme.headlineSmall?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        if (!roomy && short != null)
                          _Block(Text(short, style: theme.textTheme.bodyLarge?.copyWith(color: Colors.white))),
                        // Read in the page's language only: the other script in the wrong voice helps no one.
                        if (other != name)
                          ExcludeSemantics(
                            child: Text(other, style: theme.textTheme.bodyLarge?.copyWith(color: Colors.white)),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md + 2),
              _Block(
                Wrap(
                  key: const Key('uni-hero-chips'),
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    _HeroChip(l10n.ownership(p.ownership)),
                    _HeroChip(l10n.category(p.category)),
                    if (p.established case final year?) _HeroChip(l10n.uniEstablished(localDigits('$year', language))),
                  ],
                ),
              ),
              if (p.website case final url?) ...[
                const SizedBox(height: AppSpacing.md),
                Semantics(
                  link: true,
                  container: true,
                  child: Material(
                    color: heroChipShade,
                    shape: const StadiumBorder(side: BorderSide(color: AppPalette.heroOutline)),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => openLink(context, ref, url),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: AppSizes.minTapTarget),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.language_rounded, size: 18, color: Colors.white),
                              const SizedBox(width: AppSpacing.sm),
                              Flexible(
                                child: Text(
                                  l10n.uniWebsite,
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.xs),
                              const Icon(Icons.open_in_new_rounded, size: 16, color: Colors.white),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        // The header's facts are the profile's: its sources right under them, whichever tab is open.
        const SizedBox(height: AppSpacing.sm),
        SourceLines(u.sourcesOf(p.sources)),
      ],
    );
  }
}

class _HeroChip extends StatelessWidget {
  const _HeroChip(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const ShapeDecoration(
      color: heroChipShade,
      shape: StadiumBorder(side: BorderSide(color: AppPalette.heroOutline)),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md - 2, vertical: AppSpacing.xs + 1),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w700),
      ),
    ),
  );
}

/// A titled section (F098: its facts on a card); [title] null when the tab's name says it. [children] null → "Not
/// yet collected" (Q-36). [sources] under the content. [carded] false: the children are cards themselves.
class _Section extends StatelessWidget {
  const _Section({required this.sources, required this.children, this.title, this.carded = true});

  final String? title;
  final List<GuideSource> sources;
  final List<Widget>? children;
  final bool carded;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final body = children == null
        ? AppCard(child: _Note(context.l10n.uniNotCollected))
        : carded
        ? AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ...children!,
                if (sources.isNotEmpty) ...[const SizedBox(height: AppSpacing.sm), SourceLines(sources)],
              ],
            ),
          )
        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children!);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title case final title?) ...[
            Semantics(
              header: true,
              container: true,
              child: Text(title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          body,
        ],
      ),
    );
  }
}

/// A fact as a label and its value, side by side when both fit (F098).
class _FactRow extends StatelessWidget {
  const _FactRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm - 2),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: AppSpacing.md,
          runSpacing: 2,
          children: [
            Text(label, style: theme.textTheme.bodyMedium?.copyWith(color: BrandColors.of(context).muted)),
            Text(value, style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }
}

/// A line of text after a small icon in the primary colour (the icon is decoration: the words say it all).
class _IconLine extends StatelessWidget {
  const _IconLine({required this.icon, required this.text, this.strong = false});

  final IconData icon;
  final String text;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _Block(
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(icon, size: 18, color: theme.colorScheme.primary),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                text,
                style: strong ? theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700) : null,
              ),
            ),
          ],
        ),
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
    return _Block(Text(text, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)));
  }
}

/// Its own node for TalkBack (F098): the facts of one line or block are read on their own and in screen order,
/// never pooled with the cards around them ahead of their heading.
class _Block extends StatelessWidget {
  const _Block(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(container: true, child: child);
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
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Semantics(
                header: true,
                container: true,
                child: Text(
                  unit.name.of(language),
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              if (state != null) _Block(state),
            ],
          ),
          _Note(l10n.uniSession(localDigits(unit.session, language))),
          const SizedBox(height: AppSpacing.sm),
          if (window != null) _IconLine(icon: Icons.event_rounded, text: window, strong: true),
          if (unit.examDate case final d?) _IconLine(icon: Icons.edit_note_rounded, text: l10n.uniExamOn(date(d))),
          if (unit.examNote case final note?)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 18 + AppSpacing.sm),
              child: _Note(note.of(language)),
            ),
          if (unit.seats case final seats?) _IconLine(icon: Icons.event_seat_rounded, text: l10n.uniSeats(seats)),
          if (unit.applicationFeeBdt case final fee?) _IconLine(icon: Icons.payments_rounded, text: l10n.uniFee(fee)),
          if (unit.eligibility case final e?) _IconLine(icon: Icons.checklist_rounded, text: e.of(language)),
          if (unit.circular case final url?) ...[const SizedBox(height: AppSpacing.md), _CircularButton(url)],
          const SizedBox(height: AppSpacing.sm),
          SourceLines(u.sourcesOf(unit.sources)),
        ],
      ),
    );
  }
}

/// The unit's official circular (F098): a second-level pill button that opens it (TalkBack hears a button).
class _CircularButton extends ConsumerWidget {
  const _CircularButton(this.url);

  final Uri url;

  @override
  Widget build(BuildContext context, WidgetRef ref) => PillButton(
    label: context.l10n.uniCircular,
    icon: Icons.description_rounded,
    tone: PillTone.secondary,
    onPressed: () => openLink(context, ref, url),
  );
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
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: theme.colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: Icon(travelIcon(route.mode), color: theme.colorScheme.onPrimaryContainer, size: 22),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${l10n.travelMode(route.mode)} · ${l10n.uniFrom(route.origin.of(language))}',
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  Text(route.description.of(language)),
                  if (cost != null)
                    Text(
                      cost,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w800,
                      ),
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
        _Block(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final d in items)
                Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Text('•  ${d.of(language)}')),
            ],
          ),
        ),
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
