import 'dart:math' as math;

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
import '../../../domain/exact.dart';
import '../../course_home/domain/home.dart' show SubjectTally;
import '../../exam/data/exam_screens_data.dart';
import '../../flashcards/data/flashcard_controller.dart';
import '../../mistakes/data/mistakes_data.dart';
import '../../mistakes/domain/mistakes.dart';
import '../../progress/data/progress_data.dart';
import '../../progress/domain/progress.dart' show weakSubjects;
import '../data/drill_controller.dart';
import '../data/practice_data.dart';
import '../domain/drill.dart';

/// Questions in a quick quiz and in a drill started from a recommended subject (F096).
const quickQuizCount = 10;

/// Subjects the hub recommends at most (F096).
const recommendedMax = 2;

/// Practice (FR-6.1, F096): the hub. The weakest subjects so far (a tap drills one), a quick quiz across every
/// subject, flash cards, a mock (Past papers), "Fix my mistakes" and the subject drill, from the target's downloaded
/// papers, the never-answered questions first, with the answer and the explanation after each one. [subject]
/// preselects a subject (e.g. from Progress, FR-7.3).
class PracticeScreen extends ConsumerWidget {
  const PracticeScreen({this.subject, super.key});

  final String? subject;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final setup = ref.watch(practiceSetupProvider);
    return Scaffold(
      appBar: AppTopBar(title: l10n.practiceTitle),
      body: SafeArea(
        child: switch (setup) {
          AsyncData(:final value) => _Setup(setup: value, subject: subject),
          AsyncError() => _Failed(onRetry: () => ref.invalidate(practiceSetupProvider)),
          _ => Center(
            child: Semantics(label: l10n.practiceLoading, child: const CircularProgressIndicator()),
          ),
        },
      ),
    );
  }
}

class _Setup extends ConsumerStatefulWidget {
  const _Setup({required this.setup, required this.subject});

  final PracticeSetup setup;
  final String? subject;

  @override
  ConsumerState<_Setup> createState() => _SetupState();
}

/// One drill starts at a time from Practice: a quick tap on two starts must not open two. Refused while a start is in
/// flight, and while a drill or a deck is open: the screen pushed for it takes a moment to cover Practice, and taps
/// still reach Practice meanwhile. The flag is held only while a start is in flight, and both controllers drop an open
/// drill or deck on any session change, so a drill route removed without a pop (a sign-out redirect) can never leave
/// the buttons stuck.
final _drillStartingProvider = NotifierProvider<_DrillStarting, bool>(_DrillStarting.new);

class _DrillStarting extends Notifier<bool> {
  @override
  bool build() => false;

  /// Takes the guard; false when a start is already running or a drill or deck is open.
  bool take() {
    final drill = ref.read(drillControllerProvider);
    final deck = ref.read(flashcardControllerProvider);
    if (state || (drill != null && !drill.finished) || (deck != null && !deck.done)) return false;
    state = true;
    return true;
  }

  void release() => state = false;
}

/// What is starting (one at a time); a recommended subject starts as its subject id.
enum _Start { quick, drill, flash, mistakes }

class _SetupState extends ConsumerState<_Setup> {
  late String? _subject = _initial();
  int _count = drillCounts.first;

  /// The start in flight: a [_Start], or the recommended subject being drilled.
  Object? _busy;

  /// The flash cards sheet is open: nothing else starts meanwhile (a quick second tap would start a drill under it).
  bool _picking = false;
  bool _failed = false;
  bool _mistakesEmpty = false;

  String? _initial() {
    final subjects = widget.setup.subjects;
    if (subjects.containsKey(widget.subject)) return widget.subject;
    return subjects.keys.firstOrNull;
  }

  @override
  void didUpdateWidget(_Setup old) {
    super.didUpdateWidget(old);
    if (old.subject != widget.subject || !widget.setup.subjects.containsKey(_subject)) _subject = _initial();
  }

