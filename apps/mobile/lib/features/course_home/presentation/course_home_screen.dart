import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:material_ui/material_ui.dart';

import '../../reminders/data/streak_data.dart';
import '../../reminders/presentation/streak_card.dart';
import '../../../app/routes.dart';
import '../../../app/theme/motion.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/analytics/crash_consent_widgets.dart';
import '../../../core/api/course_api.dart';
import '../../../core/auth/session.dart';
import '../../../core/db/exam_store.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/gradient_hero.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/readiness_ring.dart';
import '../../../core/widgets/rise.dart';
import '../../../core/widgets/stat_tile.dart';
import '../../../core/l10n/digits.dart';
import '../../exam/data/exam_screens_data.dart' show subjectName, subjectNamesProvider;
import '../../progress/domain/progress.dart' show weakestSubject;
import '../../universities/data/guide_repository.dart';
import '../../universities/domain/guide.dart';
import '../../universities/presentation/guide_text.dart';
import '../../auth/presentation/sign_out_button.dart';
import '../../exam/data/exam_controller.dart';
import '../../papers/data/catalog.dart';
import '../../papers/presentation/paper_text.dart';
import '../../result/presentation/result_screen.dart' show markText;
import '../data/course_home_data.dart';
import '../domain/home.dart';

/// Course home (FR-2.2, FR-7.4): the target's name, the readiness ring ("—" before the first mock), Continue (the
/// running exam, or the suggested next paper; the friendly first step for a new student) and shortcuts.
/// The look (D-045): a greeting, the avatar to Settings, the target and ring on the gradient hero, round tiles.
class CourseHomeScreen extends ConsumerWidget {
  const CourseHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final loaded = ref.watch(courseHomeProvider);
    // The streak card is part of the page from its first frame (F059): waiting for its first read (a few ms) means
    // nothing below it jumps down after the page shows. A failed read counts as read (the card then hides itself).
    final streak = ref.watch(streakProvider);
    final streakRead = streak.hasValue || streak.hasError; // a reload keeps the last streak on screen
    final home = loaded is AsyncData && !streakRead ? const AsyncLoading<CourseHome>() : loaded;
    final clock = ref.watch(homeClockProvider);
    return Scaffold(
      // With data the title is the body's heading, under the greeting; loading or failed, the app bar names the screen.
      appBar: AppTopBar(title: home is AsyncData ? null : l10n.homeTitle, actions: const [_Avatar(), SignOutButton()]),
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
            PillButton(
              label: gone ? l10n.homeChooseTarget : l10n.tryAgain,
              onPressed: gone ? () => context.push(Routes.target) : () => ref.invalidate(courseHomeProvider),
            ),
          ],
        ),
      ),
    );
  }
}

class _Home extends ConsumerWidget {
  const _Home(this.home, this.clock);

