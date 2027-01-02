import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/icons.dart';
import '../../../app/theme/motion.dart';
import '../../../app/theme/sheet.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/bubbles/bubble_field.dart';
import '../../../core/bubbles/bubble_glyphs.dart';
import '../../../core/content/rich_field.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/subjects/subject_look.dart';
import '../../../core/widgets/ask_sheet.dart';
import '../../../core/widgets/bubble_message.dart';
import '../../../core/widgets/demo_badge.dart';
import '../../../core/widgets/foot_bar.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/option_bubble.dart';
import '../../../core/widgets/page_top.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/practice_note.dart';
import '../../../core/widgets/rich_question.dart';
import '../../../core/widgets/step_bubbles.dart';
import '../../exam/data/exam_screens_data.dart';
import '../../exam/presentation/exam_text.dart';
import '../../practice/domain/drill.dart';
import '../data/flashcard_controller.dart';
import '../domain/flash_deck.dart';

/// Flash cards (FR-6.3, F054, Q-29; Redesign 3.0, F109): one card at a time in its subject's colour, the question and
/// its options on the front. "Show the answer" (or a tap on the card) turns it to the right answer and the explanation;
/// then "I know it" / "See again", by button or by swiping right / left. Leaving asks first; the end shows how it went.
/// Nothing is saved.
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
      final end = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        builder: (context) => AskSheet(
          title: l10n.flashEndTitle,
          body: l10n.flashEndBody,
          buttons: [
            PillButton(label: l10n.flashKeepGoing, onPressed: () => Navigator.of(context).pop(false)),
            PillButton(
              label: l10n.flashEnd,
              tone: PillTone.secondary,
              onPressed: () => Navigator.of(context).pop(true),
            ),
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
        body: SafeArea(
          bottom: false,
          child: switch (deck) {
            null => _Gone(onBack: close),
            FlashDeck(done: true) => _Summary(deck: deck, onBack: close),
            _ => Column(
              children: [
                PageTop(title: l10n.flashStart, icon: AppIcons.close, tooltip: l10n.flashEnd, onBack: leave),
                Expanded(
                  child: _Deck(deck: deck, onFlip: controller.flip, onKnow: controller.know, onAgain: controller.again),
                ),
              ],
            ),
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
    final colors = AnswerColors.of(context);
    final language = Localizations.localeOf(context).languageCode;
    String n(int v) => localDigits('$v', language);
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.35;
    final card = _Card(
      key: ValueKey(('card', deck.step)),
      step: deck.step,
      card: deck.current!,
      flipped: deck.flipped,
      onFlip: onFlip,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Flex(
            // Large text: the count under the bubbles, not beside them.
            direction: large ? Axis.vertical : Axis.horizontal,
            mainAxisSize: large ? MainAxisSize.min : MainAxisSize.max,
            crossAxisAlignment: large ? CrossAxisAlignment.start : CrossAxisAlignment.center,
            children: [
              Flexible(
                flex: large ? 0 : 1,
                child: StepBubbles(
                  colors: [for (var i = 0; i < deck.cards.length; i++) i < deck.known ? colors.correctFill : null],
                  current: null,
                ),
              ),
              const SizedBox(width: AppSpacing.md, height: AppSpacing.xs),
              Semantics(
                liveRegion: true, // read out after each rating: a new card is showing
                child: Text(
                  l10n.flashKnown(n(deck.known), n(deck.cards.length)),
                  key: const ValueKey('flash-known'),
                  style: theme.textTheme.bodyMedium?.copyWith(color: brand.muted),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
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
                ground: colors.correctSoft,
                icon: AppIcons.check,
                text: l10n.flashKnowIt,
                alignment: AlignmentDirectional.centerStart,
              ),
              secondaryBackground: _SwipeBack(
                color: colors.wrong,
                ground: colors.wrongSoft,
                icon: AppIcons.replay,
                text: l10n.flashAgain,
                alignment: AlignmentDirectional.centerEnd,
              ),
              child: _Stacked(subject: deck.current!.question.subject, child: card),
            ),
          ),
        ),
        SafeArea(
          top: false,
          minimum: const EdgeInsets.only(bottom: AppSpacing.md),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, AppSpacing.md, 20, 0),
            child: !deck.flipped
                ? PillButton(label: l10n.flashShowAnswer, onPressed: onFlip)
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!large) ...[
                        // Large text: the card needs the room; the buttons say the same.
                        Text(
                          l10n.flashSwipeHint,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(color: brand.muted),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                      ],
                      Row(
                        children: [
                          Expanded(
                            child: _Rate(
                              key: const ValueKey('flash-again'),
                              label: l10n.flashAgain,
                              icon: AppIcons.replay,
                              color: colors.wrong,
                              ground: colors.wrongSoft,
                              onPressed: onAgain,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: _Rate(
                              key: const ValueKey('flash-know'),
                              label: l10n.flashKnowIt,
                              icon: AppIcons.check,
                              color: colors.correct,
                              ground: colors.correctSoft,
                              onPressed: onKnow,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}

/// One card. The front, on its subject's strong colour: the subject, the question and its options. The back, on the
/// subject's soft colour: the right answer (or answers), the explanation, the question again and its source. It turns
/// over on the Y axis (no movement with Reduce Motion).
class _Card extends ConsumerWidget {
  const _Card({required this.step, required this.card, required this.flipped, required this.onFlip, super.key});

  /// Which showing of a card this is (a card sent back with "See again" comes back as a new showing, at the top).
  final int step;
  final DrillQuestion card;
  final bool flipped;
  final VoidCallback onFlip;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final brand = BrandColors.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final names = ref.watch(subjectNamesProvider).value;
    final q = card.question;
    final letters = optionLetters(context, card.paper.language);
    final stem = _field(q.json['stem']);
    final options = q.json['options'];
    RichField? option(String c) => options is Map ? _field(options[c]) : null;
    final rawExplanation = q.json['explanation'];
    final explanation = _field(rawExplanation);
    final look = SubjectLook.of(q.subject);
    final colors = look.colors(context);
    final figure = q.json['svg'] != null ? Notice(message: l10n.figureNotShown) : null;

    Widget front() {
      final ink = brand.ground;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(subjectName(names, q.subject, language), style: text.titleMedium?.copyWith(color: ink)),
              ),
              SizedBox(
                width: 52,
                child: BubbleField(look.picture, on: ink, second: ink, rings: false),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          // Normal weight, as in the exam and the review: bold would make the maths bold.
          if (stem != null) RichQuestion(stem, style: text.bodyLarge?.copyWith(fontSize: 20, height: 1.5, color: ink)),
          if (figure != null) ...[const SizedBox(height: AppSpacing.sm), figure],
          const SizedBox(height: AppSpacing.lg),
          for (final (i, c) in q.options.indexed) // A-D, or A-E (F105)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Semantics(
                container: true,
                label: l10n.examOption(letters[i]),
                child: Row(
                  children: [
                    OptionBubble(
                      label: letters[i],
                      outline: ink.withValues(alpha: 0.7),
                      ink: ink,
                      size: 36,
                      fontSize: 16,
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: switch (option(c)) {
                        final field? => RichQuestion(field, style: text.bodyLarge?.copyWith(color: ink)),
                        null => const SizedBox.shrink(),
                      },
                    ),
                  ],
                ),
              ),
            ),
        ],
      );
    }

    Widget back() => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.reviewCorrectAnswer, style: text.titleMedium?.copyWith(color: colors.text)),
        const SizedBox(height: AppSpacing.md),
        for (final (i, c) in q.options.indexed)
          if (q.isRight(c))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Semantics(
                container: true,
                label: l10n.reviewOptionLabel(letters[i], ', ${l10n.reviewCorrectAnswer}'),
                child: Row(
                  children: [
                    OptionBubble(label: letters[i], filled: true, fill: colors.text, onFill: brand.ground),
                    const SizedBox(width: 14),
                    Expanded(
                      child: switch (option(c)) {
                        final field? => RichQuestion(field, style: text.bodyLarge?.copyWith(fontSize: 21, height: 1.4)),
                        null => const SizedBox.shrink(),
                      },
                    ),
                  ],
                ),
              ),
            ),
        const SizedBox(height: AppSpacing.sm),
        if (explanation != null)
          RichQuestion(explanation, style: text.bodyLarge?.copyWith(height: 1.6))
        else
          Text(
            rawExplanation == null ? l10n.reviewNoExplanation : l10n.reviewExplanationUnreadable,
            style: text.bodyLarge,
          ),
        const SizedBox(height: AppSpacing.lg),
        if (stem != null) RichQuestion(stem, style: text.bodyMedium?.copyWith(height: 1.5)),
        if (figure != null) ...[const SizedBox(height: AppSpacing.sm), figure],
        const SizedBox(height: AppSpacing.sm),
        Text(l10n.drillFrom(localDigits(card.paper.testName, language)), style: text.bodySmall),
        const SizedBox(height: AppSpacing.xs),
        PracticeNote(color: text.bodySmall?.color),
      ],
    );

    Widget side(bool isBack) => Material(
      key: ValueKey(isBack ? 'flash-side-back' : 'flash-side-front'),
      color: isBack ? colors.soft : colors.text,
      borderRadius: BorderRadius.circular(34),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: isBack ? null : onFlip,
        // A screen reader reads the card and uses "Show the answer" below; the whole card as a button would hide it.
        excludeFromSemantics: true,
        child: SingleChildScrollView(
          // Each face opens at its top; a card that comes back after "See again" too.
          key: PageStorageKey(('card-scroll', step, isBack)),
          padding: const EdgeInsets.all(22),
          child: isBack ? back() : front(),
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
          final showsBack = angle >= math.pi / 2;
          return Transform(
            key: const ValueKey('card-flip'),
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.001)
              ..rotateY(angle),
            child: showsBack
                ? Transform(alignment: Alignment.center, transform: Matrix4.rotationY(math.pi), child: side(true))
                : side(false),
          );
        },
      ),
    );
  }
}

