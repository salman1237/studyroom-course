import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/icons.dart';
import '../../../app/theme/sheet.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/course_api.dart';
import '../../../core/auth/session.dart';
import '../../../core/bubbles/bubble_glyphs.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/subjects/subject_look.dart';
import '../../../core/widgets/bubble_message.dart';
import '../../../core/widgets/demo_badge.dart';
import '../../../core/widgets/figure_row.dart';
import '../../../core/widgets/foot_bar.dart';
import '../../../core/widgets/icon_line.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/page_top.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/round_icon_button.dart';
import '../../../core/widgets/sheet_hero.dart';
import '../../../core/widgets/sheet_page.dart';
import '../../../domain/exact.dart';
import '../../course_home/domain/home.dart' show RunningExam;
import '../../exam/data/exam_controller.dart';
import '../../exam/data/exam_screens_data.dart';
import '../../exam/domain/exam_paper.dart';
import '../../practice/data/drill_controller.dart';
import '../data/catalog.dart';
import '../data/saved_papers.dart';
import '../domain/paper_rows.dart';
import 'paper_cover.dart';
import 'paper_text.dart';
import 'papers_screen.dart';
import 'subject_bubbles.dart';

/// A paper's details: the paper as the exam will run it (its bundle, downloaded now if needed), the course it is in
/// and its row of Past papers (best and last mark).
class PaperDetails {
  const PaperDetails({required this.course, required this.row, required this.sheet, this.index = 0});

  final CourseSummary course;
  final PaperRow row;
  final StartSheet sheet;

  /// Its place among the course's papers, newest first: its cover's colour, as on the shelf.
  final int index;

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
  final index = papers.rows.indexWhere((r) => r.set.noteCode == noteCode);
  if (index < 0) throw const PaperNotInCourse();
  return PaperDetails(course: papers.course, row: papers.rows[index], sheet: details, index: index);
}, retry: (_, _) => null);

/// subject → how many of [paper]'s questions are in it, in the order subjects first appear.
Map<String, int> paperSubjects(ExamPaper paper) {
  final counts = <String, int>{};
  for (final q in paper.questions) {
    counts.update(q.subject, (n) => n + 1, ifAbsent: () => 1);
  }
  return counts;
}

/// Paper details (F093, Redesign 3.0) under the paper's own cover: the paper's facts from the bundle the exam will run (as the start sheet shows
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
    // Read again (the list reloads, a paper downloaded): what is shown stays meanwhile, no spinner.
    if (details case AsyncValue(:final value?) when !details.hasError) {
      return _Page(
        details: value,
        running: running,
        practising: _practising,
        practiseFailed: _practiseFailed,
        onPractise: () => _practise(value),
      );
    }
    return PageFrame(
      title: l10n.paperDetailsTitle,
      onBack: () => context.canPop() ? context.pop() : context.go(Routes.papers),
      child: switch (details) {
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
    );
  }
}