  final CourseHome home;
  final DateTime Function() clock;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final muted = BrandColors.of(context).muted;
    final signedIn = ref.watch(sessionProvider).value is SignedIn;
    final hour = clock().toLocal().hour;
    // Redesign 2.0 (F092, D-073): with the Campus365 username when there is one (shown, never stored or logged).
    final session = ref.watch(sessionProvider).value;
    final name = session is SignedIn ? session.user?.username.trim() ?? '' : '';
    final greeting = switch ((hour >= 4 && hour < 12, hour >= 12 && hour < 17, name.isEmpty)) {
      (true, _, true) => l10n.homeGreetingMorning,
      (true, _, false) => l10n.homeGreetingMorningNamed(name),
      (_, true, true) => l10n.homeGreetingAfternoon,
      (_, true, false) => l10n.homeGreetingAfternoonNamed(name),
      (_, _, true) => l10n.homeGreetingEvening,
      (_, _, false) => l10n.homeGreetingEveningNamed(name),
    };
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.xl),
      children: [
        Text(
          greeting,
          style: theme.textTheme.bodyMedium?.copyWith(color: muted, fontWeight: FontWeight.w600),
        ),
        Semantics(header: true, child: Text(l10n.homeTitle, style: theme.textTheme.headlineSmall)),
        const SizedBox(height: AppSpacing.lg),
        if (home.offline) ...[Notice(message: l10n.homeOffline), const SizedBox(height: AppSpacing.md)],
        const _HandInNotice(),
        _CorrectionNotices(home.course),
        const CrashConsentCard(),
        Rise(child: _TargetHero(home)),
        const SizedBox(height: AppSpacing.lg),
        // Continue stays right under the hero: the one thing to do next is never scrolled away.
        Rise(delay: Rise.stagger, child: _NextStepCard(home.next, clock)),
        const SizedBox(height: AppSpacing.lg),
        // A new student has nothing to count yet: the first-step card above says what to do instead of a row of 0s.
        if (home.activity.answered > 0 || home.activity.mocksSubmittedAt.isNotEmpty) ...[
          Rise(delay: Rise.stagger, child: _StatTiles(home.activity)),
          const SizedBox(height: AppSpacing.lg),
        ],
        // A course with no papers has nothing to do today: no mission.
        if (home.next is! NoPaper) ...[
          Rise(delay: Rise.stagger, child: _MissionCard(home, clock)),
          const SizedBox(height: AppSpacing.lg),
        ],
        const Rise(delay: Rise.stagger, child: StreakCard()),
        const SizedBox(height: AppSpacing.lg),
        Rise(delay: Rise.stagger * 2, child: _QuickLinks(home)),
        const SizedBox(height: AppSpacing.xl),
        Rise(
          delay: Rise.stagger * 2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(header: true, child: Text(l10n.homeShortcuts, style: theme.textTheme.titleMedium)),
              const SizedBox(height: AppSpacing.md),
              _Tiles([
                _Tile(
                  icon: Icons.description_rounded,
                  label: l10n.papersTitle,
                  colors: const [AppPalette.indigoBright, AppPalette.indigo],
                  onTap: () => context.go(Routes.papers),
                ),
                _Tile(
                  icon: Icons.bolt_rounded, // as on the bottom bar
                  label: l10n.practiceTitle,
                  colors: const [AppPalette.violetBright, AppPalette.violet],
                  onTap: () => context.go(Routes.practice),
                ),
                _Tile(
                  icon: Icons.insights_rounded,
                  label: l10n.progressTitle,
                  colors: const [AppPalette.fuchsia, AppPalette.fuchsiaDeep],
                  onTap: () => context.go(Routes.progress),
                ),
                // Signed in only, as on Progress: in demo mode the leaderboard has nothing to show.
                if (signedIn)
                  _Tile(
                    icon: Icons.leaderboard_rounded,
                    label: l10n.leaderboardTitle,
                    colors: const [AppPalette.sky, AppPalette.indigoBright],
                    onTap: () => context.push(Routes.leaderboard),
                  ),
              ]),
            ],
          ),
        ),
      ],
    );
  }
}

/// The student's avatar, which opens Settings: their first letter when Campus365 gave a name, else a person.
class _Avatar extends ConsumerWidget {
  const _Avatar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider).value;
    final name = session is SignedIn ? session.user?.username.trim() ?? '' : '';
    final brand = BrandColors.of(context);
    return IconButton(
      tooltip: context.l10n.settingsTitle,
      onPressed: () => context.push(Routes.settings),
      // TalkBack says "Settings" (the tooltip); the letter would only be noise.
      icon: ExcludeSemantics(
        child: Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, gradient: brand.heroGradient),
          child: name.isEmpty
              ? const Icon(Icons.person_rounded, color: Colors.white, size: 22)
              : Text(
                  name.characters.first.toUpperCase(),
                  textScaler: TextScaler.noScaling, // inside a fixed circle; the tooltip and label carry the meaning
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(color: Colors.white, fontWeight: FontWeight.w800),
                ),
        ),
      ),
    );
  }
}

