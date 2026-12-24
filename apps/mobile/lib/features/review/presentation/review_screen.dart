import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/content/rich_field.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/filter_pill.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/rich_question.dart';
import '../../../core/widgets/rise.dart';
import '../../../core/widgets/status_chip.dart';
import '../../../domain/grading.dart' show Outcome;
import '../../exam/data/exam_screens_data.dart';
import '../../exam/domain/exam_paper.dart';
import '../../exam/presentation/exam_text.dart';
import '../../papers/data/catalog.dart' show Label;
import '../../result/data/result_data.dart' show ResultNotFound;
import '../data/review_data.dart';
import '../domain/review.dart';

/// Every question of a submitted attempt with the student's answer, the correct answer and the explanation (FR-5.2),
/// filtered by all / wrong / not answered / flagged and by subject (FR-5.3). Outcomes are shown with colour, icon and
/// words (Rule E5). `/review/:attemptId?filter=wrong&subject=physics`.
class ReviewScreen extends ConsumerWidget {
  const ReviewScreen({required this.attemptId, this.filter = ReviewFilter.all, this.subject, super.key});

  final String attemptId;
  final ReviewFilter filter;
  final String? subject;

  /// [ReviewFilter] from the route's `filter` (unknown or missing: all).
  static ReviewFilter filterFrom(String? name) =>
      ReviewFilter.values.firstWhere((f) => f.name == name, orElse: () => ReviewFilter.all);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final view = ref.watch(reviewProvider(attemptId));
    return Scaffold(
      appBar: AppTopBar(title: null), // the title is a heading in the page: an app bar title is cut at text scale 2.0
      body: SafeArea(
        child: switch (view) {
          AsyncData(:final value) => _Review(view: value, filter: filter, subject: subject),
          AsyncError(:final error) => _Failed(
            message: switch (error) {
              ResultNotFound() => l10n.resultNotFound,
              ReviewPaperUnreadable() => l10n.reviewPaperUnreadable,
              _ => l10n.reviewLoadFailed,
            },
            onRetry: error is ResultNotFound || error is ReviewPaperUnreadable
                ? null
                : () => ref.invalidate(reviewProvider(attemptId)),
          ),
          _ => Center(
            child: Semantics(label: l10n.reviewLoading, child: const CircularProgressIndicator()),
          ),
        },
      ),
    );
  }
}

class _Review extends ConsumerStatefulWidget {
  const _Review({required this.view, required this.filter, required this.subject});

  final ReviewView view;
  final ReviewFilter filter;
  final String? subject;

  @override
  ConsumerState<_Review> createState() => _ReviewState();
}

class _ReviewState extends ConsumerState<_Review> {
  late ReviewFilter _filter = widget.filter;
  late String? _subject = _known(widget.subject);
  final _scroll = ScrollController();

  /// A subject of this paper, or null (all) for one it doesn't have.
  String? _known(String? subject) => subjectsOf(widget.view.items).contains(subject) ? subject : null;

