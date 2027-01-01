import 'dart:async';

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
import '../../../core/bubbles/bubble_glyphs.dart';
import '../../../core/content/rich_field.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/subjects/subject_look.dart';
import '../../../core/widgets/ask_sheet.dart';
import '../../../core/widgets/bubble_message.dart';
import '../../../core/widgets/demo_badge.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/option_bubble.dart';
import '../../../core/widgets/page_top.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/rich_question.dart';
import '../../../core/widgets/round_icon_button.dart';
import '../data/exam_controller.dart';
import '../data/exam_screens_data.dart';
import '../domain/exam_paper.dart';
import 'answer_sheet_screen.dart';
import 'exam_text.dart';

/// The running exam (FR-4.2, FR-4.6) in the Redesign 3.0 look (F109): Leave, the time left and Hand in; every question's
/// number as a bubble in a row, filled once answered; one question at a time with its subject and a flag; its options as
/// rows with the Bangla or English letters of the paper's language (tap to fill, tap again or "Clear my answer" to
/// empty); Previous, the answer sheet (FR-4.3) and Next at the foot. Hand in asks first, with the count of blank
/// questions. Every tap is saved by the exam controller before it shows. Back asks before leaving; the timer keeps
/// running. When the exam is handed in (Hand in or time up) the screen opens its result.
class ExamScreen extends ConsumerStatefulWidget {
  const ExamScreen({required this.attemptId, super.key});

  final String attemptId;

  @override
  ConsumerState<ExamScreen> createState() => _ExamScreenState();
}

class _ExamScreenState extends ConsumerState<ExamScreen> {
  int _index = 0;
  bool _left = false;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Back from the background: read the clock now (time may be up), not at the next tick.
    _lifecycle = AppLifecycleListener(
      onResume: () => unawaited(ref.read(examControllerProvider.notifier).tick().catchError((_) {})),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  ExamState? _mine(AsyncValue<ExamState?> exam) {
    final s = exam.value;
    return s != null && s.attemptId == widget.attemptId ? s : null;
  }

  /// Handed in (Submit, or the timer, also with the answer sheet or a dialog open): its result, at once (FR-5.1). It
  /// replaces the exam, so back goes home, never into a finished exam.
  void _handedIn(ExamState s) {
    if (_left) return;
    _left = true;
    context.go(Routes.result(s.attemptId));
  }

  Future<void> _leave() async {
    final l10n = context.l10n;
    final leave = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true, // large text: the buttons stay reachable
      builder: (context) => AskSheet(
        title: l10n.examLeaveTitle,
        body: l10n.examLeaveBody,
        buttons: [
          PillButton(label: l10n.examStay, onPressed: () => Navigator.of(context).pop(false)),
          PillButton(label: l10n.examLeave, tone: PillTone.secondary, onPressed: () => Navigator.of(context).pop(true)),
        ],
      ),
    );
    if (leave == true && mounted && !_left) {
      _left = true;
      context.go(Routes.home);
    }
  }