/// The target's name and the readiness ring, on the brand gradient.
class _TargetHero extends StatelessWidget {
  const _TargetHero(this.home);

  final CourseHome home;

  @override
  Widget build(BuildContext context) {
    final value = home.readiness;
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.5;
    final ring = ReadinessRing(value);
    // Built inside the hero, so the words take its white text theme.
    return GradientHero(
      child: Builder(
        builder: (context) {
          final words = _heroWords(context, value);
          return large
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    words,
                    const SizedBox(height: AppSpacing.lg),
                    ring,
                  ],
                )
              : Row(
                  children: [
                    Expanded(child: words),
                    const SizedBox(width: AppSpacing.lg),
                    ring,
                  ],
                );
        },
      ),
    );
  }

  Widget _heroWords(BuildContext context, int? value) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final language = Localizations.localeOf(context).languageCode;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.homeYourTarget,
          style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700, letterSpacing: 0.6),
        ),
        const SizedBox(height: AppSpacing.xs),
        Semantics(header: true, child: Text(home.course.course.title.of(language), style: theme.textTheme.titleLarge)),
        const SizedBox(height: AppSpacing.sm),
        ExcludeSemantics(
          // The ring's own label says it in full.
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.homeReadinessLabel, style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
              Text(value == null ? l10n.homeReadinessEmpty : l10n.homeReadinessOutOf, style: theme.textTheme.bodySmall),
            ],
          ),
        ),
        // F092: where the estimate comes from, once there is one (Progress shows its inputs).
        if (value != null)
          TextButton.icon(
            key: const Key('home-see-why'),
            style: TextButton.styleFrom(foregroundColor: Colors.white, padding: EdgeInsets.zero),
            onPressed: () => context.go(Routes.progress),
            icon: const Icon(Icons.arrow_forward_rounded, size: 18),
            iconAlignment: IconAlignment.end,
            label: Text(l10n.homeSeeWhy),
          ),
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

/// A mock re-graded after its paper's answer key was corrected (F052): the old and new mark, the result, and Dismiss.
class _CorrectionNotices extends ConsumerWidget {
  const _CorrectionNotices(this.course);

  final CourseDetail course;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notices = ref.watch(correctionNoticesProvider(course.course.id)).value ?? const [];
    if (notices.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    final language = Localizations.localeOf(context).languageCode;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final notice in notices)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Notice(
                  message: switch (course.sets.where((s) => s.noteCode == notice.noteCode).firstOrNull) {
                    final set? => l10n.homeCorrectionNotice(
                      paperName(context, set),
                      markText(notice.oldMark, language),
                      markText(notice.newMark, language),
                    ),
                    null => l10n.homeCorrectionNoticeUnnamed(
                      markText(notice.oldMark, language),
                      markText(notice.newMark, language),
                    ),
                  },
                ),
                Wrap(
                  spacing: AppSpacing.sm,
                  children: [
                    TextButton(
                      onPressed: () => context.push(Routes.result(notice.attemptId)),
                      child: Text(l10n.homeSeeResult),
                    ),
                    TextButton(
                      onPressed: () async {
                        try {
                          await ref.read(examStoreProvider).dismissCorrectionNotice(notice.attemptId);
                        } on Object {
                          return; // the store can't be written: the notice stays
                        }
                        ref.read(correctionNoticeRevisionProvider.notifier).bump();
                      },
                      child: Text(l10n.homeCorrectionDismiss),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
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
    final brand = BrandColors.of(context);
    final running = widget.next is ContinueExam;
    final first = switch (widget.next) {
      NextPaper(:final first) => first,
      _ => false,
    };
    final answers = theme.extension<AnswerColors>() ?? AnswerColors.light;
    final (IconData icon, Color tint) = running
        ? (Icons.timer_rounded, answers.held)
        : (first ? Icons.rocket_launch_rounded : Icons.description_rounded, theme.colorScheme.primary);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeSemantics(
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: Color.alphaBlend(tint.withValues(alpha: 0.12), brand.card),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: Icon(icon, color: tint),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                    ),
                    for (final line in lines) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text(line, style: theme.textTheme.bodyMedium?.copyWith(color: brand.muted)),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (action != null) ...[
            const SizedBox(height: AppSpacing.lg),
            PillButton(label: action, onPressed: onPressed),
          ],
        ],
      ),
    );
  }
}

