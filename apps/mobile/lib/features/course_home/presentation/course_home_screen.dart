import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/course_api.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/notice.dart';
import '../../auth/presentation/sign_out_button.dart';
import '../../exam/data/exam_controller.dart';
import '../../papers/presentation/paper_text.dart';
import '../data/course_home_data.dart';
import '../domain/home.dart';

/// Course home (FR-2.2, FR-7.4): the target's name, the readiness ring ("—" before the first mock), Continue (the
/// running exam, or the suggested next paper; the friendly first step for a new student) and shortcuts.
class CourseHomeScreen extends ConsumerWidget {
  const CourseHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final home = ref.watch(courseHomeProvider);
    final clock = ref.watch(homeClockProvider);
    return Scaffold(
      appBar: AppTopBar(
        title: l10n.homeTitle,
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: l10n.settingsTitle,
            onPressed: () => context.push(Routes.settings),
          ),
          const SignOutButton(),
        ],
      ),
      body: SafeArea(
        child: switch (home) {
          AsyncData(:final value) => _Home(value, clock),
          AsyncError(:final error) => _Failed(error),
          _ => Center(
            child: Semantics(label: l10n.homeLoading, child: const CircularProgressIndicator()),
          ),
        },
      ),
    );
  }
}

class _Failed extends ConsumerWidget {
  const _Failed(this.error);

  final Object error;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final gone = error is CourseApiNotFound; // the chosen course is no longer served: choose again
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Notice(
              message: switch (error) {
                CourseApiNotFound() => l10n.homeTargetGone,
                CourseApiUnavailable() => l10n.homeLoadFailedOffline,
                _ => l10n.homeLoadFailed,
              },
              isError: true,
            ),
            const SizedBox(height: AppSpacing.lg),
            FilledButton(
              onPressed: gone ? () => context.push(Routes.target) : () => ref.invalidate(courseHomeProvider),
              child: Text(gone ? l10n.homeChooseTarget : l10n.tryAgain),
            ),
          ],
        ),
      ),
    );
  }
}

class _Home extends StatelessWidget {
  const _Home(this.home, this.clock);

  final CourseHome home;
  final DateTime Function() clock;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final language = Localizations.localeOf(context).languageCode;
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        if (home.offline) ...[Notice(message: l10n.homeOffline), const SizedBox(height: AppSpacing.md)],
        const _HandInNotice(),
        Semantics(
          header: true,
          child: Text(home.course.course.title.of(language), style: theme.textTheme.headlineSmall),
        ),
        const SizedBox(height: AppSpacing.lg),
        _Readiness(home.readiness),
        const SizedBox(height: AppSpacing.lg),
        _NextStepCard(home.next, clock),
        const SizedBox(height: AppSpacing.xl),
        Semantics(header: true, child: Text(l10n.homeShortcuts, style: theme.textTheme.titleMedium)),
        const SizedBox(height: AppSpacing.sm),
        _Shortcut(icon: Icons.description_outlined, label: l10n.papersTitle, route: Routes.papers),
        _Shortcut(icon: Icons.edit_note_outlined, label: l10n.practiceTitle, route: Routes.practice),
        _Shortcut(icon: Icons.insights_outlined, label: l10n.progressTitle, route: Routes.progress),
      ],
    );
  }
}

/// An exam handed in without the student pressing Submit (its timer ran out while they were away or the app was
/// closed, or its paper couldn't be read again on reopen): said once, until its result is opened.
class _HandInNotice extends ConsumerWidget {
  const _HandInNotice();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final handIn = ref.watch(handInNoticeProvider);
    if (handIn == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Notice(
            message: switch (handIn.reason) {
              HandInReason.timeUp => l10n.examTimeUpSubmitted,
              HandInReason.unreadable => l10n.homeHandedInUnreadable,
            },
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: () => context.push(Routes.result(handIn.attemptId)),
              child: Text(l10n.homeSeeResult),
            ),
          ),
        ],
      ),
    );
  }
}