  @override
  void didUpdateWidget(_Review old) {
    super.didUpdateWidget(old);
    // Opened again with other filters (another link to the same attempt): those apply.
    if (old.filter != widget.filter || old.subject != widget.subject) {
      _filter = widget.filter;
      _subject = _known(widget.subject);
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _set({ReviewFilter? filter, String? subject, bool clearSubject = false}) {
    setState(() {
      _filter = filter ?? _filter;
      _subject = clearSubject ? null : (subject ?? _subject);
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final names = ref.watch(subjectNamesProvider).value;
    final paper = widget.view.paper;
    final items = widget.view.items;
    final shown = filtered(items, _filter, _subject);
    final counts = filterCounts(items, _subject);
    final letters = optionLetters(context, paper.language);
    String n(int value) => localDigits('$value', language);
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(l10n.reviewTitle, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
        ),
        const SizedBox(height: AppSpacing.xs),
        // Where the paper comes from, as the bundle words it (FR-3.4, Rule A4).
        Text(paper.sourceIn(language), style: theme.textTheme.bodySmall?.copyWith(color: brand.muted)),
        const SizedBox(height: AppSpacing.md),
        Text(l10n.reviewFiltersLabel, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          children: [
            for (final f in ReviewFilter.values)
              FilterPill(
                label: switch (f) {
                  ReviewFilter.all => l10n.reviewFilterAll(n(counts[f]!)),
                  ReviewFilter.wrong => l10n.reviewFilterWrong(n(counts[f]!)),
                  ReviewFilter.blank => l10n.reviewFilterBlank(n(counts[f]!)),
                  ReviewFilter.flagged => l10n.reviewFilterFlagged(n(counts[f]!)),
                },
                selected: _filter == f,
                onSelected: () => _set(filter: f),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          children: [
            FilterPill(
              label: l10n.reviewSubjectAll,
              selected: _subject == null,
              onSelected: () => _set(clearSubject: true),
            ),
            for (final s in subjectsOf(items))
              FilterPill(
                label: subjectName(names, s, language),
                selected: _subject == s,
                onSelected: () => _set(subject: s),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
      ],
    );
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.all(AppSpacing.lg),
      itemCount: 1 + (shown.isEmpty ? 1 : shown.length),
      itemBuilder: (context, index) {
        if (index == 0) return Rise(child: header);
        if (shown.isEmpty) {
          return AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(l10n.reviewNone, style: theme.textTheme.bodyLarge),
                const SizedBox(height: AppSpacing.md),
                PillButton(
                  label: l10n.reviewShowAll,
                  tone: PillTone.secondary,
                  onPressed: () => _set(filter: ReviewFilter.all, clearSubject: true),
                ),
              ],
            ),
          );
        }
        final card = _Question(item: shown[index - 1], letters: letters, names: names);
        // Only the first few rise in: a Rise keeps its card alive, and a paper has up to a hundred.
        return index <= 3 ? Rise(delay: Rise.stagger * index, child: card) : card;
      },
    );
  }
}

/// One question: heading, outcome, stem, the options with "Your answer" / "Correct answer", the explanation.
class _Question extends StatelessWidget {
  const _Question({required this.item, required this.letters, required this.names});

  final ReviewItem item;
  final List<String> letters;
  final Map<String, Label>? names;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final brand = BrandColors.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final q = item.question;
    final rawExplanation = q.json['explanation'];
    final explanation = _field(rawExplanation);
    final bonusReason = q.json['bonus_reason'];
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: AppCard(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    l10n.reviewQuestion(localDigits('${q.num}', language)),
                    style: theme.textTheme.titleMedium?.copyWith(color: scheme.primary, fontWeight: FontWeight.w800),
                  ),
                ),
                _Outcome(item: item),
                _Chip(subjectName(names, q.subject, language)),
              ],
            ),
            if (q.bonus && !q.held && bonusReason is String && bonusReason.trim().isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(l10n.reviewBonusReason(bonusReason.trim()), style: theme.textTheme.bodyMedium),
            ],
            // The student's own flag is grey, never the amber of "under review, not scored".
            if (item.flagged) ...[
              const SizedBox(height: AppSpacing.sm),
              _Line(icon: Icons.flag_outlined, color: brand.muted, text: l10n.reviewFlagged),
            ],
            const SizedBox(height: AppSpacing.md),
            // Normal weight, as in the exam: a bold stem would make its maths bold, and bold can mean a vector.
            if (_field(q.json['stem']) case final stem?)
              RichQuestion(stem, style: theme.textTheme.bodyLarge?.copyWith(height: 1.5)),
            if (q.json['svg'] != null) ...[const SizedBox(height: AppSpacing.sm), Notice(message: l10n.figureNotShown)],
            const SizedBox(height: AppSpacing.md),
            for (final (i, choice) in choices.indexed) _Option(item: item, choice: choice, letter: letters[i]),
            if (item.choice == null && !q.held) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(l10n.reviewNotAnswered, style: theme.textTheme.bodyMedium?.copyWith(color: brand.muted)),
            ],
            if (q.held) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(l10n.reviewHeldNote, style: theme.textTheme.bodyMedium?.copyWith(color: brand.muted)),
            ],
            const SizedBox(height: AppSpacing.md),
            _Explanation(
              // A held question's explanation can name the disputed answer: hidden while it is under review (Q-20).
              child: q.held
                  ? Text(l10n.reviewHeldExplanation, style: theme.textTheme.bodyMedium?.copyWith(color: brand.muted))
                  : explanation != null
                  ? RichQuestion(explanation, style: theme.textTheme.bodyMedium?.copyWith(height: 1.6))
                  : Text(
                      // There is one this build can't show: never say there is none.
                      rawExplanation == null ? l10n.reviewNoExplanation : l10n.reviewExplanationUnreadable,
                      style: theme.textTheme.bodyMedium?.copyWith(color: brand.muted),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

RichField? _field(Object? raw) {
  if (raw == null) return null;
  try {
    return RichField.fromJson(raw);
  } on FormatException {
    return null; // ExamPaper.parse already refused a paper whose stem or options aren't rich fields; an explanation
    // this build can't read is said so where it is shown
  }
}

/// The question's outcome as colour + icon + words (Rule E5; Mobile_Guidelines §5).
class _Outcome extends StatelessWidget {
  const _Outcome({required this.item});

  final ReviewItem item;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final q = item.question;
    final (icon, tone, text) = q.held
        ? (Icons.info_outline, ChipTone.warning, l10n.resultHeld)
        : q.bonus
        ? (Icons.card_giftcard, ChipTone.success, l10n.reviewBonus) // the mark is everyone's (Q-14: no key to compare)
        : switch (item.outcome) {
            Outcome.right => (Icons.check_circle, ChipTone.success, l10n.reviewCorrect),
            Outcome.wrong => (Icons.cancel, ChipTone.danger, l10n.reviewWrong),
            _ => (Icons.remove_circle_outline, ChipTone.neutral, l10n.resultBlank),
          };
    return Semantics(
      container: true,
      label: text,
      excludeSemantics: true,
      child: StatusChip(label: text, icon: icon, tone: tone),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.icon, required this.color, required this.text});

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium?.copyWith(color: color, fontWeight: FontWeight.w600);
    return Semantics(
      container: true,
      label: text,
      excludeSemantics: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: MediaQuery.textScalerOf(context).scale(20)),
          const SizedBox(width: AppSpacing.sm),
          Expanded(child: Text(text, style: style)),
        ],
      ),
    );
  }
}

