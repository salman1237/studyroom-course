import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/motion.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/content/rich_field.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/answer_parts.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/gradient_hero.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/rich_question.dart';
import '../../exam/data/exam_screens_data.dart';
import '../../exam/domain/exam_paper.dart';
import '../../exam/presentation/exam_text.dart';
import '../../practice/domain/drill.dart';
import '../data/flashcard_controller.dart';
import '../domain/flash_deck.dart';

/// Flash cards (FR-6.3, F054, Q-29): one card at a time, the question and its options on the front. "Show answer" (or
/// a tap on the card) turns it to the correct answer and the explanation; then "Know it" / "Again", by button or by
/// swiping right / left. Leaving asks first; the end shows how it went. Nothing is saved.
class FlashcardsScreen extends ConsumerWidget {
  const FlashcardsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final deck = ref.watch(flashcardControllerProvider);
    final controller = ref.read(flashcardControllerProvider.notifier);
    final open = deck != null && !deck.done;

    void close() {
      controller.clear();
      if (context.canPop()) {
        context.pop();
      } else {
        context.go(Routes.practice);
      }
    }

    Future<void> leave() async {
      final end = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(l10n.flashEndTitle),
          content: Text(l10n.flashEndBody),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(l10n.flashKeepGoing)),
            TextButton(onPressed: () => Navigator.of(context).pop(true), child: Text(l10n.flashEnd)),
          ],
        ),
      );
      if ((end ?? false) && context.mounted) close();
    }

    return PopScope(
      canPop: !open,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          controller.clear();
        } else {
          leave();
        }
      },
      child: Scaffold(
        appBar: AppTopBar(
          title: null, // the title is in the page: an app bar title is cut at text scale 2.0 (D-037)
          leading: open
              ? IconButton(icon: const Icon(Icons.close), tooltip: l10n.flashEnd, onPressed: leave)
              : BackButton(onPressed: close),
        ),
        body: SafeArea(
          child: switch (deck) {
            null => _Gone(onBack: close),
            FlashDeck(done: true) => _Summary(deck: deck, onBack: close),
            _ => _Deck(deck: deck, onFlip: controller.flip, onKnow: controller.know, onAgain: controller.again),
          },
        ),
      ),
    );
  }
}

class _Deck extends ConsumerWidget {
  const _Deck({required this.deck, required this.onFlip, required this.onKnow, required this.onAgain});

