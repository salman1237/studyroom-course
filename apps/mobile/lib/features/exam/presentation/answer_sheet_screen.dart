import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/motion.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/auth/session.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/demo_badge.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/pill_button.dart';
import '../data/exam_controller.dart';
import '../data/exam_screens_data.dart';
import '../domain/exam_paper.dart';
import 'exam_text.dart';

/// The answer sheet (FR-4.3), Redesign 2.0 (F094): the time left; how many questions are answered, flagged and blank;
/// subject tabs; every question as a numbered cell (answered filled, blank outlined, flagged with an amber dot, the
/// question the exam shows ringed); a note on the blanks and Submit exam. A cell returns to the exam at that question
/// (the route pops with its index); Submit exam pops with [submitPicked], and the exam asks before handing in, as its
/// own Submit does. Every count comes from the running exam (none invented).
class AnswerSheetScreen extends ConsumerStatefulWidget {
  const AnswerSheetScreen({required this.attemptId, this.current, super.key});

  final String attemptId;

  /// The index of the question the exam shows (ringed); null when not known (opened from a link).
  final int? current;

  /// What the route pops with for Submit exam (never a question's index).
  static const int submitPicked = -1;

  @override
  ConsumerState<AnswerSheetScreen> createState() => _AnswerSheetScreenState();
}

