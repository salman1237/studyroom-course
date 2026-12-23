import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/notice.dart';
import '../../../domain/exact.dart';
import '../../exam/data/exam_controller.dart';
import '../../exam/data/exam_screens_data.dart';
import '../../exam/presentation/exam_text.dart';
import '../data/result_data.dart';
import '../domain/attempt_result.dart';

/// A submitted attempt's result (FR-5.1, Exam_Engine_Spec §5): mark, percent, right/wrong/blank/held, per subject,
/// time taken and the change since the last attempt of the same paper; the phone's grading at once, then
/// course-service's when it arrives (shown as it is, without alarm).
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
    return PopScope(
      canPop: false, // back goes home: the exam it came from is over
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.go(Routes.home);
      },
      child: Scaffold(
        appBar: AppTopBar(
          title: null, // in the body: "Result" beside the Demo badge was cut at text scale 2.0
          leading: IconButton(
            icon: const Icon(Icons.close),
            tooltip: l10n.examBackHome,
            onPressed: () => context.go(Routes.home),
          ),
        ),
        body: SafeArea(
          child: switch (view) {
            AsyncData(:final value) => _Result(view: value),
            AsyncError(:final error) => _Failed(
              message: error is ResultNotFound ? l10n.resultNotFound : l10n.resultLoadFailed,
              onRetry: error is ResultNotFound ? null : () => ref.invalidate(resultProvider(widget.attemptId)),
            ),
            _ => Center(
              child: Semantics(label: l10n.resultLoading, child: const CircularProgressIndicator()),
            ),
          },
        ),
      ),
    );
  }
}

class _Result extends ConsumerWidget {
  const _Result({required this.view});

  final ResultView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final language = Localizations.localeOf(context).languageCode;
    final result = view.result;
    String digits(Object value) => localDigits('$value', language);
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        Semantics(header: true, child: Text(l10n.resultTitle, style: theme.textTheme.headlineMedium)),
        const SizedBox(height: AppSpacing.sm),
        if (view.paper case final paper?)
          Text(paper.sourceIn(language), style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
        if (view.timeUp) ...[const SizedBox(height: AppSpacing.md), Notice(message: l10n.examTimeUpSubmitted)],
        const SizedBox(height: AppSpacing.lg),
        if (result == null)
          Notice(message: view.status == ResultStatus.demo ? l10n.resultNotMarkedDemo : l10n.resultNotMarked)
        else ...[
          _Mark(result: result),
          const SizedBox(height: AppSpacing.lg),
          _Counts(result: result),
          const SizedBox(height: AppSpacing.lg),
          Text(
            l10n.resultTimeTaken(timeLeftText(Duration(seconds: result.timeTakenSeconds), language)),
            style: theme.textTheme.bodyLarge,
          ),
          const SizedBox(height: AppSpacing.md),
          _Comparison(result: result, previous: view.previous, otherRelease: view.previousOtherRelease),
          const SizedBox(height: AppSpacing.xl),
          Semantics(header: true, child: Text(l10n.resultBySubject, style: theme.textTheme.titleMedium)),
          const SizedBox(height: AppSpacing.sm),
          for (final MapEntry(key: subject, value: line) in result.bySubject.entries)
            _SubjectRow(subject: subject, line: line, digits: digits),
        ],
        const SizedBox(height: AppSpacing.lg),
        _Status(status: view.status),
        const SizedBox(height: AppSpacing.xl),
        // Review needs the paper as it ran (F040); one this build can't read has nothing to show.
        if (view.paper != null) ...[
          FilledButton.tonalIcon(
            onPressed: () => context.push(Routes.review(view.exam.attemptId)),
            icon: const Icon(Icons.fact_check_outlined),
            label: Text(l10n.reviewOpen),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        FilledButton(onPressed: () => context.go(Routes.home), child: Text(l10n.examBackHome)),
      ],
    );
  }
}

class _Mark extends StatelessWidget {
  const _Mark({required this.result});

  final AttemptResult result;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final mark = markText(result.mark, language);
    final percent = l10n.resultPercentValue(localDigits(result.percent, language));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.resultMark, style: theme.textTheme.titleMedium),
            Semantics(
              container: true,
              label: '${l10n.resultMarkValue(mark)}, $percent',
              excludeSemantics: true,
              child: Wrap(
                spacing: AppSpacing.md,
                crossAxisAlignment: WrapCrossAlignment.end,
                children: [
                  Text(mark, style: theme.textTheme.displaySmall),
                  Text(percent, style: theme.textTheme.headlineSmall),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(l10n.resultCounted(result.scoredTotal), style: theme.textTheme.bodyMedium),
          ],
        ),
      ),
    );
  }
}

