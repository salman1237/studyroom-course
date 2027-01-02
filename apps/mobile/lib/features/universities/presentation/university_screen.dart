import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/icons.dart';
import '../../../app/theme/motion.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/bubbles/bubble_field.dart';
import '../../../core/bubbles/bubble_glyphs.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/platform/links.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/bubble_message.dart';
import '../../../core/widgets/demo_badge.dart';
import '../../../core/widgets/figure_row.dart';
import '../../../core/widgets/filter_pill.dart';
import '../../../core/widgets/icon_line.dart';
import '../../../core/widgets/option_bubble.dart';
import '../../../core/widgets/page_top.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/round_icon_button.dart';
import '../../../core/widgets/sheet_hero.dart';
import '../../../core/widgets/sheet_page.dart';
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
    void back() => context.canPop() ? context.pop() : context.go(Routes.universities);
    Widget plain(Widget body) => SafeArea(
      child: Column(
        children: [
          PageTop(title: l10n.uniTitle, onBack: back),
          Expanded(
            child: Center(child: SingleChildScrollView(child: body)),
          ),
        ],
      ),
    );
    return Scaffold(
      body: switch (guide) {
        AsyncData() when university != null => SheetPage(
          color: universityColor(university),
          child: _Page(university, onBack: back),
        ),
        AsyncData() => plain(BubbleMessage(picture: BubblePictures.search, title: l10n.uniNotFound)),
        AsyncError(:final error) => plain(
          BubbleMessage(
            picture: BubblePictures.cloud,
            announce: true,
            title: guideLoadFailed(l10n, error),
            action: PillButton(label: l10n.tryAgain, expand: false, onPressed: () => ref.invalidate(guideProvider)),
          ),
        ),
        _ => plain(const CircularProgressIndicator()),
      },
    );
  }
}

enum _Tab { overview, admission, living }

/// The page in three parts (Redesign 3.0, F109): at a glance (facts, departments, rankings, links), admission (the
/// units), and living and travel. Admission first: what a student comes for.
class _Page extends ConsumerStatefulWidget {
  const _Page(this.u, {required this.onBack});

