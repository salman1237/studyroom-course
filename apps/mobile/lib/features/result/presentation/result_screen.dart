import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/icons.dart';
import '../../../app/theme/motion.dart';
import '../../../app/theme/sheet.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/auth/session.dart';
import '../../../core/bubbles/bubble_field.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/subjects/subject_badge.dart';
import '../../../core/subjects/subject_look.dart';
import '../../../core/widgets/demo_badge.dart';
import '../../../core/widgets/figure_row.dart';
import '../../../core/widgets/fill_bar.dart';
import '../../../core/widgets/foot_bar.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/option_bubble.dart';
import '../../../core/widgets/page_top.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/practice_note.dart';
import '../../../core/widgets/round_icon_button.dart';
import '../../../core/widgets/sheet_hero.dart';
import '../../../core/widgets/sheet_page.dart';
import '../../../core/widgets/status_chip.dart';
import '../../../domain/exact.dart';
import '../../papers/presentation/paper_text.dart';
import '../../../domain/grading.dart' show Outcome;
import '../../exam/data/exam_controller.dart';
import '../../exam/data/exam_screens_data.dart';
import '../../exam/presentation/exam_text.dart';
import '../../review/data/review_data.dart';
import '../data/result_data.dart';
import '../domain/attempt_result.dart';

/// A submitted attempt's result (FR-5.1, Exam_Engine_Spec §5): mark, percent, right/wrong/blank/held, per subject,
/// time taken and the change since the last attempt of the same paper; the phone's grading at once, then
/// course-service's when it arrives (shown as it is, without alarm). Redesign 3.0 (F109): the mark in bubbles on the
/// student's sheet, the counts, every question as one bubble (right, wrong, blank) that opens its answer, the subjects.
class ResultScreen extends ConsumerStatefulWidget {
  const ResultScreen({required this.attemptId, super.key});

  final String attemptId;

  @override
  ConsumerState<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends ConsumerState<ResultScreen> {
  @override
  void initState() {
    super.initState();
    // Course home's "handed in by the timer" notice has done its job once the result is open.
    Future.microtask(() {
      if (mounted) ref.read(handInNoticeProvider.notifier).seen(widget.attemptId);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final view = ref.watch(resultProvider(widget.attemptId));
    // Read again when the server's result arrives: the last one stays on screen meanwhile, so nothing flickers to a
    // spinner.
    final shown = switch (view) {
      AsyncValue(:final value?) when !view.hasError => value,
      _ => null,
    };
    Widget plain(Widget body) => SafeArea(
      child: Column(
        children: [
          PageTop(
            title: l10n.resultTitle,
            icon: AppIcons.close,
            tooltip: l10n.examBackHome,
            onBack: () => context.go(Routes.home),
          ),
          Expanded(child: body),
        ],
      ),
    );
    return PopScope(
      canPop: false, // back goes home: the exam it came from is over
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.go(Routes.home);
      },
      child: Scaffold(
        body: switch (view) {
          _ when shown != null => switch (shown.result) {
            final result? => _Marked(view: shown, result: result),
            null => _NotMarked(view: shown),
          },
          AsyncError(:final error) => plain(
            _Failed(
              message: error is ResultNotFound ? l10n.resultNotFound : l10n.resultLoadFailed,
              onRetry: error is ResultNotFound ? null : () => ref.invalidate(resultProvider(widget.attemptId)),
            ),
          ),
          _ => plain(
            Center(
              child: Semantics(label: l10n.resultLoading, child: const CircularProgressIndicator()),
            ),
          ),
        },
      ),
    );
  }
}

/// A result with a mark: the sheet with the mark, then the counts, the questions, the subjects and the way on.
class _Marked extends StatelessWidget {
  const _Marked({required this.view, required this.result});

  final ResultView view;
  final AttemptResult result;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final language = Localizations.localeOf(context).languageCode;
    return SheetPage(
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: AppSpacing.xl),
              children: [
                _ScoreHero(view: view, result: result),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _Counts(result: result),
                      const SizedBox(height: AppSpacing.lg),
                      if (view.timeUp) ...[
                        Notice(message: l10n.examTimeUpSubmitted),
                        const SizedBox(height: AppSpacing.md),
                      ],
                      if (result.onTime case final onTime?) ...[
                        Notice(message: onTime ? l10n.resultRankedOnTime : l10n.resultRankedLate),
                        const SizedBox(height: AppSpacing.md),
                      ],
                      _Comparison(result: result, previous: view.previous, otherRelease: view.previousOtherRelease),
                      const SizedBox(height: AppSpacing.sm),
                      _Status(status: view.status),
                      if (canReview(view)) ...[const SizedBox(height: 26), _QuestionMap(view)],
                      const SizedBox(height: 30),
                      _BySubject(result: result, digits: (value) => localDigits('$value', language)),
                      const SizedBox(height: AppSpacing.lg),
                      const PracticeNote(),
                    ],
                  ),
                ),
              ],
            ),
          ),
          _Actions(view: view),
        ],
      ),
    );
  }
}

