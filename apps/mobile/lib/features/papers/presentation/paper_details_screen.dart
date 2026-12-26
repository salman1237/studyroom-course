import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/motion.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/course_api.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/gradient_hero.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/rise.dart';
import '../../../core/widgets/stat_tile.dart';
import '../../../domain/exact.dart';
import '../../course_home/domain/home.dart' show RunningExam;
import '../../exam/data/exam_controller.dart';
import '../../exam/data/exam_screens_data.dart';
import '../../exam/domain/exam_paper.dart';
import '../../practice/data/drill_controller.dart';
import '../data/catalog.dart';
import '../data/saved_papers.dart';
import '../domain/paper_rows.dart';
import 'paper_text.dart';
import 'papers_screen.dart';

/// A paper's details: the paper as the exam will run it (its bundle, downloaded now if needed), the course it is in
/// and its row of Past papers (best and last mark).
class PaperDetails {
  const PaperDetails({required this.course, required this.row, required this.sheet});

  final CourseSummary course;
  final PaperRow row;
  final StartSheet sheet;

  SetSummary get set => sheet.set;
  ExamPaper get paper => sheet.paper;
}

/// The details of [noteCode] in the chosen target's course. Throws what [startSheetProvider] and [papersListProvider]
/// throw ([PaperNotInCourse] when the course doesn't list it).
final paperDetailsProvider = FutureProvider.autoDispose.family<PaperDetails, String>((ref, noteCode) async {
  // Both watches before the first await; then one load after the other, so a failure reaches the screen as itself.
  final sheet = ref.watch(startSheetProvider(noteCode).future);
  final list = ref.watch(papersListProvider.future);
  final details = await sheet;
  final papers = await list;
  final row = papers.rows.where((r) => r.set.noteCode == noteCode).firstOrNull;
  if (row == null) throw const PaperNotInCourse();
  return PaperDetails(course: papers.course, row: row, sheet: details);
}, retry: (_, _) => null);

/// subject → how many of [paper]'s questions are in it, in the order subjects first appear.
Map<String, int> paperSubjects(ExamPaper paper) {
  final counts = <String, int>{};
  for (final q in paper.questions) {
    counts.update(q.subject, (n) => n + 1, ifAbsent: () => 1);
  }
  return counts;
}

/// Paper details (F093, Redesign 2.0): the paper's facts from the bundle the exam will run (as the start sheet shows
/// them), its subjects, the best and last mock handed in on this phone, a bookmark, then Start (the start sheet: its
/// rules, then the timer) or Practise (every question, untimed, with the answer after each).
class PaperDetailsScreen extends ConsumerStatefulWidget {
  const PaperDetailsScreen({required this.noteCode, super.key});

  final String noteCode;

  @override
  ConsumerState<PaperDetailsScreen> createState() => _PaperDetailsScreenState();
}

class _PaperDetailsScreenState extends ConsumerState<PaperDetailsScreen> {
  bool _practising = false;
  bool _practiseFailed = false;