  final University u;
  final VoidCallback onBack;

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
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + AppSpacing.xl),
      children: [
        _Hero(u, onBack: widget.onBack),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                label: l10n.uniSectionsLabel,
                container: true,
                explicitChildNodes: true,
                child: Wrap(
                  key: const Key('uni-sections'),
                  spacing: AppSpacing.sm,
                  children: [
                    for (final tab in _Tab.values)
                      FilterPill(
                        label: switch (tab) {
                          _Tab.overview => l10n.uniTabOverview,
                          _Tab.admission => l10n.uniSectionAdmission,
                          _Tab.living => l10n.uniTabLiving,
                        },
                        selected: _tab == tab,
                        onSelected: () => setState(() => _tab = tab),
                      ),
                  ],
                ),
              ),
              // A short fade between tabs (300 ms, none under Reduce Motion).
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
                    _Tab.living => [_living(context, u), ..._travel(context, ref, u)],
                  },
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              // The facts at the top and in "at a glance" are the profile's: its sources, whichever part is open.
              SourceLines(u.sourcesOf(u.profile.sources)),
            ],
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
    if (p.website case final url?) _LinkRow(icon: AppIcons.web, label: l10n.uniWebsite, uri: url),
    if (p.wikipedia case final url?) _LinkRow(icon: AppIcons.book, label: l10n.uniWikipedia, uri: url),
    for (final h in p.helplines) ...[
      if (h.phone case final phone?)
        _LinkRow(
          icon: AppIcons.call,
          label: '${h.label.of(language)} · ${localDigits(phone, language)}',
          semantics: l10n.uniCall('${h.label.of(language)}, ${localDigits(phone, language)}'),
          uri: telUri(phone),
        ),
      if (h.email case final email?)
        _LinkRow(
          icon: AppIcons.mail,
          label: '${h.label.of(language)} · $email',
          semantics: l10n.uniEmail('${h.label.of(language)}, $email'),
          uri: mailUri(email),
        ),
    ],
  ];
  return [
    const SizedBox(height: AppSpacing.lg),
    FigureRow([
      if (p.established case final year?) Figure(value: localDigits('$year', language), label: l10n.uniFigureFounded),
      if (u.units.isNotEmpty)
        Figure(value: localDigits('${u.units.length}', language), label: l10n.uniFigureUnits(u.units.length)),
      if (u.halls?.count case final count?)
        Figure(value: localDigits('$count', language), label: l10n.uniFigureHalls(count)),
    ]),
    const SizedBox(height: AppSpacing.md),
    IconLine(
      icon: AppIcons.universities,
      title: '${l10n.ownership(p.ownership)}, ${l10n.category(p.category)}',
      body: switch (p.admissionTest) {
        final test? => l10n.admissionTest(test),
        null => null,
      },
    ),
    if (u.campus case final campus? when campus.intro != null || campus.facilities != null)
      _Section(
        title: l10n.uniSectionAbout,
        sources: u.sourcesOf(campus.sources),
        children: [
          if (campus.intro case final intro?) _Block(Text(intro.of(language))),
          if (campus.facilities case final has?) ...[
            if (campus.intro != null) const SizedBox(height: AppSpacing.sm),
            _IconLine(icon: AppIcons.building, text: l10n.uniCampusHas(has.of(language))),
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
                _FactRow(
                  label: '${r.name} ${localDigits('${r.year}', language)}',
                  value: localDigits(r.rank, language),
                ),
            ],
    ),
    _Section(
      title: l10n.uniSectionLinks,
      sources: const [], // the profile's sources, at the foot of the page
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
          _IconLine(icon: AppIcons.place, text: location.address.of(language)),
          // the district is in English only in the guide: in Bangla, the division alone (D-056)
          _IconLine(
            icon: AppIcons.map,
            text: language == 'bn'
                ? l10n.division(location.division)
                : '${location.district}, ${l10n.division(location.division)}',
          ),
          const SizedBox(height: AppSpacing.sm),
          PillButton(
            label: l10n.uniOpenInMaps,
            icon: AppIcons.navigate,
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
      sources: u.sourcesOf(
        {for (final r in u.transport) ...r.sources, if (u.campus?.directions != null) ...u.campus!.sources}.toList(),
      ),
      children: u.transport.isEmpty && u.campus?.directions == null
          ? null
          : [
              if (u.campus?.directions case final how?) ...[
                _Block(Text(how.of(language))),
                if (u.transport.isNotEmpty) const Divider(height: AppSpacing.lg),
              ],
              for (final (i, route) in u.transport.indexed) ...[
                if (i > 0) const Divider(height: AppSpacing.lg),
                _RouteTile(route),
              ],
              if (u.transport.isNotEmpty) ...[const SizedBox(height: AppSpacing.sm), _Note(l10n.uniApproximate)],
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
              if (halls.count case final count?) _IconLine(icon: AppIcons.building, text: l10n.uniHalls(count)),
              if (halls.capacity case final capacity?)
                _IconLine(icon: AppIcons.bed, text: l10n.uniHallCapacity(capacity)),
              if (halls.note case final note?) _Block(Text(note.of(language))),
            ],
            if (u.living case final living?) ...[
              if (u.halls != null) const Divider(height: AppSpacing.lg),
              if (l10n.costRange(living.monthlyMinBdt, living.monthlyMaxBdt) case final cost?)
                _IconLine(
                  icon: AppIcons.cost,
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

/// The university on its own colour: the short name in bubbles (a building when the guide has none) and the full name,
/// in the other language too when it differs.
class _Hero extends StatelessWidget {
  const _Hero(this.u, {required this.onBack});

  final University u;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final language = Localizations.localeOf(context).languageCode;
    final name = u.name.of(language);
    final other = language == 'bn' ? u.name.en : u.name.bn;
    final short = u.shortName?.en;
    return SheetHero(
      color: universityColor(u),
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(34)),
      padding: const EdgeInsets.only(bottom: 22),
      child: Builder(
        builder: (context) {
          final text = Theme.of(context).textTheme;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(10, AppSpacing.xs, 14, AppSpacing.xs),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    RoundIconButton(
                      icon: AppIcons.arrowBack,
                      tooltip: context.l10n.back,
                      ground: Colors.transparent,
                      onPressed: onBack,
                    ),
                    const GuestBadge(),
                  ],
                ),
              ),
              BubbleField(
                short == null ? placeBubbles(BubblePictures.university, 20, 14) : writeBubbles(short, width: 20),
                key: const Key('uni-hero-name'),
                margin: 1,
                marks: true,
                animate: true,
                semanticLabel: short,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(header: true, container: true, child: Text(name, style: text.headlineMedium)),
                    // Read in the page's language only: the other script in the wrong voice helps no one.
                    if (other != name) ExcludeSemantics(child: Text(other, style: text.bodyLarge)),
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
        ? _Note(context.l10n.uniNotCollected)
        : carded
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ...children!,
              if (sources.isNotEmpty) ...[const SizedBox(height: AppSpacing.sm), SourceLines(sources)],
            ],
          )
        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children!);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title case final title?) ...[
            Semantics(header: true, container: true, child: Text(title, style: theme.textTheme.titleLarge)),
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
    final brand = BrandColors.of(context);
    final days = unit.examDate?.daysFrom(today); // to the exam
    final StatusChip? state;
    if (applicationOpen(unit, today)) {
      state = StatusChip(label: l10n.uniApplyNow, icon: AppIcons.calendarOpen, tone: ChipTone.success);
    } else if (closes != null && closes < today) {
      state = StatusChip(label: l10n.uniApplyClosed, icon: AppIcons.calendarClosed);
    } else {
      state = null;
    }
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (unit.id.length <= 4 && MediaQuery.textScalerOf(context).scale(1) < 1.6) ...[
                DecoratedBox(
                  decoration: BoxDecoration(shape: BoxShape.circle, color: brand.ground),
                  child: OptionBubble(label: unit.id, size: 56, fontSize: unit.id.length > 1 ? 16 : 24),
                ),
                const SizedBox(width: 14),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      container: true,
                      child: Text(unit.name.of(language), style: theme.textTheme.titleLarge?.copyWith(height: 1.25)),
                    ),
                    _Note(l10n.uniSession(localDigits(unit.session, language))),
                    if (state != null) ...[const SizedBox(height: AppSpacing.xs), _Block(state)],
                  ],
                ),
              ),
              if (days != null && days >= 0) ...[
                const SizedBox(width: AppSpacing.sm),
                _Block(
                  days <= 1
                      ? Text(l10n.daysUntil(days), style: theme.textTheme.titleMedium)
                      : Column(
                          children: [
                            Text(
                              localDigits('$days', language),
                              style: theme.textTheme.headlineSmall?.copyWith(height: 1.2),
                            ),
                            Text(l10n.uniDaysWord(days), style: theme.textTheme.bodySmall),
                          ],
                        ),
                ),
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          if (window != null) _IconLine(icon: AppIcons.calendar, text: window, strong: true),
          if (unit.examDate case final d?) _IconLine(icon: AppIcons.pencil, text: l10n.uniExamOn(date(d))),
          if (unit.examNote case final note?)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 18 + AppSpacing.sm),
              child: _Note(note.of(language)),
            ),
          if (unit.seats case final seats?) _IconLine(icon: AppIcons.seat, text: l10n.uniSeats(seats)),
          if (unit.applicationFeeBdt case final fee?) _IconLine(icon: AppIcons.cost, text: l10n.uniFee(fee)),
          if (unit.eligibility case final e?) _IconLine(icon: AppIcons.checklist, text: e.of(language)),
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
    icon: AppIcons.externalLink,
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
              width: 46,
              height: 46,
              decoration: BoxDecoration(color: theme.colorScheme.primaryContainer, shape: BoxShape.circle),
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
              Icon(AppIcons.externalLink, size: 18, color: theme.colorScheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