class _Page extends ConsumerWidget {
  const _Page({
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
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final set = details.set;
    final mine = running?.noteCode == set.noteCode ? running : null; // this paper's mock is running: open it
    return Scaffold(
      body: SheetPage(
        color: SheetPalette.cover(details.index),
        child: ListView(
          padding: const EdgeInsets.only(bottom: AppSpacing.xl),
          children: [
            _Hero(details),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (practiseFailed) ...[
                    Notice(message: l10n.paperPractiseFailed, isError: true),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  _Facts(details.paper),
                  const SizedBox(height: 30),
                  _Subjects(details.paper),
                  const SizedBox(height: 30),
                  _Marks(details.row),
                  const SizedBox(height: AppSpacing.xl),
                  // What the covers on Past papers have no room for.
                  if ([
                        if (details.set.bonusCount > 0) l10n.papersBonus(details.set.bonusCount),
                        if (details.set.twinNoteCode != null)
                          details.set.language == 'bn' ? l10n.papersTwinEn : l10n.papersTwinBn,
                      ]
                      case final more when more.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                      child: Text(more.join(' · '), style: Theme.of(context).textTheme.bodyMedium),
                    ),
                  // A paper that gives other than 1 mark per right answer, and where its rules were found (F115).
                  if ([
                        ?ownMarkText(context, details.paper.markPerCorrect),
                        ?details.paper.rulesSourceIn(Localizations.localeOf(context).languageCode),
                      ]
                      case final rules when rules.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                      child: Text(
                        rules.join(' · '),
                        key: const Key('paper-rules'),
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                  Text(
                    details.paper.sourceIn(Localizations.localeOf(context).languageCode),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: FootBar(
        children: [
          if (mine != null)
            PillButton(
              key: const Key('paper-open-exam'),
              label: l10n.homeOpenExam,
              onPressed: () => context.go(Routes.exam(mine.attemptId)),
            )
          else ...[
            // A ranked paper's answers stay on course-service (F050) and it is never practised; nor is a paper whose
            // mock is running, so its answers can't be looked up mid-exam.
            if (!set.ranked)
              PillButton(
                key: const Key('paper-practise'),
                label: l10n.paperPractise,
                tone: PillTone.secondary,
                dense: true,
                loading: practising,
                loadingLabel: l10n.paperPractiseOpening,
                onPressed: onPractise,
              ),
            PillButton(
              key: const Key('paper-start'),
              label: set.ranked ? l10n.startRankedButton : l10n.paperStartTimed,
              dense: true,
              onPressed: () => context.push(Routes.startPaper(set.noteCode)),
            ),
          ],
        ],
      ),
    );
  }
}

/// The paper's cover as the head of its page: back, the bookmark, the year in bubbles, its name and target.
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
    final language = Localizations.localeOf(context).languageCode;
    final set = details.set;
    final saved = ref.watch(savedPapersProvider).value?.contains(set.noteCode) ?? false;
    final guest = ref.watch(sessionProvider).value is GuestSession;
    const quiet = Color(0x73FFFFFF);
    return SheetHero(
      color: SheetPalette.cover(details.index),
      padding: EdgeInsets.zero,
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(AppRadius.lg)),
      child: Builder(
        builder: (context) {
          final text = Theme.of(context).textTheme;
          return SafeArea(
            bottom: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, AppSpacing.xs, 14, AppSpacing.xs),
                  child: Row(
                    children: [
                      RoundIconButton(
                        icon: AppIcons.arrowBack,
                        tooltip: context.l10n.back,
                        ground: Colors.transparent,
                        onPressed: () => context.canPop() ? context.pop() : context.go(Routes.papers),
                      ),
                      const Spacer(),
                      if (guest)
                        const Padding(
                          padding: EdgeInsets.only(right: AppSpacing.sm),
                          child: DemoBadge(),
                        ),
                      IconButton(
                        key: const Key('paper-bookmark'),
                        isSelected: saved,
                        tooltip: saved ? l10n.paperUnbookmark : l10n.paperBookmark,
                        onPressed: () => _toggle(context, ref, saved),
                        style: IconButton.styleFrom(
                          minimumSize: const Size.square(AppSizes.minTapTarget),
                          backgroundColor: saved ? SheetPalette.onSheet : quiet,
                          foregroundColor: saved ? Colors.white : SheetPalette.onSheet,
                        ),
                        icon: const Icon(AppIcons.bookmark, size: 22),
                      ),
                    ],
                  ),
                ),
                CoverYear(set.academicYear, height: 12, animate: true),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, AppSpacing.sm, 20, 22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(header: true, child: Text(paperName(context, set), style: text.headlineMedium)),
                      const SizedBox(height: 2),
                      Text(
                        details.course.title.of(language), // it names the version too
                        style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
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
    final counted = paper.questions.length - paper.heldCount; // held questions are never scored
    return FigureRow([
      Figure(
        key: const Key('paper-fact-questions'),
        value: number.format(paper.questions.length),
        label: l10n.paperFactQuestions,
      ),
      Figure(
        key: const Key('paper-fact-minutes'),
        value: number.format(paper.durationMin),
        label: l10n.paperFactMinutes,
      ),
      if (paper.heldCount > 0)
        Figure(key: const Key('paper-fact-scored'), value: number.format(counted), label: l10n.paperFactCounted),
      Figure(
        key: const Key('paper-fact-negative'),
        value: negative == Exact.zero ? localDigits('0', language) : '\u2212${shortDecimal(negative, language)}',
        label: l10n.paperFactWrong,
      ),
    ]);
  }
}

class _Subjects extends ConsumerWidget {
  const _Subjects(this.paper);

  final ExamPaper paper;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final language = Localizations.localeOf(context).languageCode;
    final names = ref.watch(subjectNamesProvider).value;
    final number = NumberFormat.decimalPattern(language);
    final counts = paperSubjects(paper);
    return Column(
      key: const Key('paper-subjects'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(l10n.paperInside, style: text.titleLarge)),
        const SizedBox(height: AppSpacing.md),
        SubjectBubbles(counts),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = MediaQuery.textScalerOf(context).scale(1) > 1.35 ? 1 : 2;
            final width = (constraints.maxWidth - 18 * (columns - 1)) / columns;
            return Wrap(
              spacing: 18,
              runSpacing: 9,
              children: [
                for (final MapEntry(key: subject, value: count) in counts.entries)
                  SizedBox(
                    width: width,
                    child: Semantics(
                      container: true,
                      excludeSemantics: true,
                      label: '${subjectName(names, subject, language)}, ${l10n.startQuestions(count)}',
                      child: Row(
                        children: [
                          Container(
                            width: 13,
                            height: 13,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: SubjectLook.of(subject).colors(context).fill,
                            ),
                          ),
                          const SizedBox(width: 9),
                          Expanded(child: Text(subjectName(names, subject, language), style: text.bodyLarge)),
                          const SizedBox(width: AppSpacing.sm),
                          Text(number.format(count), style: text.titleMedium),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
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
    final heading = Semantics(header: true, child: Text(l10n.paperYourMarks, style: theme.textTheme.titleLarge));
    if (best == null || last == null) {
      return Column(
        key: const Key('paper-not-taken'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          heading,
          const SizedBox(height: AppSpacing.sm),
          Text(l10n.paperNotTaken, style: theme.textTheme.bodyLarge?.copyWith(color: BrandColors.of(context).muted)),
        ],
      );
    }
    String percent(Exact value) => l10n.paperPercent(localDigits(value.halfUp(1).format(1), language));
    void open() => context.push(Routes.result(last.attemptId));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading,
        const SizedBox(height: AppSpacing.sm),
        IconLine(
          key: const Key('paper-best'),
          icon: AppIcons.trophy,
          title: '${l10n.paperBestTitle}: ${percent(best)}',
          body: l10n.paperAttempts(row.taken),
        ),
        MergeSemantics(
          key: const Key('paper-last'),
          child: Semantics(
            button: true,
            hint: l10n.paperOpensResult,
            child: InkWell(
              onTap: open,
              borderRadius: BorderRadius.circular(AppRadius.card),
              child: Row(
                children: [
                  Expanded(
                    child: IconLine(
                      icon: AppIcons.history,
                      title: '${l10n.paperLastTitle}: ${percent(last.percent)}',
                      body: l10n.paperSeeResult,
                    ),
                  ),
                  ExcludeSemantics(child: Icon(AppIcons.chevronRight, color: BrandColors.of(context).muted)),
                ],
              ),
            ),
          ),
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
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      child: BubbleMessage(
        picture: BubblePictures.cross,
        title: message,
        announce: true,
        action: switch (onRetry) {
          final retry? => PillButton(label: context.l10n.tryAgain, expand: false, onPressed: retry),
          null => null,
        },
      ),
    ),
  );
}