  /// Opens a drill or a deck with [open], then its screen at [route]; one at a time ([_drillStartingProvider]).
  Future<void> _run(Object which, Future<void> Function() open, String route) async {
    if (_busy != null || _picking) return;
    final guard = ref.read(_drillStartingProvider.notifier);
    if (!guard.take()) return;
    setState(() {
      _busy = which;
      _failed = false;
      _mistakesEmpty = false;
    });
    try {
      await open();
      guard.release();
      if (mounted) await context.push(route);
    } on DrillEmpty {
      if (!mounted) return;
      if (which == _Start.mistakes) {
        // The count was stale (e.g. a set was removed): say there is nothing to fix and count again.
        ref.invalidate(mistakesToFixProvider);
        setState(() => _mistakesEmpty = true);
      } else {
        setState(() => _failed = true);
      }
    } on Object {
      if (mounted) setState(() => _failed = true);
    } finally {
      guard.release();
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _drill(Object which, {required String? subject, required int count}) => _run(
    which,
    () => ref
        .read(drillControllerProvider.notifier)
        .start(
          courseId: widget.setup.courseId,
          subject: subject,
          count: count,
          papers: widget.setup.papers,
          texts: widget.setup.texts,
        ),
    Routes.drill,
  );

  Future<void> _mistakes() => _run(
    _Start.mistakes,
    () => ref
        .read(drillControllerProvider.notifier)
        .startMistakes(courseId: widget.setup.courseId, papers: widget.setup.papers, texts: widget.setup.texts),
    Routes.drill,
  );

  /// Flash cards (FR-6.3, F054): the subject and the number of cards are chosen in a sheet first.
  Future<void> _flash() async {
    final subject = _subject;
    if (_busy != null || _picking || subject == null) return;
    _picking = true;
    final ({String subject, int count})? picked;
    try {
      picked = await showModalBottomSheet<({String subject, int count})>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (context) => _FlashPicker(subjects: widget.setup.subjects, subject: subject, count: _count),
      );
    } finally {
      _picking = false;
    }
    final choice = picked;
    if (choice == null || !mounted) return;
    await _run(
      _Start.flash,
      () => ref
          .read(flashcardControllerProvider.notifier)
          .start(
            courseId: widget.setup.courseId,
            subject: choice.subject,
            count: choice.count,
            papers: widget.setup.papers,
          ),
      Routes.flashcards,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.extension<AnswerColors>()!;
    final language = Localizations.localeOf(context).languageCode;
    final subjects = widget.setup.subjects;
    if (subjects.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Notice(message: l10n.practiceNoPapers),
          const SizedBox(height: AppSpacing.md),
          PillButton(
            label: l10n.practiceGoToPapers,
            icon: Icons.description_outlined,
            tone: PillTone.secondary,
            onPressed: () => context.go(Routes.papers),
          ),
        ],
      );
    }
    // Unknown (loading, or the store can't be read) shows no count and can't be started, never a wrong "nothing to
    // fix".
    final mistakes = ref.watch(mistakesToFixProvider).value;
    // The weakest subjects with enough answers (FR-7.3's rule), only those this phone can drill.
    final activity = ref.watch(progressProvider).value?.progress.activity;
    final recommended = [
      for (final s in weakSubjects(activity?.subjects ?? const []))
        if (subjects.containsKey(s.subject)) s,
    ].take(recommendedMax).toList();
    var step = 0;
    Widget rise(Widget child) => Rise(delay: Rise.stagger * step++, child: child);
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        if (recommended.isNotEmpty) ...[
          rise(
            _Recommended(
              subjects: recommended,
              busy: _busy,
              counts: subjects,
              onDrill: (s) => _drill(s, subject: s, count: quickQuizCount),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
        ],
        rise(
          _HubTiles(
            tiles: [
              _HubTile(
                key: const ValueKey('hub-quick'),
                icon: Icons.bolt_rounded,
                title: l10n.practiceQuickTitle,
                // At most what this phone can drill (a quick quiz never has more).
                subtitle: l10n.practiceQuickSubtitle(
                  localDigits('${math.min(quickQuizCount, subjects.values.fold(0, (a, b) => a + b))}', language),
                ),
                primary: true,
                loading: _busy == _Start.quick,
                onTap: () => _drill(_Start.quick, subject: null, count: quickQuizCount),
              ),
              _HubTile(
                key: const ValueKey('hub-flash'),
                icon: Icons.style_rounded,
                tint: theme.colorScheme.secondary,
                title: l10n.flashStart,
                subtitle: l10n.practiceFlashSubtitle,
                loading: _busy == _Start.flash,
                onTap: _flash,
              ),
              _HubTile(
                key: const ValueKey('hub-mock'),
                icon: Icons.timer_outlined,
                tint: theme.colorScheme.primary,
                title: l10n.practiceMockTitle,
                subtitle: l10n.practiceMockSubtitle,
                onTap: () => context.go(Routes.papers),
              ),
              _HubTile(
                key: const ValueKey('hub-mistakes'),
                icon: Icons.replay_rounded,
                tint: colors.wrong,
                title: l10n.mistakesTitle,
                subtitle: switch (mistakes) {
                  null => null,
                  0 => l10n.mistakesNone,
                  final n => l10n.mistakesCount(n),
                },
                detail: (mistakes ?? 0) > 0 ? l10n.mistakesAtATime(mistakesPerSession) : null,
                loading: _busy == _Start.mistakes,
                onTap: (mistakes ?? 0) > 0 ? _mistakes : null,
              ),
            ],
          ),
        ),
        if (_mistakesEmpty && mistakes != 0) ...[
          const SizedBox(height: AppSpacing.md),
          Notice(message: l10n.mistakesNone),
        ],
        if (_failed) ...[
          const SizedBox(height: AppSpacing.md),
          Notice(message: l10n.practiceStartFailed, isError: true),
        ],
        const SizedBox(height: AppSpacing.lg),
        rise(
          _DrillCard(
            subjects: subjects,
            subject: _subject,
            count: _count,
            onSubject: (s) => setState(() => _subject = s),
            onCount: (n) => setState(() => _count = n),
            starting: _busy == _Start.drill,
            onStart: () {
              final subject = _subject;
              if (subject != null) _drill(_Start.drill, subject: subject, count: _count);
            },
          ),
        ),
      ],
    );
  }
}

