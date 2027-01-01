import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/icons.dart';
import '../../../app/theme/sheet.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/bubbles/bubble_field.dart';
import '../../../core/bubbles/bubble_glyphs.dart';
import '../../../core/content/rich_field.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/subjects/subject_look.dart';
import '../../../core/widgets/answer_parts.dart';
import '../../../core/widgets/filter_pill.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/option_bubble.dart';
import '../../../core/widgets/page_top.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/rich_question.dart';
import '../../../core/widgets/status_chip.dart';
import '../../../domain/grading.dart' show Outcome;
import '../../exam/data/exam_screens_data.dart';
import '../../exam/presentation/exam_text.dart';
import '../../papers/data/catalog.dart' show Label;
import '../../result/data/result_data.dart' show ResultNotFound;
import '../data/review_data.dart';
import '../domain/review.dart';
import 'report_question.dart';

/// Every question of a submitted attempt with the student's answer, the correct answer and the explanation (FR-5.2),
/// filtered by all / wrong / not answered / flagged and by subject (FR-5.3). Outcomes are shown with colour, icon and
/// words (Rule E5). `/review/:attemptId?filter=wrong&subject=physics&question=12`; `question` opens the list at that
/// question, with the earlier ones above it. Redesign 3.0 (F109): the questions one under another, each with its number
/// in a bubble filled in its outcome's colour, the options as in the exam, the explanation on the subject's soft colour.
class ReviewScreen extends ConsumerWidget {
  const ReviewScreen({required this.attemptId, this.filter = ReviewFilter.all, this.subject, this.question, super.key});

  final String attemptId;
  final ReviewFilter filter;
  final String? subject;

  /// The number of the question to open at.
  final int? question;

  /// [ReviewFilter] from the route's `filter` (unknown or missing: all).
  static ReviewFilter filterFrom(String? name) =>
      ReviewFilter.values.firstWhere((f) => f.name == name, orElse: () => ReviewFilter.all);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final view = ref.watch(reviewProvider(attemptId));
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            PageTop(
              title: l10n.reviewTitle,
              onBack: () => context.canPop() ? context.pop() : context.go(Routes.result(attemptId)),
            ),
            Expanded(
              child: switch (view) {
                // Read again (a correction arrived): the list stays on screen meanwhile, no spinner.
                AsyncValue(:final value?) when !view.hasError => _Review(
                  view: value,
                  filter: filter,
                  subject: subject,
                  question: question,
                ),
                AsyncError(:final error) => _Failed(
                  message: switch (error) {
                    ResultNotFound() => l10n.resultNotFound,
                    ReviewPaperUnreadable() => l10n.reviewPaperUnreadable,
                    ReviewAnswersWithheld() => l10n.reviewRankedWithheld,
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
          ],
        ),
      ),
    );
  }
}

class _Review extends ConsumerStatefulWidget {
  const _Review({required this.view, required this.filter, required this.subject, required this.question});

  final ReviewView view;
  final ReviewFilter filter;
  final String? subject;
  final int? question;

  @override
  ConsumerState<_Review> createState() => _ReviewState();
}

class _ReviewState extends ConsumerState<_Review> {
  late ReviewFilter _filter = widget.filter;
  late String? _subject = _known(widget.subject);
  late int? _question = widget.question;
  final _scroll = ScrollController();

  /// What the page opens at: the list grows up from here (the filters, the earlier questions) and down.
  static const _here = ValueKey('review-here');

  /// A subject of this paper, or null (all) for one it doesn't have.
  String? _known(String? subject) => subjectsOf(widget.view.items).contains(subject) ? subject : null;

