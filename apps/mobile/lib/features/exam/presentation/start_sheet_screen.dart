import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/course_api.dart';
import '../../../core/auth/session.dart';
import '../../../core/db/exam_store.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/gradient_hero.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/rise.dart';
import '../../papers/presentation/paper_text.dart';
import '../../ranked/data/ranked_starter.dart';
import '../../ranked/domain/ranked_start.dart';
import '../data/exam_controller.dart';
import '../data/exam_screens_data.dart';
import '../domain/exam_paper.dart';

/// The start sheet (FR-4.1): the paper's duration, negative marking and question count (from the bundle the exam will
/// run, with its source line), how the timer and answers work, then Start. Start saves the exam on the phone (F037) and opens question 1. While another exam runs it offers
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
    return Scaffold(
      appBar: AppTopBar(title: l10n.startTitle),
      body: SafeArea(
        child: switch (sheet) {
          AsyncData(:final value) => _Sheet(
            sheet: value,
            runningAttemptId: running?.attemptId,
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
      ),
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
    // Short, so built whole (a notice under the facts is always there for TalkBack to reach).
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Rise(
            // The theme read here is the screen's: the words say white themselves (styles from outside the hero keep
            // their own colour).
            child: GradientHero(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      paperName(context, set),
                      style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: Colors.white),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    paper.language == 'bn' ? l10n.targetVersionBn : l10n.targetVersionEn,
                    style: theme.textTheme.bodyLarge?.copyWith(color: Colors.white),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(paper.sourceIn(language), style: theme.textTheme.bodySmall?.copyWith(color: Colors.white)),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Rise(
            delay: Rise.stagger,
            child: AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Fact(icon: Icons.timer_rounded, text: l10n.startTimed(paper.durationMin)),
                  _Fact(icon: Icons.format_list_numbered_rounded, text: l10n.startQuestions(paper.questions.length)),
                  _Fact(icon: Icons.remove_circle_outline, text: negativeMarkingText(context, paper.negativeMarking)),
                  if (paper.heldCount > 0) _Fact(icon: Icons.info_outline, text: l10n.papersHeld(paper.heldCount)),
                  if (ranked) _Fact(icon: Icons.military_tech_rounded, text: l10n.startRankedOnce),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Rise(
            delay: Rise.stagger * 2,
            child: AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (ranked) ...[
                    Text(l10n.startRankedClock, style: theme.textTheme.bodyMedium?.copyWith(color: muted)),
                    const SizedBox(height: AppSpacing.sm),
                    Text(l10n.startRankedAnswers, style: theme.textTheme.bodyMedium?.copyWith(color: muted)),
                    const SizedBox(height: AppSpacing.sm),
                    Text(l10n.startRankedSending, style: theme.textTheme.bodyMedium?.copyWith(color: muted)),
                  ] else
                    Text(l10n.startRules, style: theme.textTheme.bodyMedium?.copyWith(color: muted)),
                  const SizedBox(height: AppSpacing.sm),
                  Text(l10n.startClear, style: theme.textTheme.bodyMedium?.copyWith(color: muted)),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          if (error case final message?) ...[
            Notice(message: message, isError: true),
            const SizedBox(height: AppSpacing.md),
          ],
          if (running != null) ...[
            Notice(message: l10n.startRunning),
            const SizedBox(height: AppSpacing.md),
            PillButton(label: l10n.homeOpenExam, onPressed: () => context.go(Routes.exam(running))),
          ] else
            PillButton(
              label: ranked ? l10n.startRankedButton : l10n.startButton,
              icon: Icons.play_arrow_rounded,
              loading: starting,
              loadingLabel: l10n.startStarting,
              onPressed: onStart,
            ),
        ],
      ),
    );
  }
}

/// One fact with its icon in a tinted square; the icon grows with the text.
class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final size = MediaQuery.textScalerOf(context).scale(20);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        children: [
          ExcludeSemantics(
            child: Container(
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: Color.alphaBlend(primary.withValues(alpha: 0.10), BrandColors.of(context).card),
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: Icon(icon, size: size, color: primary),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(child: Text(text, style: theme.textTheme.bodyLarge)),
        ],
      ),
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