  Future<void> _practise(PaperDetails details) async {
    if (_practising) return;
    setState(() {
      _practising = true;
      _practiseFailed = false;
    });
    try {
      await ref
          .read(drillControllerProvider.notifier)
          .startPaper(
            courseId: details.sheet.courseId,
            set: details.set,
            paper: details.paper,
            text: details.sheet.bundleText,
          );
      if (mounted) await context.push(Routes.drill);
    } on Object {
      if (mounted) setState(() => _practiseFailed = true);
    } finally {
      if (mounted) setState(() => _practising = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final details = ref.watch(paperDetailsProvider(widget.noteCode));
    final running = runningExamOf(ref.watch(examControllerProvider));
    return Scaffold(
      appBar: AppTopBar(title: l10n.paperDetailsTitle),
      body: SafeArea(
        child: switch (details) {
          // Read again (the list below reloads, a paper downloaded): what is shown stays meanwhile, no spinner.
          AsyncValue(:final value?) when !details.hasError => _Body(
            details: value,
            running: running,
            practising: _practising,
            practiseFailed: _practiseFailed,
            onPractise: () => _practise(value),
          ),
          AsyncError(:final error) => _Failed(
            message: switch (error) {
              PaperNotInCourse() || CourseApiNotFound() => l10n.startNotFound,
              ExamPaperError() => l10n.startUnusable,
              _ => l10n.startLoadFailed,
            },
            // Only a failed load can work the next time; a paper that isn't listed or can't be run stays that way.
            onRetry: error is PaperNotInCourse || error is ExamPaperError
                ? null
                : () => ref
                    ..invalidate(startSheetProvider(widget.noteCode))
                    ..invalidate(papersListProvider),
          ),
          _ => Center(
            child: Semantics(label: l10n.paperLoading, child: const CircularProgressIndicator()),
          ),
        },
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.details,
    required this.running,
    required this.practising,
    required this.practiseFailed,
    required this.onPractise,
  });

  final PaperDetails details;
  final RunningExam? running;
  final bool practising;
  final bool practiseFailed;
  final VoidCallback onPractise;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final set = details.set;
    final mine = running?.noteCode == set.noteCode ? running : null; // this paper's mock is running: open it
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Rise(child: _Hero(details)),
          const SizedBox(height: AppSpacing.lg),
          Rise(delay: Rise.stagger, child: _Facts(details.paper)),
          const SizedBox(height: AppSpacing.lg),
          Rise(delay: Rise.stagger * 2, child: _Subjects(details.paper)),
          const SizedBox(height: AppSpacing.md),
          Rise(delay: Rise.stagger * 3, child: _Marks(details.row)),
          const SizedBox(height: AppSpacing.xl),
          if (practiseFailed) ...[
            Notice(message: l10n.paperPractiseFailed, isError: true),
            const SizedBox(height: AppSpacing.md),
          ],
          if (mine != null)
            PillButton(
              key: const Key('paper-open-exam'),
              label: l10n.homeOpenExam,
              icon: Icons.play_arrow_rounded,
              onPressed: () => context.go(Routes.exam(mine.attemptId)),
            )
          else
            PillButton(
              key: const Key('paper-start'),
              label: set.ranked ? l10n.startRankedButton : l10n.paperStartTimed,
              icon: Icons.timer_rounded,
              onPressed: () => context.push(Routes.startPaper(set.noteCode)),
            ),
          // A ranked paper's answers stay on course-service (F050) and it is never practised; nor is a paper whose mock
          // is running, so its answers can't be looked up mid-exam.
          if (!set.ranked && mine == null) ...[
            const SizedBox(height: AppSpacing.md),
            PillButton(
              key: const Key('paper-practise'),
              label: l10n.paperPractise,
              icon: Icons.school_rounded,
              tone: PillTone.secondary,
              loading: practising,
              loadingLabel: l10n.paperPractiseOpening,
              onPressed: onPractise,
            ),
          ],
        ],
      ),
    );
  }
}

class _Hero extends ConsumerWidget {
  const _Hero(this.details);

  final PaperDetails details;