class _AnswerSheetScreenState extends ConsumerState<AnswerSheetScreen> {
  /// The subject shown; null for all.
  String? _subject;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final exam = ref.watch(examControllerProvider).value;
    final names = ref.watch(subjectNamesProvider).value;
    if (exam == null || exam.attemptId != widget.attemptId || exam.submitted) {
      return Scaffold(
        appBar: AppTopBar(title: l10n.omrTitle),
        body: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Notice(message: l10n.examNotRunning),
        ),
      );
    }
    final paper = exam.paper;
    final letters = optionLetters(context, paper.language);
    final subjects = <String>{for (final q in paper.questions) q.subject}.toList(); // in paper order
    final subject = subjects.contains(_subject) ? _subject : null;
    final total = paper.questions.length;
    // Both counted over the paper's own questions, so the three tiles always add up to the paper.
    final answered = paper.questions.where((q) => exam.answers.containsKey(q.id)).length;
    final flagged = paper.questions.where((q) => exam.flags.contains(q.id)).length;
    final blank = total - answered;
    final time = timeLeftText(exam.remaining, language);
    final low = exam.remaining <= const Duration(minutes: 5);
    final guest = ref.watch(sessionProvider).value is GuestSession;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.md, AppSpacing.lg, AppSpacing.sm),
              child: Row(
                children: [
                  IconButton(
                    tooltip: l10n.omrBack,
                    onPressed: () => context.pop(),
                    icon: const Icon(Icons.chevron_left_rounded),
                    constraints: const BoxConstraints.tightFor(
                      width: AppSizes.minTapTarget,
                      height: AppSizes.minTapTarget,
                    ),
                    style: IconButton.styleFrom(
                      backgroundColor: brand.card,
                      side: BorderSide(color: brand.border),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.sm + 2)),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  // The title, then the Demo badge (FR-1.2) and the time; they wrap under it at large text rather than
                  // squeeze the title into broken words.
                  Expanded(
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.xs,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            l10n.omrTitle,
                            style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                          ),
                        ),
                        Wrap(
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.xs,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (guest) const DemoBadge(),
                            _TimeLeft(time: time, label: l10n.examTimeLeftLabel(time), low: low),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.lg),
                children: [
                  _Counts(answered: answered, flagged: flagged, blank: blank, language: language),
                  const SizedBox(height: AppSpacing.md),
                  _SubjectTabs(
                    tabs: [(null, l10n.omrAllSubjects), for (final s in subjects) (s, subjectName(names, s, language))],
                    selected: subject,
                    onSelected: (s) => setState(() => _subject = s),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AnimatedSwitcher(
                    duration: AppMotion.of(context, AppDurations.short),
                    child: _Grid(
                      key: ValueKey('omr-grid-${subject ?? ''}'),
                      numbers: [for (final q in paper.questions) localDigits('${q.num}', language)],
                      cells: [
                        for (final (i, q) in paper.questions.indexed)
                          if (subject == null || q.subject == subject)
                            _Cell(
                              number: localDigits('${q.num}', language),
                              semanticsNumber: q.num,
                              letter: switch (exam.answers[q.id]) {
                                final choice? => letters[choices.indexOf(choice)],
                                null => null,
                              },
                              flagged: exam.flags.contains(q.id),
                              current: i == widget.current,
                              onTap: () => context.pop(i),
                            ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  const _Legend(key: Key('omr-legend')),
                ],
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                color: brand.card,
                border: Border(top: BorderSide(color: brand.border)),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.md, AppSpacing.lg, AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      blank > 0 ? l10n.omrBlankNote(blank) : l10n.examSubmitAllAnswered,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(color: brand.muted),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    PillButton(
                      key: const ValueKey('omr-submit'),
                      label: l10n.omrSubmit,
                      onPressed: () => context.pop(AnswerSheetScreen.submitPicked),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The time left, as on the exam (red with a filled timer in the last 5 minutes, never colour alone).
class _TimeLeft extends StatelessWidget {
  const _TimeLeft({required this.time, required this.label, required this.low});

  final String time;
  final String label;
  final bool low;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final color = low ? theme.colorScheme.error : theme.colorScheme.primary;
    return Semantics(
      key: const ValueKey('omr-timer'),
      label: label,
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Color.alphaBlend(color.withValues(alpha: low ? 0.14 : 0.10), brand.card),
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs + 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(low ? Icons.timer_rounded : Icons.timer_outlined, color: color, size: 18),
              const SizedBox(width: AppSpacing.xs),
              Text(
                time,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Answered (brand), flagged (amber) and blank (plain) as three tiles: side by side when the longest word of their
/// labels fits a third of the width, else one under another, so a word is never split.
class _Counts extends StatelessWidget {
  const _Counts({required this.answered, required this.flagged, required this.blank, required this.language});

  final int answered;
  final int flagged;
  final int blank;
  final String language;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final brand = BrandColors.of(context);
    final amber = (theme.extension<AnswerColors>() ?? AnswerColors.light).held;
    final labelStyle = theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700);
    final tiles = <_CountTile>[
      _CountTile(
        const Key('omr-count-answered'),
        answered,
        l10n.omrLegendAnswered,
        fill: scheme.primary,
        ink: scheme.onPrimary, // white on indigo in light; dark ink on the lighter indigo of the dark theme (NFR-A3)
        edge: scheme.primary,
      ),
      _CountTile(
        const Key('omr-count-flagged'),
        flagged,
        l10n.omrLegendFlagged,
        fill: Color.alphaBlend(amber.withValues(alpha: 0.12), brand.card),
        ink: amber,
        edge: amber.withValues(alpha: 0.6),
      ),
      _CountTile(
        const Key('omr-count-blank'),
        blank,
        l10n.omrLegendBlank,
        fill: brand.card,
        ink: brand.ink,
        edge: brand.border,
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = AppSpacing.sm;
        const pad = AppSpacing.md;
        final third = (constraints.maxWidth - 2 * gap) / 3 - 2 * pad - 2;
        final scaler = MediaQuery.textScalerOf(context);
        final direction = Directionality.of(context);
        double widest(String text) =>
            [for (final word in text.split(RegExp(r'\s+'))) _measure(word, labelStyle, direction, scaler)]
                .fold(0, (a, b) => a > b ? a : b);
        final sideBySide = tiles.every((t) => widest(t.label) <= third);
        Widget tile(_CountTile t) => Semantics(
          key: t.key,
          container: true,
          label: l10n.omrCount(t.count, t.label),
          excludeSemantics: true,
          child: Container(
            padding: const EdgeInsets.all(pad),
            decoration: BoxDecoration(
              color: t.fill,
              borderRadius: BorderRadius.circular(AppRadius.md + 2),
              border: Border.all(color: t.edge),
            ),
            child: Flex(
              direction: sideBySide ? Axis.vertical : Axis.horizontal,
              crossAxisAlignment: sideBySide ? CrossAxisAlignment.start : CrossAxisAlignment.center,
              children: [
                Text(
                  localDigits('${t.count}', language),
                  style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800, color: t.ink),
                ),
                if (!sideBySide) const SizedBox(width: AppSpacing.md),
                Flexible(
                  fit: sideBySide ? FlexFit.loose : FlexFit.tight,
                  child: Text(t.label, style: labelStyle?.copyWith(color: t.ink)),
                ),
              ],
            ),
          ),
        );
        if (!sideBySide) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, t) in tiles.indexed) ...[if (i > 0) const SizedBox(height: gap), tile(t)],
            ],
          );
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, t) in tiles.indexed) ...[if (i > 0) const SizedBox(width: gap), Expanded(child: tile(t))],
            ],
          ),
        );
      },
    );
  }
}