  Future<void> _change(Future<bool> Function() save) async {
    try {
      await save();
    } on Object {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(context.l10n.examSaveFailed)));
    }
  }

  Future<void> _submit(ExamState s) async {
    final l10n = context.l10n;
    final blank = s.paper.questions.where((q) => !s.answers.containsKey(q.id)).length;
    final language = Localizations.localeOf(context).languageCode;
    // true: hand in; false: look at the answer sheet first; null: closed.
    final submit = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true, // large text: the buttons stay reachable
      builder: (context) => AskSheet(
        top: blank == 0
            ? null
            : SizedBox(
                width: 236,
                child: BubbleField(
                  writeBubbles(localDigits('$blank', language), width: 20),
                  on: SheetColors.read(context).pen,
                  ring: SheetColors.read(context).ring,
                  semanticLabel: l10n.examSubmitBlank(blank),
                ),
              ),
        title: blank > 0 ? l10n.examStillEmpty(blank) : l10n.examAllFilled,
        body: l10n.examSubmitNote,
        centred: true,
        buttons: [
          PillButton(
            key: const Key('exam-submit-confirm'),
            label: l10n.examSubmit,
            onPressed: () => Navigator.of(context).pop(true),
          ),
          PillButton(
            key: const Key('exam-submit-look'),
            label: blank > 0 ? l10n.examShowEmpty : l10n.examLookAgain,
            tone: PillTone.secondary,
            onPressed: () => Navigator.of(context).pop(false),
          ),
        ],
      ),
    );
    if (submit == false && mounted) return _openSheet();
    if (submit != true || !mounted) return;
    try {
      await ref.read(examControllerProvider.notifier).submit(); // the listener leaves once it is handed in
    } on Object {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.examSubmitFailed)));
    }
  }

  /// The answer sheet, with this question ringed. It returns the question tapped there, or
  /// [AnswerSheetScreen.submitPicked] for its Submit exam, which asks here first as Submit does.
  Future<void> _openSheet() async {
    final s = _mine(ref.read(examControllerProvider));
    final at = s == null ? null : _index.clamp(0, s.paper.questions.length - 1); // as the exam shows it
    final picked = await context.push<int>(Routes.answerSheet(widget.attemptId, at: at));
    if (picked == null || !mounted) return;
    if (picked == AnswerSheetScreen.submitPicked) {
      final now = _mine(ref.read(examControllerProvider));
      if (now != null && !now.submitted) await _submit(now);
      return;
    }
    setState(() => _index = picked);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    ref.listen(examControllerProvider, (previous, next) {
      final before = _mine(previous ?? const AsyncLoading());
      final after = _mine(next);
      if (before != null && !before.submitted && after != null && after.submitted) _handedIn(after);
    });
    final exam = ref.watch(examControllerProvider);
    final s = _mine(exam);
    if (s != null && !s.submitted) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) unawaited(_leave());
        },
        child: _Running(
          exam: s,
          index: _index.clamp(0, s.paper.questions.length - 1),
          onIndex: (i) => setState(() => _index = i),
          onChoose: (q, choice) => _change(() => ref.read(examControllerProvider.notifier).choose(q, choice)),
          onFlag: (q) => _change(() => ref.read(examControllerProvider.notifier).toggleFlag(q)),
          onClear: (q) => _change(() => ref.read(examControllerProvider.notifier).clear(q)),
          onLeave: _leave,
          onSheet: _openSheet,
          onSubmit: () => _submit(s),
        ),
      );
    }
    return PageFrame(
      title: l10n.examTitle,
      onBack: () => context.go(Routes.home),
      child: switch (exam) {
        AsyncLoading() when exam.value == null => Center(
          child: Semantics(label: l10n.examLoading, child: const CircularProgressIndicator()),
        ),
        _ => Center(
          child: SingleChildScrollView(
            child: BubbleMessage(
              picture: exam.hasError ? BubblePictures.cross : BubblePictures.clock,
              announce: exam.hasError,
              title: exam.hasError ? l10n.examOpenFailed : l10n.examNotRunning,
              action: Column(
                children: [
                  if (exam.hasError)
                    PillButton(
                      label: l10n.tryAgain,
                      expand: false,
                      onPressed: () => ref.invalidate(examControllerProvider),
                    ),
                  TextButton(onPressed: () => context.go(Routes.home), child: Text(l10n.examBackHome)),
                ],
              ),
            ),
          ),
        ),
      },
    );
  }
}

class _Running extends ConsumerWidget {
  const _Running({
    required this.exam,
    required this.index,
    required this.onIndex,
    required this.onChoose,
    required this.onFlag,
    required this.onClear,
    required this.onLeave,
    required this.onSheet,
    required this.onSubmit,
  });