  Future<void> _toggle(BuildContext context, WidgetRef ref, bool saved) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    String message;
    try {
      await ref.read(savedPapersProvider.notifier).toggle(details.set.noteCode);
      message = saved ? l10n.paperUnbookmarked : l10n.paperBookmarked;
    } on Object {
      message = l10n.paperBookmarkFailed;
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final paper = details.paper;
    final saved = ref.watch(savedPapersProvider).value?.contains(details.set.noteCode) ?? false;
    final version = paper.language == 'bn' ? l10n.targetVersionBn : l10n.targetVersionEn;
    // The theme read here is the screen's: the words say white themselves (styles from outside the hero keep their
    // own colour).
    return GradientHero(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  details.course.title.of(language),
                  style: theme.textTheme.labelLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: AppSpacing.xs),
                Semantics(
                  header: true,
                  child: Text(
                    paperName(context, details.set),
                    style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: Colors.white),
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(version, style: theme.textTheme.bodyLarge?.copyWith(color: Colors.white)),
                const SizedBox(height: AppSpacing.sm),
                Text(paper.sourceIn(language), style: theme.textTheme.bodySmall?.copyWith(color: Colors.white)),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          AnimatedScale(
            scale: saved ? 1.08 : 1,
            duration: AppMotion.of(context, AppDurations.lift),
            curve: AppCurves.spring,
            child: IconButton(
              key: const Key('paper-bookmark'),
              isSelected: saved,
              tooltip: saved ? l10n.paperUnbookmark : l10n.paperBookmark,
              onPressed: () => _toggle(context, ref, saved),
              style: IconButton.styleFrom(
                foregroundColor: Colors.white,
                backgroundColor: Colors.white.withValues(alpha: saved ? 0.34 : 0.16),
                minimumSize: const Size.square(AppSizes.minTapTarget),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              icon: const Icon(Icons.bookmark_border_rounded, color: Colors.white),
              selectedIcon: const Icon(Icons.bookmark_rounded, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}

/// Questions, minutes, the questions that count toward the mark and the mark per wrong answer, from the bundle the exam
/// will run (as the start sheet shows them).
class _Facts extends StatelessWidget {
  const _Facts(this.paper);

  final ExamPaper paper;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final language = Localizations.localeOf(context).languageCode;
    final number = NumberFormat.decimalPattern(language);
    final negative = paper.negativeMarking;
    return StatTileWrap(
      balanced: true,
      tiles: [
        StatTile(
          key: const Key('paper-fact-questions'),
          icon: Icons.format_list_numbered_rounded,
          value: number.format(paper.questions.length),
          label: l10n.paperFactQuestions,
        ),
        StatTile(
          key: const Key('paper-fact-minutes'),
          icon: Icons.timer_rounded,
          value: number.format(paper.durationMin),
          label: l10n.paperFactMinutes,
        ),
        StatTile(
          key: const Key('paper-fact-scored'),
          icon: Icons.task_alt_rounded,
          value: number.format(paper.questions.length - paper.heldCount), // held questions are never scored
          label: l10n.paperFactCounted,
        ),
        StatTile(
          key: const Key('paper-fact-negative'),
          icon: Icons.remove_circle_outline,
          value: negative == Exact.zero ? localDigits('0', language) : '−${shortDecimal(negative, language)}',
          label: l10n.paperFactNegative,
        ),
      ],
    );
  }
}

class _Subjects extends ConsumerWidget {
  const _Subjects(this.paper);

  final ExamPaper paper;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final names = ref.watch(subjectNamesProvider).value;
    final number = NumberFormat.decimalPattern(language);
    return AppCard(
      key: const Key('paper-subjects'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              l10n.paperSubjectsTitle,
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final MapEntry(key: subject, value: count) in paperSubjects(paper).entries)
            Semantics(
              container: true,
              excludeSemantics: true,
              label: '${subjectName(names, subject, language)}, ${l10n.startQuestions(count)}',
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                child: Row(
                  children: [
                    Expanded(child: Text(subjectName(names, subject, language), style: theme.textTheme.bodyLarge)),
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      number.format(count),
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The best and the last mock of this paper handed in on this phone, with how many there were; the last opens its
/// result. Nothing invented: before the first mock it says so.
class _Marks extends StatelessWidget {
  const _Marks(this.row);

  final PaperRow row;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final best = row.best;
    final last = row.last;
    if (best == null || last == null) {
      return AppCard(
        key: const Key('paper-not-taken'),
        child: Row(
          children: [
            ExcludeSemantics(
              child: Icon(Icons.emoji_events_outlined, size: MediaQuery.textScalerOf(context).scale(24)),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(child: Text(l10n.paperNotTaken, style: theme.textTheme.bodyLarge)),
          ],
        ),
      );
    }
    String percent(Exact value) => l10n.paperPercent(localDigits(value.halfUp(1).format(1), language));
    void open() => context.push(Routes.result(last.attemptId));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StatTileWrap(
          balanced: true,
          tiles: [
            StatTile(
              key: const Key('paper-best'),
              icon: Icons.emoji_events_rounded,
              value: percent(best),
              label: l10n.paperBestTitle,
            ),
            StatTile(
              key: const Key('paper-last'),
              icon: Icons.history_rounded,
              value: percent(last.percent),
              label: l10n.paperLastTitle,
              hint: l10n.paperOpensResult,
              onTap: open,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.sm,
          children: [
            Text(
              l10n.paperAttempts(row.taken),
              style: theme.textTheme.bodyMedium?.copyWith(color: BrandColors.of(context).muted),
            ),
            TextButton.icon(
              key: const Key('paper-see-result'),
              onPressed: open,
              icon: const Icon(Icons.arrow_forward_rounded),
              label: Text(l10n.paperSeeResult),
            ),
          ],
        ),
      ],
    );
  }
}

class _Failed extends StatelessWidget {
  const _Failed({required this.message, required this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(AppSpacing.lg),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Notice(message: message, isError: true),
        if (onRetry case final retry?) ...[
          const SizedBox(height: AppSpacing.md),
          PillButton(label: context.l10n.tryAgain, onPressed: retry),
        ],
      ],
    ),
  );
}