/// The shortcuts: four across, fewer when large text needs the room (each tile is one tap target).
class _Tiles extends StatelessWidget {
  const _Tiles(this.tiles);

  final List<_Tile> tiles;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(1);
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = AppSpacing.sm;
        final columns = (constraints.maxWidth / (76 * scale)).floor().clamp(2, tiles.length);
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          key: const Key('home-shortcuts'),
          spacing: gap,
          runSpacing: AppSpacing.md,
          children: [for (final tile in tiles) SizedBox(width: width, child: tile)],
        );
      },
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.icon, required this.label, required this.colors, required this.onTap});

  final IconData icon;
  final String label;
  final List<Color> colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSizes.minTapTarget),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          child: Column(
            children: [
              ExcludeSemantics(
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors),
                  ),
                  child: Icon(icon, color: Colors.white, size: 26),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                label,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// F092: the streak, the answers given and the mocks taken, each a number the phone already has (shown once there is
/// something to count), as many side by side as fit whole. The streak tile is left out only if the streak provider
/// fails (it reads an unreadable store as no streak, so in practice it shows 0 then).
class _StatTiles extends ConsumerWidget {
  const _StatTiles(this.activity);

  final CourseActivity activity;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final language = Localizations.localeOf(context).languageCode;
    final streak = ref.watch(streakProvider).value;
    final answers = Theme.of(context).extension<AnswerColors>() ?? AnswerColors.light;
    final tiles = [
      if (streak != null)
        StatTile(
          key: const Key('home-stat-streak'),
          icon: Icons.local_fire_department_rounded,
          iconColor: answers.held,
          value: localDigits('${streak.days}', language),
          label: l10n.homeStatStreak,
        ),
      StatTile(
        key: const Key('home-stat-answered'),
        icon: Icons.task_alt_rounded,
        value: NumberFormat.decimalPattern(language).format(activity.answered), // 1,284, Bangla digits in Bangla
        label: l10n.homeStatAnswered,
        onTap: () => context.go(Routes.progress),
      ),
      StatTile(
        key: const Key('home-stat-mocks'),
        icon: Icons.description_rounded,
        value: NumberFormat.decimalPattern(language).format(activity.mocksSubmittedAt.length),
        label: l10n.homeStatMocks,
        onTap: () => context.go(Routes.progress),
      ),
    ];
    // As many side by side as show every word whole (StatTile shrinks words only as a last resort): three on a wide
    // screen, two or one on a 360 dp phone with large text or the longer Bangla labels.
    final needed = [for (final t in tiles) StatTile.widthFor(context, t.value, t.label)]
        .reduce((a, b) => a > b ? a : b);
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = AppSpacing.sm;
        final columns = ((constraints.maxWidth + gap) / (needed + gap)).floor().clamp(1, tiles.length);
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [for (final tile in tiles) SizedBox(width: width, child: tile)],
        );
      },
    );
  }
}

/// F092, Q-48: today's three things (an answer, a mock, a drill), ticked from what is stored; Start opens the first
/// one still to do. The page waits for the streak's first read (see [CourseHomeScreen]), which says whether there was
/// an answer today; a streak that can't be read is no streak (F059), so the answer reads "not yet".
class _MissionCard extends ConsumerWidget {
  const _MissionCard(this.home, this.clock);