  final FlashDeck deck;
  final VoidCallback onFlip;
  final VoidCallback onKnow;
  final VoidCallback onAgain;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final colors = theme.extension<AnswerColors>()!;
    final language = Localizations.localeOf(context).languageCode;
    String n(int v) => localDigits('$v', language);
    final names = ref.watch(subjectNamesProvider).value;
    final card = _Card(
      key: ValueKey(('card', deck.step)),
      step: deck.step,
      card: deck.current!,
      flipped: deck.flipped,
      onFlip: onFlip,
    );
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: AppSpacing.md,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      l10n.flashStart,
                      style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                  Text(
                    subjectName(names, deck.subject, language),
                    style: theme.textTheme.bodyMedium?.copyWith(color: brand.muted),
                  ),
                ],
              ),
              Semantics(
                liveRegion: true, // read out after each rating: a new card is showing
                child: Text(
                  l10n.flashKnown(n(deck.known), n(deck.cards.length)),
                  key: const ValueKey('flash-known'),
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          ExcludeSemantics(child: _Progress(value: deck.known / deck.cards.length)),
          const SizedBox(height: AppSpacing.md),
          Expanded(
            // Swipes rate the card once its answer is seen; the buttons below do the same. The Dismissible keeps its
            // place on both faces, so the card's flip (inside it) carries on when it becomes swipeable.
            child: Dismissible(
              key: ValueKey(('swipe', deck.step)),
              direction: deck.flipped ? DismissDirection.horizontal : DismissDirection.none,
              movementDuration: AppMotion.of(context, AppDurations.short),
              resizeDuration: null, // rated as soon as the card is off: the next one replaces it, nothing to close up
              onDismissed: (direction) => direction == DismissDirection.startToEnd ? onKnow() : onAgain(),
              background: _SwipeBack(
                color: colors.correct,
                icon: Icons.check_circle,
                text: l10n.flashKnowIt,
                alignment: AlignmentDirectional.centerStart,
              ),
              secondaryBackground: _SwipeBack(
                color: colors.wrong,
                icon: Icons.replay_rounded,
                text: l10n.flashAgain,
                alignment: AlignmentDirectional.centerEnd,
              ),
              child: _Stacked(child: card),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          if (!deck.flipped)
            PillButton(label: l10n.flashShowAnswer, icon: Icons.flip_rounded, onPressed: onFlip)
          else ...[
            Text(
              l10n.flashSwipeHint,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: brand.muted),
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: _Rate(
                    key: const ValueKey('flash-again'),
                    label: l10n.flashAgain,
                    icon: Icons.replay_rounded,
                    color: colors.wrong,
                    onPressed: onAgain,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: _Rate(
                    key: const ValueKey('flash-know'),
                    label: l10n.flashKnowIt,
                    icon: Icons.check_rounded,
                    color: colors.correct,
                    onPressed: onKnow,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// One card. The front: subject, source, question and options; the back adds the correct answer and the explanation.
/// It turns over on the Y axis (no movement with Reduce Motion).
class _Card extends ConsumerWidget {
  const _Card({required this.step, required this.card, required this.flipped, required this.onFlip, super.key});

  /// Which showing of a card this is (a card sent back with "Again" comes back as a new showing, at the top).
  final int step;
  final DrillQuestion card;
  final bool flipped;
  final VoidCallback onFlip;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final names = ref.watch(subjectNamesProvider).value;
    final q = card.question;
    final letters = optionLetters(context, card.paper.language);
    final stem = _field(q.json['stem']);
    final options = q.json['options'];
    final rawExplanation = q.json['explanation'];
    final explanation = _field(rawExplanation);
    Widget face(bool flipped) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          children: [
            _Side(back: flipped),
            SubjectPill(subjectName(names, q.subject, language)),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          l10n.drillFrom(card.paper.sourceIn(language)),
          style: theme.textTheme.bodySmall?.copyWith(color: brand.muted),
        ),
        const SizedBox(height: AppSpacing.md),
        // Normal weight, as in the exam and the review: bold would make the maths bold.
        if (stem != null) RichQuestion(stem, style: theme.textTheme.bodyLarge?.copyWith(height: 1.5)),
        if (q.json['svg'] != null) ...[const SizedBox(height: AppSpacing.sm), Notice(message: l10n.figureNotShown)],
        const SizedBox(height: AppSpacing.md),
        for (final (i, c) in choices.indexed)
          _Option(
            letter: letters[i],
            field: options is Map ? _field(options[c]) : null,
            correct: flipped && q.answer == c,
          ),
        if (flipped) ...[
          const SizedBox(height: AppSpacing.sm),
          ExplanationBox(
            child: explanation != null
                ? RichQuestion(explanation, style: theme.textTheme.bodyMedium?.copyWith(height: 1.6))
                : Text(
                    rawExplanation == null ? l10n.reviewNoExplanation : l10n.reviewExplanationUnreadable,
                    style: theme.textTheme.bodyMedium?.copyWith(color: brand.muted),
                  ),
          ),
        ],
      ],
    );
    Widget side(bool back) => AppCard(
      key: ValueKey(back),
      padding: EdgeInsets.zero,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: back ? null : onFlip,
          // A screen reader reads the card and uses "Show answer" below; the whole card as a button would hide it.
          excludeFromSemantics: true,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: SingleChildScrollView(
            // One key for both faces of one showing: the back opens where the front was scrolled to, and a card
            // that comes back after "Again" starts at the top, with its question in view.
            key: PageStorageKey(('card-scroll', step)),
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: face(back),
          ),
        ),
      ),
    );
    // A half turn on the Y axis (F096): the front until it is edge-on, then the back (turned once more, so it reads
    // the right way round). Within Rules E6's 300 ms; with Reduce Motion it is the back at once.
    return Semantics(
      container: true,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: flipped ? math.pi : 0),
        duration: AppMotion.of(context, AppDurations.medium),
        curve: AppCurves.standard,
        builder: (context, angle, _) {
          final back = angle >= math.pi / 2;
          return Transform(
            key: const ValueKey('card-flip'),
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.001)
              ..rotateY(angle),
            child: back
                ? Transform(alignment: Alignment.center, transform: Matrix4.rotationY(math.pi), child: side(true))
                : side(false),
          );
        },
      ),
    );
  }
}