  @override
  void didUpdateWidget(_Review old) {
    super.didUpdateWidget(old);
    // Opened again with other filters (another link to the same attempt): those apply.
    if (old.filter != widget.filter || old.subject != widget.subject || old.question != widget.question) {
      _filter = widget.filter;
      _question = widget.question;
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
      _question = null; // the new list starts at its top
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
          container: true,
          label: l10n.reviewFiltersLabel,
          explicitChildNodes: true,
          child: Wrap(
            spacing: AppSpacing.sm,
            children: [
              for (final f in const [ReviewFilter.wrong, ReviewFilter.blank, ReviewFilter.flagged, ReviewFilter.all])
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
        ),
        const SizedBox(height: AppSpacing.xs),
        // One row that scrolls sideways: seven subjects took three rows of the screen.
        SingleChildScrollView(
          key: const Key('review-subjects'),
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(
            spacing: AppSpacing.sm,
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
        ),
        const SizedBox(height: AppSpacing.sm),
        // Where the paper comes from, as the bundle words it (FR-3.4, Rule A4).
        Text(paper.sourceIn(language), style: theme.textTheme.bodySmall?.copyWith(color: brand.muted)),
      ],
    );
    Widget card(ReviewItem item) => _Question(
      key: ValueKey('review-question-${item.question.num}'),
      item: item,
      letters: letters,
      names: names,
      noteCode: paper.noteCode,
      release: paper.release,
    );
    final at = _question == null ? 0 : shown.indexWhere((item) => item.question.num == _question);
    final from = at < 0 ? 0 : at;
    const side = EdgeInsets.symmetric(horizontal: 20);
    final top = SliverPadding(
      key: from == 0 ? _here : null,
      padding: side,
      sliver: SliverToBoxAdapter(child: header),
    );
    return CustomScrollView(
      controller: _scroll,
      center: _here,
      slivers: [
        top,
        // Before the centre a list is laid out upwards: its first child is the one nearest to it.
        if (from > 0)
          SliverPadding(
            padding: side,
            sliver: SliverList.builder(itemCount: from, itemBuilder: (_, i) => card(shown[from - 1 - i])),
          ),
        SliverPadding(
          key: from == 0 ? null : _here,
          padding: side.copyWith(bottom: MediaQuery.paddingOf(context).bottom + AppSpacing.xl),
          sliver: shown.isEmpty
              ? SliverToBoxAdapter(child: _Nothing(() => _set(filter: ReviewFilter.all, clearSubject: true)))
              : SliverList.builder(itemCount: shown.length - from, itemBuilder: (_, i) => card(shown[from + i])),
        ),
      ],
    );
  }
}

/// No question under the chosen filters.
class _Nothing extends StatelessWidget {
  const _Nothing(this.onShowAll);

  final VoidCallback onShowAll;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final sheet = SheetColors.read(context);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xl),
      child: Column(
        children: [
          SizedBox(
            width: 170,
            child: BubbleField(placeBubbles(BubblePictures.tick, 13, 11), on: sheet.pen, ring: sheet.ring),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(l10n.reviewNone, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: AppSpacing.md),
          PillButton(label: l10n.reviewShowAll, tone: PillTone.secondary, onPressed: onShowAll),
        ],
      ),
    );
  }
}

/// One question: heading, outcome, stem, the options with "Your answer" / "Correct answer", the explanation, and
/// "Report this question" (F061) for the release this attempt was reviewed on.
class _Question extends StatelessWidget {
  const _Question({
    required this.item,
    required this.letters,
    required this.names,
    required this.noteCode,
    required this.release,
    super.key,
  });