/// An option, with "Your answer" (in the outcome's colour) and "Correct answer" (green) where they apply.
class _Option extends StatelessWidget {
  const _Option({required this.item, required this.choice, required this.letter});

  final ReviewItem item;
  final String choice;
  final String letter;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = theme.extension<AnswerColors>()!;
    final q = item.question;
    final mine = item.choice == choice;
    final correct = item.correct == choice;
    final mineColor = q.held || q.bonus
        ? scheme.primary
        : (item.outcome == Outcome.right ? colors.correct : colors.wrong);
    final brand = BrandColors.of(context);
    final edge = correct ? colors.correct : (mine ? mineColor : brand.border);
    // The letter's circle is filled in the option's colour where it is marked, outlined where it isn't.
    final filled = correct || mine;
    final tags = [if (mine) l10n.reviewYourAnswer, if (correct) l10n.reviewCorrectAnswer];
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Semantics(
        container: true,
        label: l10n.reviewOptionLabel(letter, [for (final t in tags) ', $t'].join()),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: filled ? Color.alphaBlend(edge.withValues(alpha: 0.08), brand.card) : brand.card,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: edge, width: correct || mine ? 2 : 1),
          ),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ExcludeSemantics(
                      child: _Letter(letter: letter, color: filled ? edge : null),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: switch (_field((q.json['options'] as Map<String, Object?>?)?[choice])) {
                        final field? => RichQuestion(field, style: theme.textTheme.bodyLarge),
                        null => const SizedBox.shrink(),
                      },
                    ),
                  ],
                ),
                if (tags.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.sm),
                  ExcludeSemantics(
                    child: Wrap(
                      spacing: AppSpacing.md,
                      runSpacing: AppSpacing.xs,
                      children: [
                        if (mine)
                          _Tag(
                            icon: correct || q.held || q.bonus ? Icons.person : Icons.close,
                            color: mineColor,
                            text: l10n.reviewYourAnswer,
                          ),
                        if (correct) _Tag(icon: Icons.check, color: colors.correct, text: l10n.reviewCorrectAnswer),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.icon, required this.color, required this.text});

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, color: color, size: MediaQuery.textScalerOf(context).scale(18)),
      const SizedBox(width: AppSpacing.xs),
      Flexible(
        child: Text(text, style: Theme.of(context).textTheme.labelLarge?.copyWith(color: color)),
      ),
    ],
  );
}