/// The weakest subjects so far (F096): each with the share answered right as a bar and a number; a tap drills
/// [quickQuizCount] questions in it. On the theme's ink, so it stands apart from the cards.
class _Recommended extends ConsumerWidget {
  const _Recommended({required this.subjects, required this.counts, required this.busy, required this.onDrill});

  final List<SubjectTally> subjects;

  /// subject → the questions this phone can drill in it (a drill of 10 has fewer when there are fewer).
  final Map<String, int> counts;
  final Object? busy;
  final ValueChanged<String> onDrill;

  /// The target icon's colour on the card's ink: yellow on the light theme's dark ink, deep amber on the dark
  /// theme's light ink (3:1 or more on both, theme test).
  static Color accentOf(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? AppPalette.heldLight : AppPalette.bestFill;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final names = ref.watch(subjectNamesProvider).value;
    final fill = brand.ink;
    final ink = brand.ground;
    final scale = MediaQuery.textScalerOf(context);
    return DecoratedBox(
      key: const ValueKey('hub-recommended'),
      decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(AppRadius.lg)),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(
                  child: Icon(Icons.track_changes_rounded, color: accentOf(context), size: scale.scale(20)),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      l10n.practiceRecommendedTitle,
                      style: theme.textTheme.titleMedium?.copyWith(color: ink, fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(l10n.practiceRecommendedFrom, style: theme.textTheme.bodySmall?.copyWith(color: ink)),
            for (final s in subjects) ...[
              const SizedBox(height: AppSpacing.md),
              _RecommendedRow(
                key: ValueKey('recommended-${s.subject}'),
                name: subjectName(names, s.subject, language),
                percent: s.percent!,
                count: math.min(quickQuizCount, counts[s.subject] ?? 0),
                language: language,
                fill: fill,
                ink: ink,
                loading: busy == s.subject,
                onTap: () => onDrill(s.subject),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _RecommendedRow extends StatelessWidget {
  const _RecommendedRow({
    required this.name,
    required this.percent,
    required this.count,
    required this.language,
    required this.fill,
    required this.ink,
    required this.loading,
    required this.onTap,
    super.key,
  });

  final String name;
  final Exact percent;

  /// Questions a tap drills.
  final int count;
  final String language;
  final Color fill;
  final Color ink;
  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final shown = localDigits(percent.format(1), language);
    final share = (double.tryParse(percent.format(1)) ?? 0) / 100;
    return Semantics(
      button: true,
      label: l10n.practiceRecommendedRow(name, shown, localDigits('$count', language)),
      excludeSemantics: true,
      onTap: loading ? null : onTap,
      child: Material(
        color: Color.alphaBlend(ink.withValues(alpha: 0.08), fill),
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: InkWell(
          onTap: loading ? null : onTap,
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSizes.minTapTarget),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          spacing: AppSpacing.sm,
                          children: [
                            Text(
                              name,
                              style: theme.textTheme.titleSmall?.copyWith(color: ink, fontWeight: FontWeight.w700),
                            ),
                            Text(
                              l10n.practicePercent(shown),
                              key: const ValueKey('recommended-percent'),
                              style: theme.textTheme.titleSmall?.copyWith(
                                color: ink,
                                fontWeight: FontWeight.w800,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                          child: SizedBox(
                            height: 6,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                ColoredBox(color: ink.withValues(alpha: 0.18)),
                                FractionallySizedBox(
                                  alignment: AlignmentDirectional.centerStart,
                                  widthFactor: share.clamp(0.0, 1.0),
                                  child: DecoratedBox(decoration: BoxDecoration(gradient: brand.accentGradient)),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  if (loading)
                    SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2, color: ink))
                  else
                    Icon(Icons.chevron_right_rounded, color: ink, size: MediaQuery.textScalerOf(context).scale(20)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The hub's tiles, two side by side when every word of their titles fits half the width, else one under another
/// (a large text size, Bangla); each row as tall as its tallest tile.
class _HubTiles extends StatelessWidget {
  const _HubTiles({required this.tiles});

  final List<_HubTile> tiles;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const gap = AppSpacing.md;
      final half = (constraints.maxWidth - gap) / 2;
      final fits = tiles.every((t) => t.widestWord(context) <= half);
      if (!fits) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, t) in tiles.indexed) ...[if (i > 0) const SizedBox(height: gap), t],
          ],
        );
      }
      return Column(
        children: [
          for (var i = 0; i < tiles.length; i += 2) ...[
            if (i > 0) const SizedBox(height: gap),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: tiles[i]),
                  const SizedBox(width: gap),
                  Expanded(child: i + 1 < tiles.length ? tiles[i + 1] : const SizedBox.shrink()),
                ],
              ),
            ),
          ],
        ],
      );
    },
  );
}

/// One way to practise: a tinted icon, its name and a line on what it is. The first (the quick quiz) is on the
/// gradient. Disabled without [onTap] (nothing to fix, or not known yet).
class _HubTile extends StatelessWidget {
  const _HubTile({
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.detail,
    this.tint,
    this.primary = false,
    this.loading = false,
    super.key,
  });

  final IconData icon;
  final String title;
  final String? subtitle;

  /// A second, smaller line under [subtitle].
  final String? detail;
  final Color? tint;
  final bool primary;
  final bool loading;
  final VoidCallback? onTap;

  static const double _icon = 40;

  static TextStyle _titleStyle(ThemeData theme) => theme.textTheme.titleMedium!.copyWith(fontWeight: FontWeight.w800);

  /// The width the widest word of the title (or the icon) needs: a word is never split.
  double widestWord(BuildContext context) {
    final style = _titleStyle(Theme.of(context));
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    var widest = _icon;
    for (final word in title.split(' ')) {
      final painter = TextPainter(
        text: TextSpan(text: word, style: style),
        textDirection: direction,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      if (painter.width > widest) widest = painter.width;
      painter.dispose();
    }
    return widest + 2 * AppSpacing.lg + 2;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final enabled = onTap != null;
    final ink = primary ? Colors.white : brand.ink;
    final muted = primary ? Colors.white : brand.muted;
    final iconColor = primary ? Colors.white : (tint ?? theme.colorScheme.primary);
    final square = primary
        ? Colors.white.withValues(alpha: 0.18)
        : Color.alphaBlend(iconColor.withValues(alpha: 0.12), brand.card);
    final radius = BorderRadius.circular(AppRadius.card);
    final body = Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: _icon,
            height: _icon,
            decoration: BoxDecoration(color: square, borderRadius: BorderRadius.circular(AppRadius.sm)),
            alignment: Alignment.center,
            child: loading
                ? SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2, color: iconColor))
                : Icon(icon, color: iconColor, size: 22),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(title, style: _titleStyle(theme).copyWith(color: ink)),
          if (subtitle != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(subtitle!, style: theme.textTheme.bodySmall?.copyWith(color: muted)),
          ],
          if (detail != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(detail!, style: theme.textTheme.labelSmall?.copyWith(color: muted)),
          ],
        ],
      ),
    );
    return Semantics(
      button: true,
      enabled: enabled,
      label: [title, ?subtitle, ?detail].join(', '),
      excludeSemantics: true,
      onTap: loading ? null : onTap,
      // Not dimmed when it can't be tapped: its words say why (nothing to fix yet) and must stay readable.
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: primary ? brand.heroGradient : null,
          color: primary ? null : brand.card,
          borderRadius: radius,
          border: primary ? null : Border.all(color: brand.border),
          boxShadow: primary ? brand.glow : brand.cardShadow,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(onTap: loading ? null : onTap, borderRadius: radius, child: body),
        ),
      ),
    );
  }
}