/// The ring: the estimate out of 100, or "—" (never 0) before the first mock, always labelled "estimate".
class _Readiness extends StatelessWidget {
  const _Readiness(this.value);

  final int? value;

  static const double _size = 128;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final value = this.value;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final number = value == null ? '—' : NumberFormat.decimalPattern(locale).format(value);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Semantics(
          container: true,
          label: value == null ? l10n.homeReadinessSemanticsNone : l10n.homeReadinessSemantics(value),
          child: ExcludeSemantics(
            child: Column(
              children: [
                SizedBox.square(
                  dimension: _size,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CircularProgressIndicator(
                        value: (value ?? 0) / 100,
                        strokeWidth: 10,
                        backgroundColor: scheme.surfaceContainerHighest,
                        color: scheme.primary,
                      ),
                      Padding(
                        padding: const EdgeInsets.all(AppSpacing.xl),
                        child: FittedBox(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(number, style: theme.textTheme.displaySmall),
                              if (value != null) Text(l10n.homeReadinessOutOf, style: theme.textTheme.bodySmall),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(l10n.homeReadinessLabel, style: theme.textTheme.titleMedium, textAlign: TextAlign.center),
                if (value == null) Text(l10n.homeReadinessEmpty, textAlign: TextAlign.center),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NextStepCard extends StatefulWidget {
  const _NextStepCard(this.next, this.clock);

  final NextStep next;
  final DateTime Function() clock;

  @override
  State<_NextStepCard> createState() => _NextStepCardState();
}

class _NextStepCardState extends State<_NextStepCard> {
  /// While an exam runs, the minutes left are read again every few seconds, so they count down and turn into
  /// "time is up" on a Home screen left open.
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _watch();
  }

  @override
  void didUpdateWidget(_NextStepCard old) {
    super.didUpdateWidget(old);
    _watch();
  }

  void _watch() {
    final running = widget.next is ContinueExam;
    if (running && _tick == null) {
      _tick = Timer.periodic(const Duration(seconds: 5), (_) => setState(() {}));
    } else if (!running) {
      _tick?.cancel();
      _tick = null;
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final (String title, List<String> lines, String? action, VoidCallback? onPressed) = switch (widget.next) {
      final ContinueExam step => (
        l10n.homeContinueExam,
        [
          if (step.set case final set?) paperName(context, set),
          switch (step.minutesLeft(widget.clock())) {
            0 => l10n.homeTimeUp,
            final m => l10n.homeMinutesLeft(m),
          },
        ],
        l10n.homeOpenExam,
        () => context.push(Routes.exam(step.exam.attemptId)),
      ),
      NextPaper(:final set, :final first) => (
        first ? l10n.homeFirstStepTitle : l10n.homeNextPaper,
        [
          if (first) l10n.homeFirstStepBody,
          paperName(context, set),
          l10n.homePaperFacts(set.questionCount, set.durationMin),
        ],
        l10n.homeStartPaper,
        () => context.push(Routes.startPaper(set.noteCode)),
      ),
      NoPaper() => (l10n.homeNoPapers, const <String>[], null, null),
    };
    final theme = Theme.of(context);
    return Card(
      color: theme.colorScheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                title,
                style: theme.textTheme.titleLarge?.copyWith(color: theme.colorScheme.onPrimaryContainer),
              ),
            ),
            for (final line in lines) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(line, style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onPrimaryContainer)),
            ],
            if (action != null) ...[
              const SizedBox(height: AppSpacing.md),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: FilledButton(onPressed: onPressed, child: Text(action)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Shortcut extends StatelessWidget {
  const _Shortcut({required this.icon, required this.label, required this.route});

  final IconData icon;
  final String label;
  final String route;

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      minTileHeight: AppSizes.minTapTarget + AppSpacing.sm,
      leading: Icon(icon),
      title: Text(label),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.go(route),
    ),
  );
}