/// A ranked mock's paper has no answers until course-service has marked it (F050): nothing to review before. The review
/// needs the paper as it ran (F040); one this build can't read has nothing to show.
bool canReview(ResultView view) => view.paper != null && !view.paper!.answersWithheld;

/// No mark yet (handed in without the phone's grading, course-service hasn't marked it, or a ranked mock waiting for
/// its key): the sheet with three dots, that the answers are safe, and what happens next.
class _NotMarked extends StatelessWidget {
  const _NotMarked({required this.view});

  final ResultView view;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SheetPage(
      child: Column(
        children: [
          Expanded(
            child: SheetHero(
              padding: EdgeInsets.zero,
              borderRadius: BorderRadius.zero,
              child: Builder(
                builder: (context) {
                  final text = Theme.of(context).textTheme;
                  return ListView(
                    padding: const EdgeInsets.only(bottom: AppSpacing.xl),
                    children: [
                      _ResultTop(title: l10n.resultTitle),
                      const SizedBox(height: AppSpacing.md),
                      BubbleField(
                        placeBubbles(const ['##..##..##', '##..##..##'], 20, 12),
                        margin: 1,
                        marks: true,
                        animate: true,
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Semantics(header: true, child: Text(l10n.resultSafeTitle, style: text.displaySmall)),
                            const SizedBox(height: AppSpacing.sm),
                            if (view.timeUp) ...[
                              Text(l10n.examTimeUpSubmitted, style: text.titleMedium),
                              const SizedBox(height: AppSpacing.xs),
                            ],
                            Text(
                              view.status == ResultStatus.demo
                                  ? l10n.resultNotMarkedDemo
                                  : view.exam.mode == 'ranked'
                                  ? l10n.resultRankedWaiting
                                  : l10n.resultNotMarked,
                              style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w500),
                            ),
                            const SizedBox(height: AppSpacing.lg),
                            _Status(status: view.status, ink: SheetColors.read(context).onHero),
                            const SizedBox(height: AppSpacing.lg),
                            PracticeNote(color: text.bodySmall?.color),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
          _Actions(view: view),
        ],
      ),
    );
  }
}

/// The head of the result on the sheet: close, the title, and what stands beside it.
class _ResultTop extends ConsumerWidget {
  const _ResultTop({required this.title, this.best = false});

  final String title;
  final bool best;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final guest = ref.watch(sessionProvider).value is GuestSession;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, AppSpacing.xs, 18, AppSpacing.xs),
      child: Row(
        children: [
          RoundIconButton(
            icon: AppIcons.close,
            tooltip: context.l10n.examBackHome,
            ground: Colors.transparent,
            onPressed: () => context.go(Routes.home),
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                Semantics(header: true, child: Text(title, style: Theme.of(context).textTheme.titleLarge)),
                if (best) const _BestPill(),
                if (guest) const DemoBadge(), // FR-1.2
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The student's sheet with the mark written in bubbles, the percent, the marks possible and the time taken. A new
/// personal best gets its pill.
class _ScoreHero extends StatelessWidget {
  const _ScoreHero({required this.view, required this.result});

  final ResultView view;
  final AttemptResult result;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final language = Localizations.localeOf(context).languageCode;
    final mark = markText(result.mark, language);
    final percent = localDigits(result.percent, language);
    final time = timeLeftText(Duration(seconds: result.timeTakenSeconds), language);
    return SheetHero(
      key: const ValueKey('result-hero'),
      borderRadius: BorderRadius.zero,
      padding: EdgeInsets.zero,
      child: Builder(
        builder: (context) {
          final text = Theme.of(context).textTheme;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _ResultTop(title: l10n.resultTitle, best: view.personalBest),
              BubbleField(
                writeBubbles(mark, width: 20),
                key: const ValueKey('result-mark'),
                margin: 1,
                marks: true,
                animate: true,
                semanticLabel: '${l10n.resultMarkValue(mark)}, ${l10n.resultPercentValue(percent)}',
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, AppSpacing.xl),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.resultGot(percent), style: text.displaySmall),
                    const SizedBox(height: 3),
                    Text(
                      l10n.resultOutOf(mark, shortDecimal(result.outOf, language), time),
                      style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w500),
                    ),
                    if (result.xp case final xp? when xp > 0) ...[
                      const SizedBox(height: 10),
                      _InkPill(key: const ValueKey('result-xp'), icon: AppIcons.xp, label: l10n.xpEarned(xp)),
                    ],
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

/// "New best", in the sheet's ink.
class _BestPill extends StatelessWidget {
  const _BestPill();

  @override
  Widget build(BuildContext context) =>
      _InkPill(key: const ValueKey('result-best'), icon: AppIcons.trophy, label: context.l10n.resultPersonalBest);
}

/// A few words in a pill of the sheet's ink.
class _InkPill extends StatelessWidget {
  const _InkPill({required this.icon, required this.label, super.key});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final sheet = SheetColors.read(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final (ground, ink) = dark ? (sheet.heroDot, SheetPalette.onSheet) : (SheetPalette.onSheet, Colors.white);
    return DecoratedBox(
      decoration: ShapeDecoration(color: ground, shape: const StadiumBorder()),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: MediaQuery.textScalerOf(context).scale(16), color: ink),
            const SizedBox(width: 5),
            Flexible(
              child: Text(label, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: ink)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Every question as one bubble: right filled green, wrong red with a cross, blank an empty ring, a bonus soft green
/// with a gift, not scored soft amber with an i. Colour is never alone (Rule E5): the signs, TalkBack hears the state,
/// the counts above name each colour, and a tap opens the question's answer.
class _QuestionMap extends ConsumerWidget {
  const _QuestionMap(this.view);

  final ResultView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(reviewProvider(view.exam.attemptId)).value;
    if (items == null) return const SizedBox.shrink(); // the review says why if it can't be read
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final answers = AnswerColors.of(context);
    final sheet = SheetColors.read(context);
    final brand = BrandColors.of(context);
    final language = Localizations.localeOf(context).languageCode;
    return Column(
      key: const Key('result-map'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(l10n.resultMap, style: text.titleLarge)),
        const SizedBox(height: AppSpacing.sm),
        LayoutBuilder(
          builder: (context, constraints) {
            final grow = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0);
            final least = (38 * grow + 6).clamp(AppSizes.minTapTarget, 100.0);
            final columns = (constraints.maxWidth / least).floor().clamp(3, 10);
            final side = constraints.maxWidth / columns;
            return Wrap(
              children: [
                for (final item in items.items)
                  () {
                    final number = localDigits('${item.question.num}', language);
                    final (fill, ink, state, badge) = switch (item.shown) {
                      Outcome.right => (answers.correctFill, answers.onFill, l10n.resultRight, null),
                      Outcome.wrong => (answers.wrongFill, answers.onFill, l10n.resultWrong, AppIcons.close),
                      Outcome.blank => (null, brand.muted, l10n.resultBlank, null),
                      Outcome.bonus => (answers.correctSoft, answers.correct, l10n.resultBonus, AppIcons.gift),
                      Outcome.held => (answers.heldSoft, answers.held, l10n.resultNotScoredTile, AppIcons.info),
                    };
                    void open() => context.push(Routes.review(view.exam.attemptId, question: item.question.num));
                    return Semantics(
                      container: true,
                      button: true,
                      label: l10n.resultMapCell(number, state),
                      onTap: open,
                      excludeSemantics: true,
                      child: InkResponse(
                        key: ValueKey('result-map-${item.question.num}'),
                        onTap: open,
                        radius: side / 2,
                        child: SizedBox.square(
                          dimension: side,
                          child: Center(
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                OptionBubble(
                                  label: number,
                                  filled: fill != null,
                                  fill: fill,
                                  onFill: ink,
                                  ink: ink,
                                  outline: sheet.ring,
                                  size: 38,
                                  fontSize: 15,
                                ),
                                // Red and green look alike to some: what isn't plainly right has its sign (Rule E5).
                                if (badge != null)
                                  PositionedDirectional(
                                    top: -3,
                                    end: -3,
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(shape: BoxShape.circle, color: brand.ground),
                                      child: Padding(
                                        padding: const EdgeInsets.all(2),
                                        child: Icon(
                                          badge,
                                          size: 13,
                                          color: item.shown == Outcome.wrong ? answers.wrong : ink,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }(),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Right, wrong, blank and not scored (and bonus when there are any), each in its colour with its word (Rule E5).
class _Counts extends StatelessWidget {
  const _Counts({required this.result});

  final AttemptResult result;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = AnswerColors.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final c = result.counts;
    String count(int value) => localDigits('$value', language);
    return FigureRow(key: const ValueKey('result-counts'), [
      Figure(value: count(c.right), label: l10n.resultRight, color: colors.correct),
      Figure(value: count(c.wrong), label: l10n.resultWrong, color: colors.wrong),
      Figure(value: count(c.blank), label: l10n.resultBlank),
      // held or not scored (F106)
      if (c.held > 0) Figure(value: count(c.held), label: l10n.resultNotScoredTile, color: colors.held),
      if (c.bonus > 0) Figure(value: count(c.bonus), label: l10n.resultBonus, color: colors.correct),
    ]);
  }
}

/// The change since the last attempt of the same paper (Exam_Engine_Spec §5): "Updated paper" when its
/// release changed in between.
class _Comparison extends StatelessWidget {
  const _Comparison({required this.result, required this.previous, required this.otherRelease});

  final AttemptResult result;
  final AttemptResult? previous;
  final bool otherRelease;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final last = previous;
    if (last == null) return Text(l10n.resultFirstAttempt, style: theme.textTheme.bodyLarge);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.resultLastTime(markText(last.mark, language), localDigits(last.percent, language)),
          style: theme.textTheme.bodyLarge,
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          children: [
            StatusChip(
              icon: changeIcon(result.mark, last.mark),
              label: l10n.resultChange(localDigits(markChange(result.mark, last.mark), language)),
              tone: ChipTone.brand,
            ),
            if (otherRelease) StatusChip(icon: AppIcons.history, label: l10n.resultUpdatedPaper),
          ],
        ),
      ],
    );
  }
}

/// Marks by subject, each with its picture and a row of bubbles for its right answers among those counted.
class _BySubject extends StatelessWidget {
  const _BySubject({required this.result, required this.digits});

  final AttemptResult result;
  final String Function(Object) digits;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Semantics(header: true, child: Text(context.l10n.resultBySubject, style: Theme.of(context).textTheme.titleLarge)),
      for (final MapEntry(key: subject, value: line) in result.bySubject.entries)
        _SubjectRow(subject: subject, line: line, digits: digits),
    ],
  );
}

/// The share of a subject's counted questions answered right, for its bar (0 when none were counted).
double subjectFill(SubjectLine line) {
  final counted = line.right + line.wrong + line.blank;
  return counted == 0 ? 0 : line.right / counted;
}

class _SubjectRow extends ConsumerWidget {
  const _SubjectRow({required this.subject, required this.line, required this.digits});

  final String subject;
  final SubjectLine line;
  final String Function(Object) digits;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final names = ref.watch(subjectNamesProvider).value;
    final name = subjectName(names, subject, language);
    final mark = markText(line.mark, language);
    return Semantics(
      container: true,
      label: '$name, ${l10n.resultSubjectLine(mark, digits(line.right), digits(line.wrong), digits(line.blank))}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            SubjectBadge(subject),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: AppSpacing.sm,
                    children: [
                      Text(name, style: theme.textTheme.titleMedium),
                      Text(
                        mark,
                        key: ValueKey('subject-mark-$subject'),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  TweenAnimationBuilder<double>(
                    key: ValueKey('subject-bar-$subject'),
                    tween: Tween(begin: 0, end: subjectFill(line)),
                    duration: AppMotion.of(context, AppDurations.fill),
                    curve: AppCurves.enter,
                    builder: (context, value, _) =>
                        FillBarTrack(value: value, color: SubjectLook.of(subject).colors(context).fill),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    l10n.resultSubjectCounts(digits(line.right), digits(line.wrong), digits(line.blank)),
                    style: theme.textTheme.bodySmall?.copyWith(color: brand.muted),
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

/// The way on: the wrong answers when there are any, else all of them; without anything to review, home.
class _Actions extends StatelessWidget {
  const _Actions({required this.view});

  final ResultView view;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (!canReview(view)) {
      return FootBar(
        children: [PillButton(label: l10n.examBackHome, onPressed: () => context.go(Routes.home))],
      );
    }
    final wrong = (view.result?.counts.wrong ?? 0) > 0;
    return FootBar(
      children: [
        PillButton(
          label: wrong ? l10n.resultSeeWrong : l10n.reviewOpen,
          onPressed: () => context.push(Routes.review(view.exam.attemptId, filter: wrong ? 'wrong' : null)),
        ),
      ],
    );
  }
}

class _Status extends StatelessWidget {
  const _Status({required this.status, this.ink});

  final ResultStatus status;

  /// Its colour on the sheet; muted on the page.
  final Color? ink;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final color = ink ?? BrandColors.of(context).muted;
    final (icon, text) = switch (status) {
      ResultStatus.confirmed => (AppIcons.cloudDone, l10n.resultConfirmed),
      ResultStatus.waiting => (AppIcons.cloudUpload, l10n.resultWaiting),
      ResultStatus.waitingSignIn => (AppIcons.login, l10n.resultWaitingSignIn),
      ResultStatus.refused => (AppIcons.cloudOff, l10n.resultRefused),
      ResultStatus.demo => (AppIcons.phone, l10n.resultDemo),
    };
    return Row(
      key: const ValueKey('result-status'),
      children: [
        Icon(icon, color: color, size: MediaQuery.textScalerOf(context).scale(20)),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(text, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: color)),
        ),
      ],
    );
  }
}

/// A reported mark as the student reads it: a real minus sign (as "−0.25 for each wrong answer" has), the language's
/// digits. The text itself is never parsed, so no double is involved.
String markText(String mark, String languageCode) =>
    localDigits(mark.startsWith('-') ? '\u2212${mark.substring(1)}' : mark, languageCode);

/// The arrow beside the change: up, down or flat as the mark went (the icon must say what the words say, Rule E5).
IconData changeIcon(String now, String before) {
  final change = Exact.tryParse(now)! - Exact.tryParse(before)!;
  if (change == Exact.zero) return AppIcons.trendFlat;
  return change.isNegative ? AppIcons.trendDown : AppIcons.trendUp;
}

/// "+3.75", "−1.25" or "0.00": the difference of two reported marks, at the places [now] is written with.
String markChange(String now, String before) {
  final places = now.contains('.') ? now.length - now.indexOf('.') - 1 : 0;
  final change = Exact.tryParse(now)! - Exact.tryParse(before)!;
  final size = (change.isNegative ? -change : change).halfUp(places).format(places);
  if (change == Exact.zero) return size;
  return change.isNegative ? '\u2212$size' : '+$size';
}

class _Failed extends StatelessWidget {
  const _Failed({required this.message, required this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Notice(message: message, isError: onRetry != null),
          const SizedBox(height: AppSpacing.md),
          if (onRetry case final retry?) PillButton(label: l10n.tryAgain, onPressed: retry),
          TextButton(onPressed: () => context.go(Routes.home), child: Text(l10n.examBackHome)),
        ],
      ),
    );
  }
}