/// Which side of the card shows, as a tinted label: "Question" on the front, "Answer" on the back.
class _Side extends StatelessWidget {
  const _Side({required this.back});

  final bool back;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final color = back ? theme.extension<AnswerColors>()!.correct : theme.colorScheme.primary;
    return DecoratedBox(
      key: ValueKey(back ? 'flash-side-back' : 'flash-side-front'),
      decoration: BoxDecoration(
        color: Color.alphaBlend(color.withValues(alpha: 0.12), brand.card),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
        child: Text(
          back ? context.l10n.flashBack : context.l10n.flashFront,
          style: theme.textTheme.labelMedium?.copyWith(color: color, fontWeight: FontWeight.w800),
        ),
      ),
    );
  }
}

/// The card with two more behind it, a little lower and smaller: a deck in the hand. Decoration only.
class _Stacked extends StatelessWidget {
  const _Stacked({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final brand = BrandColors.of(context);
    Widget behind(double drop, double inset, double alpha) => Positioned(
      left: inset,
      right: inset,
      top: drop,
      bottom: -drop,
      child: ExcludeSemantics(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Color.alphaBlend(primary.withValues(alpha: alpha), brand.ground),
            borderRadius: BorderRadius.circular(AppRadius.lg),
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 2 * AppSpacing.md),
      child: Stack(
        key: const ValueKey('flash-stack'),
        clipBehavior: Clip.none,
        fit: StackFit.expand,
        children: [
          behind(2 * AppSpacing.md, 2 * AppSpacing.lg, 0.10),
          behind(AppSpacing.md, AppSpacing.lg, 0.20),
          child,
        ],
      ),
    );
  }
}

/// "Again" and "Know it": a tinted button in the answer colour, with its icon and words.
class _Rate extends StatelessWidget {
  const _Rate({required this.label, required this.icon, required this.color, required this.onPressed, super.key});

  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onPressed;