  final CourseHome home;
  final DateTime Function() clock;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final mission = TodayMission.of(
      home.activity,
      answeredToday: ref.watch(streakProvider).value?.studiedToday ?? false,
      now: clock(),
    );
    final items = [
      (l10n.homeMissionAnswer, mission.answered),
      (l10n.homeMissionMock, mission.mock),
      (l10n.homeMissionDrill, mission.drill),
    ];
    final VoidCallback? start = switch (mission) {
      TodayMission(complete: true) => null,
      TodayMission(answered: false) || TodayMission(mock: true) => () => context.go(Routes.practice),
      _ => switch (home.next) {
        NextPaper(:final set) => () => context.push(Routes.startPaper(set.noteCode)),
        ContinueExam(:final exam) => () => context.push(Routes.exam(exam.attemptId)),
        NoPaper() => null, // not shown then (see _Home)
      },
    };
    return AppCard(
      key: const Key('home-mission'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Semantics(
                header: true,
                child: Text(
                  l10n.homeMissionTitle,
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              Text(
                l10n.homeMissionProgress(mission.done, TodayMission.total),
                style: theme.textTheme.labelLarge?.copyWith(color: brand.muted),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          for (final (label, done) in items)
            Semantics(
              container: true,
              label: done ? l10n.homeMissionItemDone(label) : l10n.homeMissionItemToDo(label),
              excludeSemantics: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                child: Row(
                  children: [
                    AnimatedSwitcher(
                      duration: AppMotion.of(context, AppDurations.short),
                      child: Icon(
                        done ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                        key: ValueKey(done),
                        color: done ? theme.colorScheme.primary : brand.muted,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Text(
                        label,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: done ? brand.muted : null,
                          decoration: done ? TextDecoration.lineThrough : null,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: AppSpacing.md),
          if (start == null)
            Text(l10n.homeMissionAllDone, style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700))
          else
            PillButton(label: l10n.homeMissionStart, onPressed: start),
        ],
      ),
    );
  }
}

/// F092: the weakest subject to practise (once one is named, FR-7.3) and the next admission date in the guide (the
/// target's university first), each one tap away.
class _QuickLinks extends ConsumerWidget {
  const _QuickLinks(this.home);

  final CourseHome home;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final language = Localizations.localeOf(context).languageCode;
    final weakest = weakestSubject(home.activity.subjects);
    final guide = ref.watch(guideProvider).value?.guide;
    final today = GuideDate.of(ref.watch(guideClockProvider)());
    final routine = guide == null ? const <RoutineEntry>[] : admissionRoutine(guide.universities, today);
    final mine = home.course.course.universityCode;
    final next = routine.where((e) => e.university.id == mine).firstOrNull ?? routine.firstOrNull;
    final links = [
      if (weakest != null)
        _LinkCard(
          key: const Key('home-link-weak'),
          icon: Icons.track_changes_rounded,
          title: l10n.homeWeakTitle,
          subtitle: subjectName(ref.watch(subjectNamesProvider).value, weakest.subject, language),
          onTap: () => context.go(Routes.practiceIn(weakest.subject)),
        ),
      _LinkCard(
        key: const Key('home-link-dates'),
        icon: Icons.event_rounded,
        title: l10n.homeDatesTitle,
        subtitle: next == null
            ? l10n.homeDatesNone
            : l10n.homeDatesNext(
                l10n.routineKind(next.kind),
                (next.university.shortName ?? next.university.name).of(language),
                guideDate(next.date, language),
              ),
        onTap: () => context.go(Routes.universities),
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, link) in links.indexed) ...[if (i > 0) const SizedBox(height: AppSpacing.sm), link],
      ],
    );
  }
}

class _LinkCard extends StatelessWidget {
  const _LinkCard({required this.icon, required this.title, required this.subtitle, required this.onTap, super.key});

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    return Semantics(
      button: true,
      child: AppCard(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md),
        child: Row(
          children: [
            ExcludeSemantics(
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Icon(icon, color: theme.colorScheme.onPrimaryContainer),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                  Text(subtitle, style: theme.textTheme.bodyMedium?.copyWith(color: brand.muted)),
                ],
              ),
            ),
            const ExcludeSemantics(child: Icon(Icons.chevron_right_rounded)),
          ],
        ),
      ),
    );
  }
}
