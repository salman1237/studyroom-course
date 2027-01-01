import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/icons.dart';
import '../../../app/theme/sheet.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/auth/session.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/demo_badge.dart';
import '../../../core/widgets/foot_bar.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/page_top.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/round_icon_button.dart';
import '../../../core/widgets/sheet_hero.dart';
import '../../../core/widgets/sheet_page.dart';
import '../data/exam_controller.dart';
import '../domain/exam_paper.dart';
import 'exam_text.dart';

/// The answer sheet (FR-4.3) as printed (Redesign 3.0, F109): the student's sheet with every question's number and its
/// bubbles in two columns, the chosen one filled, a red dot at a flagged one, the question the exam shows on a light
/// ground; the counts and the time left on top, Hand in at the foot. A row returns to the exam at that question (the
/// route pops with its index); Hand in pops with [submitPicked], and the exam asks before handing in, as its own does.
/// Every count comes from the running exam (none invented).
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
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final language = Localizations.localeOf(context).languageCode;
    final exam = ref.watch(examControllerProvider).value;
    if (exam == null || exam.attemptId != widget.attemptId || exam.submitted) {
      return PageFrame(
        title: l10n.omrTitle,
        onBack: () => context.canPop() ? context.pop() : context.go(Routes.home),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Notice(message: l10n.examNotRunning),
        ),
      );
    }
    final paper = exam.paper;
    final letters = optionLetters(context, paper.language);
    final total = paper.questions.length;
    // Both counted over the paper's own questions, so they always add up to the paper.
    final answered = paper.questions.where((q) => exam.answers.containsKey(q.id)).length;
    final flagged = paper.questions.where((q) => exam.flags.contains(q.id)).length;
    final time = timeLeftText(exam.remaining, language);
    final low = exam.remaining <= const Duration(minutes: 5);
    final guest = ref.watch(sessionProvider).value is GuestSession;
    final numbers = [for (final q in paper.questions) localDigits('${q.num}', language)];
    _Row row(int i, double grow, double numberWidth) {
      final q = paper.questions[i];
      return _Row(
        number: numbers[i],
        numberWidth: numberWidth,
        grow: grow,
        spokenNumber: q.num,
        letters: letters.take(q.options.length).toList(),
        chosen: switch (exam.answers[q.id]) {
          final choice? => choices.indexOf(choice),
          null => null,
        },
        flagged: exam.flags.contains(q.id),
        current: i == widget.current,
        onTap: () => context.pop(i),
      );
    }

    return Scaffold(
      body: SheetPage(
        child: Column(
          children: [
            Expanded(
              child: SheetHero(
                padding: EdgeInsets.zero,
                borderRadius: BorderRadius.zero,
                child: Builder(
                  builder: (context) {
                    final text = Theme.of(context).textTheme;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(10, AppSpacing.xs, 18, 0),
                          child: Row(
                            children: [
                              RoundIconButton(
                                icon: AppIcons.arrowBack,
                                tooltip: l10n.omrBack,
                                ground: Colors.transparent,
                                onPressed: () => context.pop(),
                              ),
                              const SizedBox(width: AppSpacing.xs),
                              // The title, then the Demo badge (FR-1.2) and the time; they wrap at large text.
                              Expanded(
                                child: Wrap(
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: AppSpacing.sm,
                                  children: [
                                    Semantics(header: true, child: Text(l10n.omrTitle, style: text.titleLarge)),
                                    if (guest) const DemoBadge(),
                                    _TimeLeft(time: time, label: l10n.examTimeLeftLabel(time), low: low),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: ListView(
                            key: const Key('omr-list'),
                            padding: const EdgeInsets.fromLTRB(0, AppSpacing.xs, 14, AppSpacing.xl),
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(22, 0, 0, AppSpacing.md),
                                child: Text(
                                  l10n.omrSummary(answered, total - answered, flagged),
                                  key: const Key('omr-summary'),
                                  style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w500),
                                ),
                              ),
                              _Sheet(
                                numbers: numbers,
                                options: paper.questions.fold(4, (n, q) => math.max(n, q.options.length)),
                                row: row,
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
            FootBar(
              children: [
                if (total > answered)
                  Text(
                    l10n.omrBlankFree,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: BrandColors.of(context).muted),
                  ),
                PillButton(
                  key: const ValueKey('omr-submit'),
                  label: l10n.omrSubmit,
                  onPressed: () => context.pop(AnswerSheetScreen.submitPicked),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The time left, as on the exam: red in the last 5 minutes on a white ground (TalkBack hears its words).
class _TimeLeft extends StatelessWidget {
  const _TimeLeft({required this.time, required this.label, required this.low});

  final String time;
  final String label;
  final bool low;

  @override
  Widget build(BuildContext context) {
    final color = low ? AnswerColors.light.wrong : IconTheme.of(context).color;
    return Semantics(
      key: const ValueKey('omr-timer'),
      label: label,
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: ShapeDecoration(color: low ? Colors.white : Colors.transparent, shape: const StadiumBorder()),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: low ? AppSpacing.md : 0, vertical: AppSpacing.xs),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(AppIcons.timer, color: color, size: 18),
              const SizedBox(width: 6),
              Text(
                time,
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(color: color, height: 1.1, fontFeatures: const [FontFeature.tabularFigures()]),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The rows in two columns, the first half of the paper in the left one as printed, with the black marks at the edge;
/// one column when the letters need the room (large text, five options on a narrow phone).
class _Sheet extends StatelessWidget {
  const _Sheet({required this.numbers, required this.options, required this.row});

  final List<String> numbers;

  /// The most options a question of the paper has: 4 or 5.
  final int options;
  final _Row Function(int index, double grow, double numberWidth) row;

  @override
  Widget build(BuildContext context) {
    final widest = _Row.widest(context, numbers);
    return LayoutBuilder(
      builder: (context, constraints) {
        const marks = 22.0;
        const gap = 8.0;
        final room = constraints.maxWidth - marks;
        double width(double grow) => _Row.numberRoom(widest, grow) + options * (_Row.bubble * grow + _Row.space) + 2;
        // As large as the text, or as large as the widest row fits (five options at twice the size on a narrow phone).
        var grow = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0);
        while (grow > 1 && width(grow) > room) {
          grow = math.max(1, grow - 0.05);
        }
        final needed = width(grow);
        final columns = needed * 2 + gap <= room ? 2 : 1;
        final each = (numbers.length / columns).ceil();
        final height = _Row.height(grow);
        final numberWidth = _Row.numberRoom(widest, grow);
        final rows = [for (var i = 0; i < numbers.length; i++) row(i, grow, numberWidth)];
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: marks,
              child: ExcludeSemantics(
                child: Column(
                  children: [
                    for (var i = 0; i < each; i++)
                      SizedBox(
                        height: height,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Container(width: 8, height: 10, color: SheetColors.read(context).heroDot),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            for (var c = 0; c < columns; c++) ...[
              if (c > 0) const SizedBox(width: gap),
              Expanded(child: Column(children: rows.skip(c * each).take(each).toList())),
            ],
          ],
        );
      },
    );
  }
}

/// One question of the sheet: its number and its bubbles. TalkBack hears "Question 12, answered".
class _Row extends StatelessWidget {
  const _Row({
    required this.number,
    required this.numberWidth,
    required this.grow,
    required this.spokenNumber,
    required this.letters,
    required this.chosen,
    required this.flagged,
    required this.current,
    required this.onTap,
  });

  final String number;

  /// Room for the dot and the paper's widest number, the same in every row ([numberRoom]).
  final double numberWidth;

  /// How much larger than at the usual text size.
  final double grow;
  final int spokenNumber;
  final List<String> letters;

  /// The index of the chosen option; null when blank.
  final int? chosen;
  final bool flagged;

  /// The question the exam shows: on a light ground, and selected for TalkBack.
  final bool current;
  final VoidCallback onTap;

  static const double bubble = 26;
  static const double space = 3;
  static const double _dot = 8;

  static double height(double grow) => (bubble * grow + 12).clamp(AppSizes.minTapTarget, 100.0);

  static TextStyle? _numberStyle(BuildContext context) =>
      Theme.of(context).textTheme.labelMedium?.copyWith(height: 1.1, fontWeight: FontWeight.w700);

  /// The width of the widest of [numbers] at the usual text size: measured, as Bangla digits are wider than Latin ones
  /// and a cut number names another question. Digit by digit: the sheet is drawn again every second, and a paper has up
  /// to 180 numbers but ten digits.
  static double widest(BuildContext context, List<String> numbers) {
    final digits = <String, double>{};
    double width(String digit) => digits[digit] ??= () {
      final painter = TextPainter(
        text: TextSpan(text: digit, style: _numberStyle(context), locale: Localizations.localeOf(context)),
        textDirection: Directionality.of(context),
        maxLines: 1,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }();
    return numbers.fold(0, (most, n) => math.max(most, n.characters.fold(0, (sum, d) => sum + width(d))));
  }

  /// Room for the dot and a number [widest] wide, [grow] times as large.
  static double numberRoom(double widest, double grow) => _dot + 1 + (widest * grow).ceilToDouble();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final sheet = SheetColors.read(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final scale = TextScaler.linear(grow);
    final ring = sheet.onHero.withValues(alpha: dark ? 0.42 : 0.45);
    return Semantics(
      container: true,
      button: true,
      selected: current,
      label: l10n.omrCell(spokenNumber, switch ((chosen != null, flagged)) {
        (true, true) => l10n.omrAnsweredFlagged,
        (true, false) => l10n.omrStateAnswered,
        (false, true) => l10n.omrStateFlagged,
        (false, false) => l10n.omrStateBlank,
      }),
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        key: current ? const ValueKey('omr-current') : null,
        color: current ? Colors.white.withValues(alpha: dark ? 0.12 : 0.6) : Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('omr-row-$spokenNumber'),
          onTap: onTap,
          child: SizedBox(
            height: height(grow),
            child: Row(
              children: [
                SizedBox(
                  width: numberWidth,
                  child: Row(
                    children: [
                      SizedBox(
                        width: _dot,
                        child: flagged
                            ? Container(
                                key: const ValueKey('omr-flag-dot'),
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: dark ? AnswerColors.dark.heldFill : const Color(0xFFC21F00),
                                ),
                              )
                            : null,
                      ),
                      Expanded(
                        child: Text(
                          number,
                          textAlign: TextAlign.end,
                          textScaler: scale,
                          maxLines: 1,
                          softWrap: false,
                          style: _numberStyle(context),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 2),
                for (final (i, letter) in letters.indexed)
                  Padding(
                    padding: const EdgeInsets.only(left: space),
                    child: Container(
                      width: bubble * grow,
                      height: bubble * grow,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i == chosen ? sheet.heroDot : null,
                        border: i == chosen ? null : Border.all(color: ring, width: 1.4),
                      ),
                      child: i == chosen
                          ? null
                          : Text(
                              letter,
                              textScaler: scale,
                              style: text.labelSmall?.copyWith(height: 1.1, color: sheet.onHero),
                            ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