class _Chip extends StatelessWidget {
  const _Chip(this.name);

  final String name;

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(color: brand.ground, borderRadius: BorderRadius.circular(AppRadius.pill)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: AppSpacing.xs),
        child: Text(
          name,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(color: brand.muted, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

/// An option's letter in a circle: filled with [color] where the option is marked (your answer, the correct one),
/// outlined otherwise. It grows with the text, so the letter always fits.
class _Letter extends StatelessWidget {
  const _Letter({required this.letter, required this.color});

  final String letter;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final size = 34 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0);
    final fill = color;
    final ink = fill == null ? brand.muted : _inkOn(fill);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: fill,
        border: fill == null ? Border.all(color: theme.colorScheme.outline, width: 2) : null,
      ),
      child: Text(
        letter,
        style: theme.textTheme.titleSmall?.copyWith(color: ink, fontWeight: FontWeight.w800),
      ),
    );
  }
}

/// White or the dark ink, whichever stands out more on [fill] (a mid-tone answer colour fools a brightness guess).
Color _inkOn(Color fill) {
  double contrast(Color a, Color b) {
    final (l1, l2) = (a.computeLuminance(), b.computeLuminance());
    return (l1 > l2 ? l1 + 0.05 : l2 + 0.05) / (l1 > l2 ? l2 + 0.05 : l1 + 0.05);
  }

  return contrast(Colors.white, fill) >= contrast(AppPalette.inkLight, fill) ? Colors.white : AppPalette.inkLight;
}

/// The explanation, in a soft primary-tinted box under the options.
class _Explanation extends StatelessWidget {
  const _Explanation({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final brand = BrandColors.of(context);
    return DecoratedBox(
      key: const ValueKey('review-explanation'),
      decoration: BoxDecoration(
        color: Color.alphaBlend(scheme.primary.withValues(alpha: 0.08), brand.card),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Row(
                children: [
                  ExcludeSemantics(
                    child: Icon(
                      Icons.lightbulb_outline,
                      color: scheme.primary,
                      size: MediaQuery.textScalerOf(context).scale(18),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Flexible(
                    child: Text(
                      context.l10n.reviewExplanation,
                      style: theme.textTheme.titleSmall?.copyWith(color: scheme.primary, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            child,
          ],
        ),
      ),
    );
  }
}

class _Failed extends StatelessWidget {
  const _Failed({required this.message, required this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
            const SizedBox(height: AppSpacing.md),
            if (onRetry case final retry?) PillButton(label: l10n.tryAgain, onPressed: retry),
            TextButton(onPressed: () => context.go(Routes.home), child: Text(l10n.examBackHome)),
          ],
        ),
      ),
    );
  }
}