/// The subject drill (FR-6.1): a subject, a number of questions, and Start.
class _DrillCard extends StatelessWidget {
  const _DrillCard({
    required this.subjects,
    required this.subject,
    required this.count,
    required this.onSubject,
    required this.onCount,
    required this.starting,
    required this.onStart,
  });

  final Map<String, int> subjects;
  final String? subject;
  final int count;
  final ValueChanged<String> onSubject;
  final ValueChanged<int> onCount;
  final bool starting;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final colors = theme.extension<AnswerColors>()!;
    return AppCard(
      key: const ValueKey('hub-drill'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ExcludeSemantics(
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: Color.alphaBlend(colors.correct.withValues(alpha: 0.12), brand.card),
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  alignment: Alignment.center,
                  child: Icon(Icons.show_chart_rounded, color: colors.correct, size: 22),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    l10n.practiceDrillHeading,
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(l10n.practiceDrillIntro, style: theme.textTheme.bodyMedium?.copyWith(color: brand.muted)),
          const SizedBox(height: AppSpacing.lg),
          _SubjectCountChoice(
            subjects: subjects,
            subject: subject,
            count: count,
            countLabel: l10n.practiceCountLabel,
            onSubject: onSubject,
            onCount: onCount,
          ),
          const SizedBox(height: AppSpacing.lg),
          PillButton(label: l10n.practiceStart, icon: Icons.play_arrow_rounded, loading: starting, onPressed: onStart),
        ],
      ),
    );
  }
}

