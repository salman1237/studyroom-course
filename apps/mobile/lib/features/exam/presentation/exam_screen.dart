import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/content/rich_field.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/rich_question.dart';
import '../data/exam_controller.dart';
import '../data/exam_screens_data.dart';
import '../domain/exam_paper.dart';
import 'exam_text.dart';

/// The running exam (FR-4.2, FR-4.6): one question at a time with its subject, the time left and the answered count;
/// options with the Bangla or English letters of the paper's language (tap to choose, tap again to clear); flag; Previous/Next; the answer
/// sheet (FR-4.3); Submit with the count of blank questions. Every tap is saved by the exam controller before it
/// shows. Back asks before leaving; the timer keeps running. When the exam is handed in (Submit or time up) the
/// screen returns to Course home and says so.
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

  void _handedIn(ExamState s) {
    if (_left) return;
    _left = true;
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    context.go(Routes.home); // the result screen is F039
    messenger.showSnackBar(SnackBar(content: Text(s.timeUp ? l10n.examTimeUpSubmitted : l10n.examSubmitted)));
  }

  Future<void> _leave() async {
    final l10n = context.l10n;
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true, // large text: the buttons stay reachable
        title: Text(l10n.examLeaveTitle),
        content: Text(l10n.examLeaveBody),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(l10n.examStay)),
          TextButton(onPressed: () => Navigator.of(context).pop(true), child: Text(l10n.examLeave)),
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
    final submit = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true, // large text: the buttons stay reachable
        title: Text(l10n.examSubmitTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(blank > 0 ? l10n.examSubmitBlank(blank) : l10n.examSubmitAllAnswered),
            const SizedBox(height: AppSpacing.sm),
            Text(l10n.examSubmitNote),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(l10n.examKeepAnswering)),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: Text(l10n.examSubmit)),
        ],
      ),
    );
    if (submit != true || !mounted) return;
    try {
      await ref.read(examControllerProvider.notifier).submit(); // the listener leaves once it is handed in
    } on Object {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.examSubmitFailed)));
    }
  }

  Future<void> _openSheet() async {
    final picked = await context.push<int>(Routes.answerSheet(widget.attemptId));
    if (picked != null && mounted) setState(() => _index = picked);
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
          onLeave: _leave,
          onSheet: _openSheet,
          onSubmit: () => _submit(s),
        ),
      );
    }
    return Scaffold(
      appBar: AppTopBar(title: l10n.examTitle),
      body: SafeArea(
        child: switch (exam) {
          AsyncLoading() when exam.value == null => Center(
            child: Semantics(label: l10n.examLoading, child: const CircularProgressIndicator()),
          ),
          _ => Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Notice(message: exam.hasError ? l10n.examOpenFailed : l10n.examNotRunning, isError: exam.hasError),
                const SizedBox(height: AppSpacing.md),
                if (exam.hasError)
                  FilledButton(onPressed: () => ref.invalidate(examControllerProvider), child: Text(l10n.tryAgain)),
                TextButton(onPressed: () => context.go(Routes.home), child: Text(l10n.examBackHome)),
              ],
            ),
          ),
        },
      ),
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
    required this.onLeave,
    required this.onSheet,
    required this.onSubmit,
  });

  final ExamState exam;
  final int index;
  final ValueChanged<int> onIndex;
  final void Function(String questionId, String choice) onChoose;
  final ValueChanged<String> onFlag;
  final VoidCallback onLeave;
  final VoidCallback onSheet;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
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
    return Scaffold(
      appBar: AppTopBar(
        title: l10n.examTitle,
        leading: IconButton(icon: const Icon(Icons.close), tooltip: l10n.examLeave, onPressed: onLeave),
        actions: [IconButton(icon: const Icon(Icons.grid_view), tooltip: l10n.examAnswerSheet, onPressed: onSheet)],
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // The timer has a row of its own, never squeezed next to the app bar's buttons (code review: it shrank to
            // a few pixels at large text and in demo mode). It wraps instead of shrinking. Only the timer and Submit
            // stay fixed; everything else scrolls with the question, so large text leaves room to read it.
            ColoredBox(
              color: scheme.surfaceContainer,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.sm),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppSpacing.md,
                  runSpacing: AppSpacing.xs,
                  children: [
                    Semantics(
                      key: const ValueKey('exam-timer'),
                      label: l10n.examTimeLeftLabel(time),
                      excludeSemantics: true,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.timer_outlined, color: low ? scheme.error : null),
                          const SizedBox(width: AppSpacing.xs),
                          Text(
                            time,
                            style: theme.textTheme.headlineSmall?.copyWith(
                              color: low ? scheme.error : null,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    ),
                    FilledButton.tonal(
                      key: const ValueKey('exam-submit'),
                      onPressed: onSubmit,
                      child: Text(l10n.examSubmit),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: ListView(
                key: ValueKey('question-${q.id}'), // a new question starts at its top
                padding: const EdgeInsets.all(AppSpacing.lg),
                children: [
                  Wrap(
                    spacing: AppSpacing.md,
                    runSpacing: AppSpacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(l10n.examQuestionOf(q.num, lastNum), style: theme.textTheme.titleMedium),
                      ),
                      _SubjectChip(subjectName(names, q.subject, language)),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    l10n.examAnswered(exam.answeredCount, total),
                    style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _Field(q, 'stem', style: theme.textTheme.bodyLarge),
                  // The question-level `svg` field isn't drawn yet (never set in the demo sets): say a figure is missing.
                  if (q.json['svg'] != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Notice(message: l10n.figureNotShown),
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  for (final (i, choice) in choices.indexed)
                    _OptionTile(
                      question: q,
                      choice: choice,
                      letter: letters[i],
                      chosen: exam.answers[q.id] == choice,
                      onTap: () => onChoose(q.id, choice),
                    ),
                  const SizedBox(height: AppSpacing.sm),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Semantics(
                      toggled: flagged,
                      child: flagged
                          ? FilledButton.tonalIcon(
                              onPressed: () => onFlag(q.id),
                              icon: const Icon(Icons.flag),
                              label: Text(l10n.examFlagged),
                            )
                          : OutlinedButton.icon(
                              onPressed: () => onFlag(q.id),
                              icon: const Icon(Icons.outlined_flag),
                              label: Text(l10n.examFlag),
                            ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  // Where the paper comes from, as the bundle words it (FR-3.4, Rule A4).
                  Text(
                    paper.sourceIn(language),
                    style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.md),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: index > 0 ? () => onIndex(index - 1) : null,
                      icon: const Icon(Icons.chevron_left),
                      label: Text(l10n.examPrevious, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: index < total - 1
                        ? FilledButton.tonalIcon(
                            onPressed: () => onIndex(index + 1),
                            icon: const Icon(Icons.chevron_right),
                            iconAlignment: IconAlignment.end,
                            label: Text(l10n.examNext, overflow: TextOverflow.ellipsis),
                          )
                        : FilledButton(
                            onPressed: onSubmit,
                            child: Text(l10n.examSubmit, overflow: TextOverflow.ellipsis),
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

class _SubjectChip extends StatelessWidget {
  const _SubjectChip(this.name);

  final String name;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(color: scheme.secondaryContainer, borderRadius: BorderRadius.circular(AppRadius.sm)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
        child: Text(name, style: Theme.of(context).textTheme.labelLarge?.copyWith(color: scheme.onSecondaryContainer)),
      ),
    );
  }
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
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Semantics(
        container: true,
        button: true,
        selected: chosen,
        label: chosen ? l10n.examOptionChosen(letter) : l10n.examOption(letter),
        child: Material(
          color: chosen ? scheme.primaryContainer : scheme.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
            side: BorderSide(color: chosen ? scheme.primary : scheme.outlineVariant, width: chosen ? 2 : 1),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ExcludeSemantics(
                      child: CircleAvatar(
                        radius: 16,
                        backgroundColor: chosen ? scheme.primary : scheme.surfaceContainerHighest,
                        foregroundColor: chosen ? scheme.onPrimary : scheme.onSurface,
                        child: Text(letter),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: _Field(
                        question,
                        'options',
                        choice: choice,
                        style: theme.textTheme.bodyLarge?.copyWith(color: chosen ? scheme.onPrimaryContainer : null),
                      ),
                    ),
                    if (chosen) ...[
                      const SizedBox(width: AppSpacing.sm),
                      ExcludeSemantics(child: Icon(Icons.check_circle, color: scheme.primary)),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