class _CountTile {
  const _CountTile(this.key, this.count, this.label, {required this.fill, required this.ink, required this.edge});

  final Key key;
  final int count;
  final String label;
  final Color fill;
  final Color ink;
  final Color edge;
}

/// [text]'s width on one line in [style] at the student's text size.
double _measure(String text, TextStyle? style, TextDirection direction, TextScaler scaler) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: direction,
    textScaler: scaler,
    maxLines: 1,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}

/// The subjects as tabs on a grey track, the chosen one raised in white (Redesign 2.0), in one row that scrolls
/// sideways (the phone check: seven subjects wrapped onto three rows took a third of the screen). A tapped tab cut off
/// at either edge is scrolled fully into view, within the row only (the page never moves); each is at least 48 dp tall and TalkBack hears it as selected or not.
class _SubjectTabs extends StatelessWidget {
  /// Scrolls the tab at [context] fully into view when it is cut off at the start or the end of its row. Only the
  /// row's own scroll position moves, never the page's.
  static void _reveal(BuildContext context, Duration duration) {
    final tab = context.findRenderObject();
    final row = Scrollable.maybeOf(context, axis: Axis.horizontal);
    final rowBox = row?.context.findRenderObject();
    if (tab is! RenderBox || row == null || rowBox is! RenderBox) return;
    final start = tab.localToGlobal(Offset.zero, ancestor: rowBox).dx;
    final cutAtLeft = start < 0;
    final cutAtRight = start + tab.size.width > rowBox.size.width;
    if (!cutAtLeft && !cutAtRight) return;
    // The policies follow the scroll axis, whose start is on the left, or on the right in a right-to-left row.
    final rtl = Directionality.of(context) == TextDirection.rtl;
    unawaited(
      row.position.ensureVisible(
        tab,
        duration: duration,
        alignmentPolicy: cutAtLeft != rtl
            ? ScrollPositionAlignmentPolicy.keepVisibleAtStart
            : ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      ),
    );
  }

  const _SubjectTabs({required this.tabs, required this.selected, required this.onSelected});

  final List<(String?, String)> tabs;
  final String? selected;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final dark = theme.brightness == Brightness.dark;
    final duration = AppMotion.of(context, AppDurations.short);
    Widget tab(String? value, String label) {
      final on = value == selected;
      return Builder(
        builder: (context) => Semantics(
          key: ValueKey('omr-tab-${value ?? 'all'}'),
          button: true,
          selected: on,
          child: AnimatedContainer(
            duration: duration,
            decoration: BoxDecoration(
              color: on ? brand.card : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadius.sm),
              boxShadow: on ? brand.cardShadow : null,
            ),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                borderRadius: BorderRadius.circular(AppRadius.sm),
                onTap: () {
                  onSelected(value);
                  _reveal(context, duration);
                },
                child: Container(
                  constraints: const BoxConstraints(minHeight: AppSizes.minTapTarget),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
                  child: Text(
                    label,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: on ? theme.colorScheme.primary : brand.muted,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(AppSpacing.xs),
      decoration: BoxDecoration(
        color: dark ? brand.border : AppPalette.trackLight,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: SingleChildScrollView(
        key: const ValueKey('omr-tabs'),
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final (i, (value, label)) in tabs.indexed) ...[
              if (i > 0) const SizedBox(width: AppSpacing.xs),
              tab(value, label),
            ],
          ],
        ),
      ),
    );
  }
}

/// The cells in a card, as many to a row as fit (up to six), each as wide as the others and wide enough for the
/// paper's widest number on one line at the student's text size (e.g. "120" at 2.0).
class _Grid extends StatelessWidget {
  const _Grid({required this.cells, required this.numbers, super.key});

  final List<_Cell> cells;