  /// The fill: [color] at 10% over the card (the tint the contrast test checks the answer colours on).
  static Color fillOf(BuildContext context, Color color) =>
      Color.alphaBlend(color.withValues(alpha: 0.10), BrandColors.of(context).card);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final radius = BorderRadius.circular(AppRadius.md);
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onPressed,
      child: Material(
        color: fillOf(context, color),
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: color.withValues(alpha: 0.4), width: 1.5),
        ),
        child: InkWell(
          onTap: onPressed,
          borderRadius: radius,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSizes.buttonHeight),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, color: color, size: MediaQuery.textScalerOf(context).scale(20)),
                  const SizedBox(width: AppSpacing.sm),
                  Flexible(
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleSmall?.copyWith(color: color, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// An option on a card: its letter and text; on the back the correct one is marked in colour, icon and words.
class _Option extends StatelessWidget {
  const _Option({required this.letter, required this.field, required this.correct});

  final String letter;
  final RichField? field;
  final bool correct;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final colors = theme.extension<AnswerColors>()!;
    final edge = correct ? colors.correct : brand.border;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Semantics(
        container: true,
        label: correct ? l10n.reviewOptionLabel(letter, ', ${l10n.reviewCorrectAnswer}') : l10n.examOption(letter),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: correct ? Color.alphaBlend(edge.withValues(alpha: 0.08), brand.card) : brand.card,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: edge, width: correct ? 2 : 1),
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
                      child: AnswerLetter(letter: letter, color: correct ? edge : null),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: field == null
                          ? const SizedBox.shrink()
                          : RichQuestion(field!, style: theme.textTheme.bodyLarge),
                    ),
                  ],
                ),
                if (correct) ...[
                  const SizedBox(height: AppSpacing.sm),
                  ExcludeSemantics(
                    child: Row(
                      children: [
                        Icon(Icons.check, color: colors.correct, size: MediaQuery.textScalerOf(context).scale(18)),
                        const SizedBox(width: AppSpacing.xs),
                        Flexible(
                          child: Text(
                            l10n.reviewCorrectAnswer,
                            style: theme.textTheme.labelLarge?.copyWith(color: colors.correct),
                          ),
                        ),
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

/// What a swipe does, shown under the card as it moves.
class _SwipeBack extends StatelessWidget {
  const _SwipeBack({required this.color, required this.icon, required this.text, required this.alignment});

  final Color color;
  final IconData icon;
  final String text;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    // 10%: the tint the contrast test checks the answer colours on.
    decoration: BoxDecoration(color: color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(AppRadius.lg)),
    child: Align(
      alignment: alignment,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: MediaQuery.textScalerOf(context).scale(28)),
            const SizedBox(width: AppSpacing.sm),
            Text(
              text,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(color: color, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The end of a deck: how it went, then back to Practice.
class _Summary extends ConsumerWidget {
  const _Summary({required this.deck, required this.onBack});

  final FlashDeck deck;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.extension<AnswerColors>()!;
    final language = Localizations.localeOf(context).languageCode;
    final names = ref.watch(subjectNamesProvider).value;
    String n(int v) => localDigits('$v', language);
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        GradientHero(
          child: Builder(
            builder: (context) {
              final onHero = Theme.of(context).textTheme;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      l10n.flashDoneTitle,
                      style: onHero.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    subjectName(names, deck.subject, language),
                    style: onHero.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        _Count(
          icon: Icons.check_circle,
          color: colors.correct,
          text: l10n.flashFirstTime(n(deck.knownFirstTime), n(deck.cards.length)),
        ),
        _Count(icon: Icons.replay_rounded, color: colors.blank, text: l10n.flashSeenAgain(n(deck.seenAgain))),
        const SizedBox(height: AppSpacing.sm),
        Text(l10n.flashNotSaved, style: theme.textTheme.bodyMedium?.copyWith(color: BrandColors.of(context).muted)),
        const SizedBox(height: AppSpacing.lg),
        PillButton(label: l10n.drillBackToPractice, onPressed: onBack),
      ],
    );
  }
}

class _Count extends StatelessWidget {
  const _Count({required this.icon, required this.color, required this.text});

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: Semantics(
      container: true,
      label: text,
      excludeSemantics: true,
      child: AppCard(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          children: [
            Icon(icon, color: color, size: MediaQuery.textScalerOf(context).scale(24)),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text(text, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The share of the deck known, as a thin gradient bar.
class _Progress extends StatelessWidget {
  const _Progress({required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: SizedBox(
        height: 6,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: brand.border),
            TweenAnimationBuilder<double>(
              tween: Tween(end: value.clamp(0, 1)),
              duration: AppMotion.of(context, AppDurations.medium),
              curve: AppCurves.standard,
              builder: (context, v, _) => FractionallySizedBox(
                alignment: AlignmentDirectional.centerStart,
                widthFactor: v,
                child: DecoratedBox(decoration: BoxDecoration(gradient: brand.accentGradient)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The deck is gone (signed out, or the app was reopened here): nothing to show.
class _Gone extends StatelessWidget {
  const _Gone({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.flashGone, textAlign: TextAlign.center),
            const SizedBox(height: AppSpacing.md),
            PillButton(label: l10n.drillBackToPractice, onPressed: onBack),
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
    return null; // ExamPaper.parse already refused a paper whose stem or options aren't rich fields
  }
}