  final ExamState exam;
  final int index;
  final ValueChanged<int> onIndex;
  final void Function(String questionId, String choice) onChoose;
  final ValueChanged<String> onFlag;
  final ValueChanged<String> onClear;
  final VoidCallback onLeave;
  final VoidCallback onSheet;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final answers = AnswerColors.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final paper = exam.paper;
    final q = paper.questions[index];
    final total = paper.questions.length;
    final names = ref.watch(subjectNamesProvider).value;
    final time = timeLeftText(exam.remaining, language);
    final low = exam.remaining <= const Duration(minutes: 5);
    final letters = optionLetters(context, paper.language);
    final flagged = exam.flags.contains(q.id);
    // The paper's own numbers (they can skip one, e.g. a question dropped by the university), out of its last one.
    final lastNum = paper.questions.map((x) => x.num).reduce((a, b) => a > b ? a : b);
    final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.5;
    final flagButton = _FlagPill(flagged: flagged, onPressed: () => onFlag(q.id));
    final chosenNow = exam.answers[q.id];
    // FR-4.2: how many are answered, in words (the filled numbers above show which). At large text it goes under the
    // options with the flag, so the question opens in view.
    final answered = Text(
      l10n.examAnswered(
        localDigits('${paper.questions.where((x) => exam.answers.containsKey(x.id)).length}', language),
        localDigits('$total', language),
      ),
      key: const Key('exam-answered'),
      style: theme.textTheme.bodySmall?.copyWith(color: brand.muted),
    );
    final guest = ref.watch(sessionProvider).value is GuestSession;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Only this band (Leave, the timer, Hand in, the numbers) and the foot stay fixed; the question's subject and
            // flag scroll with it, so large text leaves room to read it. The band wraps instead of shrinking the timer.
            Padding(
              key: const Key('exam-header'),
              padding: const EdgeInsets.fromLTRB(10, AppSpacing.xs, 14, 0),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpacing.sm,
                children: [
                  RoundIconButton(
                    icon: AppIcons.close,
                    tooltip: l10n.examLeave,
                    ground: Colors.transparent,
                    onPressed: onLeave,
                  ),
                  if (guest && !largeText) const DemoBadge(), // demo mode says so on every screen (FR-1.2)
                  _TimerPill(time: time, label: l10n.examTimeLeftLabel(time), remaining: exam.remaining, low: low),
                  TextButton(
                    key: const ValueKey('exam-submit'),
                    onPressed: onSubmit,
                    style: TextButton.styleFrom(
                      backgroundColor: brand.card,
                      foregroundColor: brand.ink,
                      minimumSize: const Size(AppSizes.minTapTarget, AppSizes.minTapTarget),
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      textStyle: theme.textTheme.titleSmall,
                    ),
                    child: Text(l10n.examSubmit),
                  ),
                ],
              ),
            ),
            _Numbers(exam: exam, index: index, onIndex: onIndex),
            Expanded(
              child: ListView(
                key: ValueKey('question-${q.id}'), // a new question starts at its top
                padding: const EdgeInsets.fromLTRB(20, 10, 20, AppSpacing.xl),
                children: [
                  if (guest && largeText) // in the band it would take a line of the question's room
                    const Align(alignment: AlignmentDirectional.centerStart, child: DemoBadge()),
                  // The subject and number, and the flag, on one line (wrapping when they don't fit). At large text the
                  // flag goes under the options, so the question opens in view.
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: AppSpacing.sm,
                    children: [
                      Semantics(
                        header: true,
                        label: '${subjectName(names, q.subject, language)}, ${l10n.examQuestionOf(q.num, lastNum)}',
                        excludeSemantics: true,
                        child: Text.rich(
                          TextSpan(
                            text: subjectName(names, q.subject, language),
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: SubjectLook.of(q.subject).colors(context).text,
                            ),
                            children: [
                              TextSpan(
                                text: '  ${localDigits('${q.num}', language)}/${localDigits('$lastNum', language)}',
                                style: theme.textTheme.labelLarge?.copyWith(color: brand.muted),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (!largeText) flagButton,
                    ],
                  ),
                  if (!largeText) answered,
                  const SizedBox(height: AppSpacing.md),
                  if (notScoredNote(context, q) case final note?) ...[
                    // F106: shown, never scored
                    _QuestionNote(note, color: answers.held, ground: answers.heldSoft),
                    const SizedBox(height: 14),
                  ],
                  _Field(
                    q,
                    'stem',
                    style: theme.textTheme.bodyLarge?.copyWith(fontSize: 19, height: 1.62, fontWeight: FontWeight.w500),
                  ),
                  // The question-level `svg` field isn't drawn yet (never set in the demo sets): say a figure is missing.
                  if (q.json['svg'] != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Notice(message: l10n.figureNotShown),
                  ],
                  const SizedBox(height: 20),
                  for (final (i, choice) in q.options.indexed) // A-D, or A-E (F105)
                    _OptionTile(
                      question: q,
                      choice: choice,
                      letter: letters[i],
                      chosen: chosenNow == choice,
                      onTap: () => onChoose(q.id, choice),
                    ),
                  // Blank again in one tap, without finding the chosen option (F094); only once there is an answer.
                  if (chosenNow != null)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                        key: const ValueKey('exam-clear'),
                        onPressed: () => onClear(q.id),
                        style: TextButton.styleFrom(
                          foregroundColor: brand.muted,
                          minimumSize: const Size(AppSizes.minTapTarget, AppSizes.minTapTarget),
                          textStyle: theme.textTheme.labelLarge,
                        ),
                        icon: const Icon(AppIcons.clear, size: 18),
                        label: Text(l10n.examClearAnswer),
                      ),
                    ),
                  if (largeText) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Align(alignment: AlignmentDirectional.centerStart, child: flagButton),
                    const SizedBox(height: AppSpacing.sm),
                    answered,
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  // Where the paper comes from, as the bundle words it (FR-3.4, Rule A4).
                  Text(paper.sourceIn(language), style: theme.textTheme.bodySmall),
                ],
              ),
            ),
            Padding(
              key: const Key('exam-footer'),
              padding: const EdgeInsets.fromLTRB(20, AppSpacing.sm, 20, AppSpacing.md),
              child: Row(
                children: [
                  _FootButton(
                    key: const ValueKey('exam-previous'),
                    icon: AppIcons.arrowBack,
                    tooltip: l10n.examPrevious,
                    onPressed: index > 0 ? () => onIndex(index - 1) : null,
                  ),
                  const SizedBox(width: 10),
                  _FootButton(
                    key: const ValueKey('exam-sheet'),
                    icon: AppIcons.checklist,
                    tooltip: l10n.examAnswerSheet,
                    onPressed: onSheet,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: index < total - 1
                        ? PillButton(label: l10n.examNext, dense: true, onPressed: () => onIndex(index + 1))
                        : PillButton(label: l10n.examSubmit, dense: true, onPressed: onSubmit),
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

class _FootButton extends StatelessWidget {
  const _FootButton({required this.icon, required this.tooltip, required this.onPressed, super.key});

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: AppSizes.buttonHeight,
    child: RoundIconButton(icon: icon, tooltip: tooltip, onPressed: onPressed),
  );
}

/// Every question's number as a bubble in a row that scrolls to the question on screen: filled once answered, an amber
/// dot when flagged, ringed where the student is. A tap goes there. TalkBack hears "Question 12, answered".
class _Numbers extends StatefulWidget {
  const _Numbers({required this.exam, required this.index, required this.onIndex});

  final ExamState exam;
  final int index;
  final ValueChanged<int> onIndex;

  @override
  State<_Numbers> createState() => _NumbersState();
}

class _NumbersState extends State<_Numbers> {
  static const double _bubble = 38;

  /// Set by the first build, which knows the text size; then the row opens at the question on screen.
  ScrollController? _scroll;
  double _extent = 0;

  double _offset(int index, double room) => (index * _extent + _extent / 2 - room / 2 + 20).clamp(0, double.infinity);

  @override
  void didUpdateWidget(_Numbers old) {
    super.didUpdateWidget(old);
    final scroll = _scroll;
    if (old.index == widget.index || scroll == null || !scroll.hasClients) return;
    final position = scroll.position;
    final target = _offset(widget.index, position.viewportDimension).clamp(0.0, position.maxScrollExtent);
    final time = AppMotion.of(context, AppDurations.short);
    if (time == Duration.zero) {
      scroll.jumpTo(target);
    } else {
      unawaited(scroll.animateTo(target, duration: time, curve: AppCurves.enter));
    }
  }

  @override
  void dispose() {
    _scroll?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final brand = BrandColors.of(context);
    final sheet = SheetColors.read(context);
    final answers = AnswerColors.of(context);
    final language = Localizations.localeOf(context).languageCode;
    // Grows less than the text: the row stays on screen and must leave the question its room.
    final grow = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.3);
    final height = (_bubble * grow + 10).clamp(AppSizes.minTapTarget, 100.0);
    _extent = _bubble * grow + 10;
    return SizedBox(
      height: height,
      child: LayoutBuilder(
        builder: (context, constraints) {
          _scroll ??= ScrollController(initialScrollOffset: _offset(widget.index, constraints.maxWidth));
          return Semantics(
            container: true,
            label: l10n.examNumbers,
            child: ListView.builder(
              key: const Key('exam-numbers'),
              controller: _scroll,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemExtent: _extent,
              itemCount: widget.exam.paper.questions.length,
              itemBuilder: (context, i) {
                final q = widget.exam.paper.questions[i];
                final answered = widget.exam.answers.containsKey(q.id);
                final flagged = widget.exam.flags.contains(q.id);
                final now = i == widget.index;
                final number = localDigits('${q.num}', language);
                void open() => widget.onIndex(i);
                return Semantics(
                  container: true,
                  button: true,
                  selected: now,
                  label: l10n.omrCell(q.num, switch ((answered, flagged)) {
                    (true, true) => l10n.omrAnsweredFlagged,
                    (true, false) => l10n.omrStateAnswered,
                    (false, true) => l10n.omrStateFlagged,
                    (false, false) => l10n.omrStateBlank,
                  }),
                  onTap: open,
                  excludeSemantics: true,
                  child: InkResponse(
                    key: ValueKey('exam-number-$i'),
                    onTap: open,
                    radius: _extent / 2,
                    child: Center(
                      child: Stack(
                        clipBehavior: Clip.none,
                        alignment: Alignment.center,
                        children: [
                          if (now)
                            Container(
                              width: _bubble * grow + 7,
                              height: _bubble * grow + 7,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(color: brand.ink, width: 2.5),
                              ),
                            ),
                          MediaQuery.withClampedTextScaling(
                            maxScaleFactor: 1.3, // as [grow]
                            child: OptionBubble(
                              label: number,
                              filled: answered,
                              outline: now ? Colors.transparent : sheet.ring,
                              ink: now ? brand.ink : brand.muted,
                              size: now ? _bubble - 3 : _bubble,
                              fontSize: 16,
                            ),
                          ),
                          if (flagged)
                            PositionedDirectional(
                              top: -1,
                              end: -1,
                              child: Container(
                                width: 14,
                                height: 14,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: answers.heldFill,
                                  border: Border.all(color: brand.ground, width: 2.5),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

/// A line about the question itself, on its soft colour.
class _QuestionNote extends StatelessWidget {
  const _QuestionNote(this.message, {required this.color, required this.ground});

  final String message;
  final Color color;
  final Color ground;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: ground, borderRadius: BorderRadius.circular(22)),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: 11),
      child: Row(
        children: [
          Icon(AppIcons.info, size: 20, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: color, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Flag for later: plain when off; amber with "Flagged" when on, so the state is in the words too, never colour alone.
/// TalkBack hears it as a toggle.
class _FlagPill extends StatelessWidget {
  const _FlagPill({required this.flagged, required this.onPressed});

  final bool flagged;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final brand = BrandColors.of(context);
    final answers = AnswerColors.of(context);
    return Semantics(
      toggled: flagged,
      child: TextButton.icon(
        key: const ValueKey('exam-flag'),
        onPressed: onPressed,
        style: TextButton.styleFrom(
          minimumSize: const Size(AppSizes.minTapTarget, AppSizes.minTapTarget),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          foregroundColor: flagged ? answers.held : brand.ink,
          backgroundColor: flagged ? answers.heldSoft : brand.card,
          textStyle: Theme.of(context).textTheme.labelLarge,
        ),
        icon: const Icon(AppIcons.flag, size: 18),
        label: Text(flagged ? l10n.examFlagged : l10n.examFlag),
      ),
    );
  }
}

/// The time left, red in the last 5 minutes (TalkBack hears its words, never colour alone).
/// In the last 5 minutes it pulses once as it turns red and once at each whole minute after that: never endlessly,
/// and not at all under Reduce Motion.
class _TimerPill extends StatefulWidget {
  const _TimerPill({required this.time, required this.label, required this.remaining, required this.low});

  final String time;
  final String label;
  final Duration remaining;
  final bool low;

  @override
  State<_TimerPill> createState() => _TimerPillState();
}

class _TimerPillState extends State<_TimerPill> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(vsync: this, duration: AppDurations.fill);

  @override
  void didUpdateWidget(_TimerPill old) {
    super.didUpdateWidget(old);
    // Whole minutes as the clock reads them: 05:00 and 04:59 are both in the fifth minute, 04:00 starts the fourth.
    // So the pulse comes once as it turns red at 05:00, then at 04:00, 03:00 ..., never twice in a row.
    int minuteOf(Duration d) => (d.inSeconds + 59) ~/ 60;
    final turnedLow = widget.low && !old.low;
    final newMinute = widget.low && minuteOf(widget.remaining) != minuteOf(old.remaining);
    if ((turnedLow || newMinute) && !AppMotion.reduced(context)) _pulse.forward(from: 0);
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = widget.low ? theme.colorScheme.error : BrandColors.of(context).ink;
    return Semantics(
      key: const ValueKey('exam-timer'),
      label: widget.label,
      excludeSemantics: true,
      child: AnimatedBuilder(
        animation: _pulse,
        // Up to 1.08 and back: a sine over the pulse's run.
        builder: (context, child) =>
            Transform.scale(scale: 1 + 0.08 * (_pulse.isAnimating ? _sinPulse(_pulse.value) : 0), child: child),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(AppIcons.timer, color: color, size: 22),
            const SizedBox(width: AppSpacing.sm),
            Text(
              widget.time,
              style: theme.textTheme.headlineSmall?.copyWith(
                color: color,
                height: 1.1,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static double _sinPulse(double t) => t < 0.5 ? t * 2 : (1 - t) * 2;
}

/// A rich field of the question (`stem`, or an option's), read as the bundle stores it. ExamPaper.parse refuses a
/// paper whose stem or options aren't such fields, so the fallback (nothing) is never reached for a running exam.
class _Field extends StatelessWidget {
  const _Field(this.question, this.name, {this.choice, this.style});

  final ExamQuestion question;
  final String name;
  final String? choice;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final Object? raw = choice == null
        ? question.json[name]
        : (question.json['options'] as Map<String, Object?>?)?[choice];
    final RichField field;
    try {
      field = RichField.fromJson(raw);
    } on FormatException {
      return const SizedBox.shrink();
    }
    return RichQuestion(field, style: style);
  }
}

/// One option: a printed bubble and its words; chosen, the bubble is filled and the row takes the pen's soft ground.
class _OptionTile extends StatelessWidget {
  const _OptionTile({
    required this.question,
    required this.choice,
    required this.letter,
    required this.chosen,
    required this.onTap,
  });

  final ExamQuestion question;
  final String choice;
  final String letter;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final sheet = SheetColors.read(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        container: true,
        button: true,
        selected: chosen,
        label: chosen ? l10n.examOptionChosen(letter) : l10n.examOption(letter),
        child: AnimatedContainer(
          duration: AppMotion.of(context, AppDurations.short),
          decoration: BoxDecoration(
            color: chosen ? sheet.penSoft : brand.card,
            borderRadius: BorderRadius.circular(32),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(32),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 64),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(9, 9, 18, 9),
                  child: Row(
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(shape: BoxShape.circle, color: brand.ground),
                        child: OptionBubble(label: letter, filled: chosen),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: _Field(
                          question,
                          'options',
                          choice: choice,
                          style: theme.textTheme.bodyLarge?.copyWith(fontSize: 17.5, height: 1.45),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
