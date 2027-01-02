import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/icons.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/course_api.dart';
import '../../../core/auth/session.dart';
import '../../../core/bubbles/bubble_glyphs.dart';
import '../../../core/db/exam_store.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/bubble_message.dart';
import '../../../core/widgets/foot_bar.dart';
import '../../../core/widgets/icon_line.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/page_top.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/practice_note.dart';
import '../../papers/presentation/paper_text.dart';
import '../../ranked/data/ranked_starter.dart';
import '../../ranked/domain/ranked_start.dart';
import '../data/exam_controller.dart';
import '../data/exam_screens_data.dart';
import '../domain/exam_paper.dart';

/// The start sheet (FR-4.1): the paper's duration, negative marking and question count (from the bundle the exam will
/// run, with the common note), how the timer and answers work, then Start. Start saves the exam on the phone (F037) and opens question 1. While another exam runs it offers
/// that exam instead (one at a time, Data_Model §2).
class StartSheetScreen extends ConsumerStatefulWidget {
  const StartSheetScreen({required this.noteCode, super.key});

  final String noteCode;

  @override
  ConsumerState<StartSheetScreen> createState() => _StartSheetScreenState();
}

class _StartSheetScreenState extends ConsumerState<StartSheetScreen> {
  bool _starting = false;
  String? _error;

  Future<void> _start(StartSheet sheet) async {
    final l10n = context.l10n;
    setState(() {
      _starting = true;
      _error = null;
    });
    try {
      // The exam store failed to open earlier: this tap tries it afresh (an error is otherwise kept).
      if (ref.read(examControllerProvider).hasError) ref.invalidate(examControllerProvider);
      await ref.read(examControllerProvider.future); // a saved exam is reopened before a new one may start
      final demo = ref.read(sessionProvider).value is GuestSession;
      final exam = ref.read(examControllerProvider.notifier);
      final String attemptId;
      if (sheet.set.ranked) {
        // F050: course-service starts it (its id, its clock) and serves the paper without answers.
        final ranked = await ref.read(rankedStarterProvider).start(sheet.set.noteCode);
        attemptId = await exam.startRanked(ranked, courseId: sheet.courseId);
      } else {
        attemptId = await exam.start(sheet.bundleText, courseId: sheet.courseId, demo: demo);
      }
      if (mounted) context.go(Routes.exam(attemptId));
      return;
    } on ExamAlreadyRunning {
      _error = l10n.startRunning;
    } on RankedOnPhone catch (e) {
      if (mounted) context.go(Routes.result(e.attemptId)); // handed in on this phone: its result says where it stands
      return;
    } on CourseApiConflict {
      _error = l10n.startRankedTaken;
    } on CourseApiNotFound {
      _error = l10n.startRankedGone;
    } on CourseApiUnauthorized {
      _error = l10n.signInAgain;
    } on CourseApiUnavailable {
      _error = l10n.startRankedOffline;
    } on RankedShapeError {
      _error = l10n.startLoadFailed;
    } on Object {
      _error = l10n.startLoadFailed; // a paper the phone can't grade, storage failing
    }
    if (mounted) setState(() => _starting = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final sheet = ref.watch(startSheetProvider(widget.noteCode));
    final running = runningExamOf(ref.watch(examControllerProvider));
    return PageFrame(
      title: l10n.startTitle,
      onBack: () => context.canPop() ? context.pop() : context.go(Routes.paper(widget.noteCode)),
      child: switch (sheet) {
        AsyncData(:final value) => _Sheet(
          sheet: value,
          runningAttemptId: _starting ? null : running?.attemptId, // its own exam: it is on its way there
          starting: _starting,
          error: running == null ? _error : null, // the running exam's own notice says it once
          onStart: () => _start(value),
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
              : () => ref.invalidate(startSheetProvider(widget.noteCode)),
        ),
        _ => Center(
          child: Semantics(label: l10n.homeLoading, child: const CircularProgressIndicator()),
        ),
      },
    );
  }
}

class _Sheet extends StatelessWidget {
  const _Sheet({
    required this.sheet,
    required this.runningAttemptId,
    required this.starting,
    required this.error,
    required this.onStart,
  });

  final StartSheet sheet;
  final String? runningAttemptId;
  final bool starting;
  final String? error;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final set = sheet.set;
    final paper = sheet.paper;
    final ranked = set.ranked;
    final language = Localizations.localeOf(context).languageCode;
    final running = runningAttemptId;
    final muted = BrandColors.of(context).muted;
    final answers = AnswerColors.of(context);
    final negative = negativeMarkingText(context, paper.negativeMarking);
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, AppSpacing.sm, 20, AppSpacing.xl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    l10n.startHeadline(paper.durationMin, paper.questions.length),
                    style: theme.textTheme.headlineMedium,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  '${paperName(context, set)} · ${paper.language == 'bn' ? l10n.targetVersionBn : l10n.targetVersionEn}',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(l10n.startQuiet, style: theme.textTheme.bodyLarge?.copyWith(color: muted)),
                const SizedBox(height: AppSpacing.md),
                IconLine(
                  icon: ranked ? AppIcons.server : AppIcons.timer,
                  title: l10n.startClockTitle,
                  body: ranked ? l10n.startRankedClock : l10n.startClockBody,
                ),
                if (ownMarkText(context, paper.markPerCorrect) case final own?)
                  IconLine(
                    key: const Key('start-own-mark'),
                    icon: AppIcons.check,
                    title: own,
                    body: paper.rulesSourceIn(language),
                    color: answers.correct,
                    ground: answers.correctSoft,
                  ),
                IconLine(
                  icon: AppIcons.blank,
                  title: negative,
                  body: l10n.startBlankBody,
                  color: answers.wrong,
                  ground: answers.wrongSoft,
                ),
                IconLine(
                  icon: AppIcons.pencil,
                  title: l10n.startChangeTitle,
                  body: l10n.startChangeBody,
                  color: answers.correct,
                  ground: answers.correctSoft,
                ),
                if (paper.heldCount > 0)
                  IconLine(
                    icon: AppIcons.info,
                    title: l10n.papersHeld(paper.heldCount),
                    color: answers.held,
                    ground: answers.heldSoft,
                  ),
                if (ranked) ...[
                  IconLine(icon: AppIcons.target, title: l10n.startRankedOnce),
                  IconLine(
                    icon: AppIcons.medal,
                    title: l10n.startRankedAnswers,
                    body: l10n.startRankedSending,
                    color: answers.correct,
                    ground: answers.correctSoft,
                  ),
                ],
                const SizedBox(height: AppSpacing.md),
                const PracticeNote(),
              ],
            ),
          ),
        ),
        // Over the button, which stays: why it didn't start must never lie below the fold.
        if (error != null || running != null)
          // At a large text size it scrolls in its part of the page, so the button stays.
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.3),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, AppSpacing.sm),
              child: error != null ? Notice(message: error!, isError: true) : Notice(message: l10n.startRunning),
            ),
          ),
        FootBar(
          children: [
            if (running != null)
              PillButton(label: l10n.homeOpenExam, onPressed: () => context.go(Routes.exam(running)))
            else
              PillButton(
                label: ranked ? l10n.startRankedButton : l10n.startButton,
                loading: starting,
                loadingLabel: l10n.startStarting,
                onPressed: onStart,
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