  /// Every question number of the paper, as shown (the widest sizes the columns; digits differ in width).
  final List<String> numbers;

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    final style = _Cell.numberStyle(context);
    final direction = Directionality.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final number = {...numbers}.map((n) => _measure(n, style, direction, scaler)).fold(0.0, (a, b) => a > b ? a : b);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: brand.card,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: brand.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: LayoutBuilder(
          builder: (context, constraints) {
            const gap = AppSpacing.sm;
            // The number plus the ring (2 + 2 on each side) and the cell's padding (2 on each side), with a little
            // air; never under 48 dp.
            final least = (number + 16).clamp(AppSizes.minTapTarget, double.infinity);
            final columns = ((constraints.maxWidth + gap) / (least + gap)).floor().clamp(1, 6);
            final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [for (final c in cells) SizedBox(width: width, child: c)],
            );
          },
        ),
      ),
    );
  }
}

/// The four cell looks, with words (the cells say their state to TalkBack themselves).
class _Legend extends StatelessWidget {
  const _Legend({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final primary = theme.colorScheme.primary;
    final amber = (theme.extension<AnswerColors>() ?? AnswerColors.light).held;
    Widget item(BoxDecoration mark, double size, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox.square(
          dimension: 16,
          child: Center(
            child: DecoratedBox(
              decoration: mark,
              child: SizedBox.square(dimension: size),
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.xs + 2),
        // Wraps at large text sizes.
        Flexible(
          child: Text(text, style: theme.textTheme.bodySmall?.copyWith(color: brand.muted)),
        ),
      ],
    );
    BoxDecoration square({Color? fill, Color? edge, double width = 1.5}) => BoxDecoration(
      color: fill,
      borderRadius: BorderRadius.circular(5),
      border: edge == null ? null : Border.all(color: edge, width: width),
    );
    return ExcludeSemantics(
      child: Wrap(
        spacing: AppSpacing.lg,
        runSpacing: AppSpacing.sm,
        children: [
          item(square(fill: primary), 14, l10n.omrLegendAnswered),
          item(square(fill: brand.card, edge: theme.colorScheme.outline), 14, l10n.omrLegendBlank),
          item(BoxDecoration(color: amber, shape: BoxShape.circle), 10, l10n.omrLegendFlagged),
          item(square(edge: brand.ink, width: 2), 14, l10n.omrLegendCurrent),
        ],
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({
    required this.number,
    required this.semanticsNumber,
    required this.letter,
    required this.flagged,
    required this.current,
    required this.onTap,
  });

  final String number;
  final int semanticsNumber;

  /// The chosen option's printed letter; null when blank.
  final String? letter;
  final bool flagged;

  /// The question the exam shows: ringed, and selected for TalkBack.
  final bool current;
  final VoidCallback onTap;

  /// The number's style (the grid measures the widest number with it).
  static TextStyle? numberStyle(BuildContext context) =>
      Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final primary = theme.colorScheme.primary;
    final amber = (theme.extension<AnswerColors>() ?? AnswerColors.light).held;
    final answered = letter != null;
    final state = switch ((answered, flagged)) {
      (true, true) => l10n.omrAnsweredFlagged,
      (true, false) => l10n.omrStateAnswered,
      (false, true) => l10n.omrStateFlagged,
      (false, false) => l10n.omrStateBlank,
    };
    // On the filled cell, the theme's ink for the primary colour: white in light, dark in dark (NFR-A3).
    final ink = answered ? theme.colorScheme.onPrimary : brand.ink;
    final cell = Material(
      color: answered ? primary : brand.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.sm),
        side: answered ? BorderSide.none : BorderSide(color: theme.colorScheme.outline, width: 1.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSizes.minTapTarget),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs + 2, horizontal: 2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(number, maxLines: 1, softWrap: false, style: numberStyle(context)?.copyWith(color: ink)),
                Text(
                  letter ?? '–',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: answered ? ink : brand.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return Semantics(
      button: true,
      selected: current,
      label: l10n.omrCell(semanticsNumber, state),
      excludeSemantics: true,
      child: Stack(
        // The cell takes the column's whole width (a loose Stack would shrink it to its number).
        fit: StackFit.passthrough,
        clipBehavior: Clip.none,
        children: [
          // The ring sits just outside the cell, so the cell keeps its own look inside it.
          Container(
            key: current ? const ValueKey('omr-current') : null,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.sm + 3),
              border: Border.all(color: current ? brand.ink : Colors.transparent, width: 2),
            ),
            child: cell,
          ),
          if (flagged)
            PositionedDirectional(
              top: -1,
              end: -1,
              child: Container(
                key: const ValueKey('omr-flag-dot'),
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  color: amber,
                  shape: BoxShape.circle,
                  border: Border.all(color: brand.card, width: 2),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