/// The subject and number chips, shared by the drill card and the flash cards sheet; says when the subject has
/// fewer questions than asked for.
class _SubjectCountChoice extends ConsumerWidget {
  const _SubjectCountChoice({
    required this.subjects,
    required this.subject,
    required this.count,
    required this.countLabel,
    required this.onSubject,
    required this.onCount,
  });

  final Map<String, int> subjects;
  final String? subject;
  final int count;
  final String countLabel;
  final ValueChanged<String> onSubject;
  final ValueChanged<int> onCount;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final names = ref.watch(subjectNamesProvider).value;
    final available = subjects[subject] ?? 0;
    TextStyle? heading() => theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(l10n.practiceSubjectLabel, style: heading())),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          children: [
            for (final MapEntry(key: s, value: n) in subjects.entries)
              FilterPill(
                label: l10n.practiceSubjectChip(subjectName(names, s, language), localDigits('$n', language)),
                selected: subject == s,
                onSelected: () => onSubject(s),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        Semantics(header: true, child: Text(countLabel, style: heading())),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          children: [
            for (final n in drillCounts)
              FilterPill(
                label: l10n.practiceCountChip(localDigits('$n', language)),
                selected: count == n,
                onSelected: () => onCount(n),
              ),
          ],
        ),
        if (available < count) ...[
          const SizedBox(height: AppSpacing.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeSemantics(
                child: Icon(Icons.info_outline, color: brand.muted, size: MediaQuery.textScalerOf(context).scale(18)),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  l10n.practiceOnlyAvailable(available),
                  style: theme.textTheme.bodyMedium?.copyWith(color: brand.muted),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Flash cards' choice (F096): a subject and a number of cards; returns them, or nothing when closed.
class _FlashPicker extends StatefulWidget {
  const _FlashPicker({required this.subjects, required this.subject, required this.count});

  final Map<String, int> subjects;
  final String subject;
  final int count;

  @override
  State<_FlashPicker> createState() => _FlashPickerState();
}

class _FlashPickerState extends State<_FlashPicker> {
  late String _subject = widget.subject;
  late int _count = widget.count;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(l10n.flashStart, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              l10n.practiceFlashSubtitle,
              style: theme.textTheme.bodyMedium?.copyWith(color: BrandColors.of(context).muted),
            ),
            const SizedBox(height: AppSpacing.lg),
            _SubjectCountChoice(
              subjects: widget.subjects,
              subject: _subject,
              count: _count,
              countLabel: l10n.flashCountLabel,
              onSubject: (s) => setState(() => _subject = s),
              onCount: (n) => setState(() => _count = n),
            ),
            const SizedBox(height: AppSpacing.lg),
            PillButton(
              label: l10n.flashBegin,
              icon: Icons.style_rounded,
              onPressed: () => Navigator.of(context).pop((subject: _subject, count: _count)),
            ),
          ],
        ),
      ),
    );
  }
}

class _Failed extends StatelessWidget {
  const _Failed({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.practiceLoadFailed, textAlign: TextAlign.center),
            const SizedBox(height: AppSpacing.md),
            PillButton(label: l10n.tryAgain, onPressed: onRetry),
          ],
        ),
      ),
    );
  }
}