  final ReviewItem item;
  final List<String> letters;
  final Map<String, Label>? names;
  final String noteCode;
  final String release;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final q = item.question;
    final rawExplanation = q.json['explanation'];
    final explanation = _field(rawExplanation);
    final bonusReason = q.json['bonus_reason'];
    final colors = AnswerColors.of(context);
    final (fill, onFill) = switch (item.shown) {
      Outcome.right => (colors.correctFill, colors.onFill),
      Outcome.wrong => (colors.wrongFill, colors.onFill),
      _ => (null, null),
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: brand.border)),
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: 22, bottom: AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // The number and the subject at the start, the outcome at the end; the words wrap when they don't fit.
            Row(
              children: [
                Semantics(
                  container: true,
                  header: true,
                  label: l10n.reviewQuestion(localDigits('${q.num}', language)),
                  excludeSemantics: true,
                  child: OptionBubble(
                    label: localDigits('${q.num}', language),
                    filled: fill != null,
                    fill: fill,
                    onFill: onFill,
                    size: 38,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        subjectName(names, q.subject, language),
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: SubjectLook.of(q.subject).colors(context).text,
                        ),
                      ),
                      _Outcome(item: item),
                    ],
                  ),
                ),
              ],
            ),
            if (q.bonus && !q.held && bonusReason is String && bonusReason.trim().isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(l10n.reviewBonusReason(bonusReason.trim()), style: theme.textTheme.bodyMedium),
            ],
            // The student's own flag is grey, never the amber of "under review, not scored".
            if (item.flagged) ...[
              const SizedBox(height: AppSpacing.sm),
              _Line(icon: AppIcons.flag, color: brand.muted, text: l10n.reviewFlagged),
            ],
            const SizedBox(height: AppSpacing.md),
            // Normal weight, as in the exam: a bold stem would make its maths bold, and bold can mean a vector.
            if (_field(q.json['stem']) case final stem?)
              RichQuestion(stem, style: theme.textTheme.bodyLarge?.copyWith(fontSize: 18, height: 1.5)),
            if (q.json['svg'] != null) ...[const SizedBox(height: AppSpacing.sm), Notice(message: l10n.figureNotShown)],
            const SizedBox(height: AppSpacing.md),
            for (final (i, choice) in q.options.indexed) _Option(item: item, choice: choice, letter: letters[i]),
            if (item.choice == null && !q.held) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(l10n.reviewNotAnswered, style: theme.textTheme.bodyMedium?.copyWith(color: brand.muted)),
            ],
            if (notScoredNote(context, q) case final note?) ...[
              const SizedBox(height: AppSpacing.xs),
              Notice(message: note), // F106: shown, never scored
            ] else if (q.held) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(l10n.reviewHeldNote, style: theme.textTheme.bodyMedium?.copyWith(color: brand.muted)),
            ],
            const SizedBox(height: AppSpacing.md),
            ExplanationBox(
              subject: q.subject,
              // A held question's explanation can name the disputed answer: hidden while it is under review (Q-20).
              child: q.held
                  ? Text(
                      q.notScored != null ? l10n.notScoredExplanation : l10n.reviewHeldExplanation,
                      style: theme.textTheme.bodyMedium?.copyWith(color: brand.muted),
                    )
                  : explanation != null
                  ? RichQuestion(explanation, style: theme.textTheme.bodyMedium?.copyWith(height: 1.6))
                  : Text(
                      // There is one this build can't show: never say there is none.
                      rawExplanation == null ? l10n.reviewNoExplanation : l10n.reviewExplanationUnreadable,
                      style: theme.textTheme.bodyMedium?.copyWith(color: brand.muted),
                    ),
            ),
            const SizedBox(height: AppSpacing.xs),
            ReportQuestionButton(noteCode: noteCode, release: release, questionId: q.id, number: '${q.num}'),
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
    final (icon, tone, text) = q.notScored != null
        ? (AppIcons.info, ChipTone.warning, l10n.notScoredChip) // F106
        : q.held
        ? (AppIcons.info, ChipTone.warning, l10n.resultHeld)
        : q.bonus
        ? (AppIcons.gift, ChipTone.success, l10n.reviewBonus) // the mark is everyone's (Q-14: no key to compare)
        : switch (item.outcome) {
            Outcome.right => (AppIcons.checkCircle, ChipTone.success, l10n.reviewCorrect),
            Outcome.wrong => (AppIcons.wrongCircle, ChipTone.danger, l10n.reviewWrong),
            _ => (AppIcons.blankCircle, ChipTone.neutral, l10n.resultBlank),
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
    final q = item.question;
    final options = q.json['options'];
    final field = options is Map ? _field(options[choice]) : null;
    return AnswerOption(
      letter: letter,
      mine: item.choice == choice,
      correct: item.correctOptions.contains(choice),
      unjudged: q.held || q.bonus,
      child: field == null
          ? const SizedBox.shrink()
          : RichQuestion(field, style: Theme.of(context).textTheme.bodyLarge?.copyWith(fontSize: 17, height: 1.45)),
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