/// Right, wrong, blank and held (and bonus when there are any): each with its colour, icon and word (Rule E5).
class _Counts extends StatelessWidget {
  const _Counts({required this.result});

  final AttemptResult result;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).extension<AnswerColors>()!;
    final c = result.counts;
    return Column(
      children: [
        _CountRow(icon: Icons.check_circle, color: colors.correct, label: l10n.resultRight, count: c.right),
        _CountRow(icon: Icons.cancel, color: colors.wrong, label: l10n.resultWrong, count: c.wrong),
        _CountRow(icon: Icons.remove_circle_outline, color: colors.blank, label: l10n.resultBlank, count: c.blank),
        _CountRow(icon: Icons.hourglass_top, color: colors.held, label: l10n.resultHeld, count: c.held),
        if (c.bonus > 0)
          _CountRow(icon: Icons.card_giftcard, color: colors.correct, label: l10n.resultBonus, count: c.bonus),
      ],
    );
  }
}

class _CountRow extends StatelessWidget {
  const _CountRow({required this.icon, required this.color, required this.label, required this.count});

  final IconData icon;
  final Color color;
  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final number = localDigits('$count', Localizations.localeOf(context).languageCode);
    return Semantics(
      container: true,
      label: context.l10n.resultCountLabel(label, number),
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSizes.minTapTarget),
        child: Row(
          children: [
            Icon(icon, color: color),
            const SizedBox(width: AppSpacing.md),
            Expanded(child: Text(label, style: theme.textTheme.bodyLarge)),
            const SizedBox(width: AppSpacing.md),
            Text(number, style: theme.textTheme.titleLarge),
          ],
        ),
      ),
    );
  }
}

/// The change since the last attempt of the same paper (Exam_Engine_Spec §5): "Updated paper" when its release
/// changed in between.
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
        Text(
          l10n.resultChange(localDigits(markChange(result.mark, last.mark), language)),
          style: theme.textTheme.bodyLarge,
        ),
        if (otherRelease) ...[
          const SizedBox(height: AppSpacing.xs),
          Chip(avatar: const Icon(Icons.update), label: Text(l10n.resultUpdatedPaper)),
        ],
      ],
    );
  }
}

/// A reported mark as the student reads it: a real minus sign (as "−0.25 for each wrong answer" has), the language's
/// digits. The text itself is never parsed, so no double is involved.
String markText(String mark, String languageCode) =>
    localDigits(mark.startsWith('-') ? '\u2212${mark.substring(1)}' : mark, languageCode);

/// "+3.75", "−1.25" or "0.00": the difference of two reported marks, at the places [now] is written with.
String markChange(String now, String before) {
  final places = now.contains('.') ? now.length - now.indexOf('.') - 1 : 0;
  final change = Exact.tryParse(now)! - Exact.tryParse(before)!;
  final size = (change.isNegative ? -change : change).halfUp(places).format(places);
  if (change == Exact.zero) return size;
  return change.isNegative ? '\u2212$size' : '+$size';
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
    final language = Localizations.localeOf(context).languageCode;
    final names = ref.watch(subjectNamesProvider).value;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(subjectName(names, subject, language), style: theme.textTheme.titleSmall),
          Text(
            l10n.resultSubjectLine(
              markText(line.mark, language),
              digits(line.right),
              digits(line.wrong),
              digits(line.blank),
            ),
            style: theme.textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}

class _Status extends StatelessWidget {
  const _Status({required this.status});

  final ResultStatus status;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final (icon, text) = switch (status) {
      ResultStatus.confirmed => (Icons.cloud_done_outlined, l10n.resultConfirmed),
      ResultStatus.waiting => (Icons.cloud_upload_outlined, l10n.resultWaiting),
      ResultStatus.waitingSignIn => (Icons.login, l10n.resultWaitingSignIn),
      ResultStatus.refused => (Icons.cloud_off_outlined, l10n.resultRefused),
      ResultStatus.demo => (Icons.phone_android, l10n.resultDemo),
    };
    return Row(
      children: [
        Icon(icon, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(width: AppSpacing.sm),
        Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
      ],
    );
  }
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
          if (onRetry case final retry?) FilledButton(onPressed: retry, child: Text(l10n.tryAgain)),
          TextButton(onPressed: () => context.go(Routes.home), child: Text(l10n.examBackHome)),
        ],
      ),
    );
  }
}