/// The card with two more behind it, a little lower and smaller: a deck in the hand. Decoration only.
class _Stacked extends StatelessWidget {
  const _Stacked({required this.subject, required this.child});

  final String subject;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final color = SubjectLook.of(subject).colors(context).text;
    final ground = BrandColors.of(context).ground;
    Widget behind(double drop, double inset, double share) => Positioned(
      left: inset,
      right: inset,
      top: drop,
      bottom: -drop,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Color.alphaBlend(color.withValues(alpha: share), ground),
          borderRadius: BorderRadius.circular(33),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Stack(
        key: const ValueKey('flash-stack'),
        clipBehavior: Clip.none,
        fit: StackFit.expand,
        children: [behind(20, 26, 0.34), behind(10, 13, 0.58), child],
      ),
    );
  }
}

/// "See again" and "I know it": a pill in the answer's colour, with its icon and words.
class _Rate extends StatelessWidget {
  const _Rate({
    required this.label,
    required this.icon,
    required this.color,
    required this.ground,
    required this.onPressed,
    super.key,
  });

  final String label;
  final IconData icon;
  final Color color;
  final Color ground;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    excludeSemantics: true,
    onTap: onPressed,
    child: Material(
      color: ground,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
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
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(color: color, height: 1.2),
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

/// What a swipe does, shown under the card as it moves.
class _SwipeBack extends StatelessWidget {
  const _SwipeBack({
    required this.color,
    required this.ground,
    required this.icon,
    required this.text,
    required this.alignment,
  });

  final Color color;
  final Color ground;
  final IconData icon;
  final String text;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: ground, borderRadius: BorderRadius.circular(34)),
    child: Align(
      alignment: alignment,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: MediaQuery.textScalerOf(context).scale(28)),
            const SizedBox(width: AppSpacing.sm),
            Text(text, style: Theme.of(context).textTheme.titleMedium?.copyWith(color: color)),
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
    final text = Theme.of(context).textTheme;
    final brand = BrandColors.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final names = ref.watch(subjectNamesProvider).value;
    final maths = SubjectLook.maths.colors(context);
    String n(int v) => localDigits('$v', language);
    return Column(
      children: [
        PageTop(title: l10n.flashDoneTitle, icon: AppIcons.close, tooltip: l10n.drillBackToPractice, onBack: onBack),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, AppSpacing.xl, 20, AppSpacing.xl),
            children: [
              Center(
                child: SizedBox(
                  width: 250,
                  child: BubbleField(
                    placeBubbles(BubblePictures.cards, 17, 15),
                    on: maths.fill,
                    second: SubjectLook.bangla.colors(context).fill,
                    ring: SheetColors.read(context).ring,
                    animate: true,
                  ),
                ),
              ),
              const SizedBox(height: 22),
              Text(
                subjectName(names, deck.subject, language),
                textAlign: TextAlign.center,
                style: text.titleMedium?.copyWith(color: brand.muted),
              ),
              Text(
                l10n.flashFirstTime(n(deck.knownFirstTime), n(deck.cards.length)),
                textAlign: TextAlign.center,
                style: text.headlineMedium,
              ),
              const SizedBox(height: 6),
              if (deck.seenAgain > 0)
                Text(l10n.flashSeenAgain(n(deck.seenAgain)), textAlign: TextAlign.center, style: text.bodyLarge),
              const SizedBox(height: 6),
              Text(
                l10n.flashNotSaved,
                textAlign: TextAlign.center,
                style: text.bodyLarge?.copyWith(color: brand.muted),
              ),
            ],
          ),
        ),
        FootBar(
          children: [PillButton(label: l10n.drillDoneButton, onPressed: onBack)],
        ),
      ],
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
        child: Column(
          children: [
            const GuestBadge(), // FR-1.2
            BubbleMessage(
              picture: BubblePictures.cards,
              title: l10n.flashGone,
              action: PillButton(label: l10n.drillBackToPractice, expand: false, onPressed: onBack),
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
    return null; // ExamPaper.parse already refused a paper whose stem or options aren't rich fields
  }
}
