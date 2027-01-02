import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/icons.dart';
import '../../../app/theme/motion.dart';
import '../../../app/theme/sheet.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/analytics/crash_consent_widgets.dart';
import '../../../core/api/course_api.dart';
import '../../../core/auth/session.dart';
import '../../../core/bubbles/bubble_field.dart';
import '../../../core/bubbles/bubble_glyphs.dart';
import '../../../core/db/exam_store.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/subjects/subject_tile.dart';
import '../../../core/widgets/brand_badge.dart';
import '../../../core/widgets/bubble_message.dart';
import '../../../core/widgets/demo_badge.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/sheet_hero.dart';
import '../../../core/widgets/sheet_page.dart';
import '../../../core/widgets/tab_title.dart';
import '../../exam/data/exam_controller.dart';
import '../../exam/data/exam_screens_data.dart' show subjectName, subjectNamesProvider;
import '../../onboarding/data/target_controller.dart';
import '../../papers/data/catalog.dart';
import '../../papers/presentation/paper_text.dart';
import '../../reminders/data/streak_data.dart';
import '../../result/presentation/result_screen.dart' show markText;
import '../../universities/data/guide_repository.dart';
import '../../universities/domain/guide.dart';
import '../../universities/presentation/guide_text.dart';
import '../data/course_home_data.dart';
import '../domain/home.dart';
import 'bank_home.dart';

/// Course home (FR-2.2, FR-7.4) in the Redesign 3.0 look (F109): on the student's sheet the one number that matters now,
/// written in bubbles (the days to the target's exam, how ready the student is, or the minutes left of a running exam)
/// with the one thing to do next; under it today's three, the student's subjects and the next admission dates.
class CourseHomeScreen extends ConsumerWidget {
  const CourseHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(bankTargetProvider) case final code?) return BankHome(code); // no papers of ours: F114
    final l10n = context.l10n;
    final loaded = ref.watch(courseHomeProvider);
    // The streak is part of the page from its first frame (F059): waiting for its first read (a few ms) means nothing
    // jumps after the page shows. A failed read counts as read (the streak then hides itself).
    final streak = ref.watch(streakProvider);
    final streakRead = streak.hasValue || streak.hasError; // a reload keeps the last streak on screen
    final home = loaded is AsyncData && !streakRead ? const AsyncLoading<CourseHome>() : loaded;
    final clock = ref.watch(homeClockProvider);
    return switch (home) {
      AsyncData(:final value) => Scaffold(body: SheetPage(child: _Home(value, clock))),
      AsyncError(:final error) => Scaffold(
        body: TabFrame(title: l10n.homeTitle, trailing: const [HomeAvatar()], child: _Failed(error)),
      ),
      _ => Scaffold(
        body: TabFrame(
          title: l10n.homeTitle,
          trailing: const [HomeAvatar()],
          child: Center(
            child: Semantics(label: l10n.homeLoading, child: const CircularProgressIndicator()),
          ),
        ),
      ),
    };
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
        child: BubbleMessage(
          picture: error is CourseApiUnavailable ? BubblePictures.cloud : BubblePictures.cross,
          announce: true,
          title: switch (error) {
            CourseApiNotFound() => l10n.homeTargetGone,
            CourseApiUnavailable() => l10n.homeLoadFailedOffline,
            _ => l10n.homeLoadFailed,
          },
          action: PillButton(
            label: gone ? l10n.homeChooseTarget : l10n.tryAgain,
            expand: false,
            onPressed: gone ? () => context.push(Routes.target) : () => ref.invalidate(courseHomeProvider),
          ),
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
    const side = EdgeInsets.symmetric(horizontal: 20);
    return ListView(
      padding: const EdgeInsets.only(bottom: AppSpacing.xl),
      children: [
        _Hero(home, clock),
        Padding(
          padding: side.copyWith(top: AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (home.offline) ...[Notice(message: context.l10n.homeOffline), const SizedBox(height: AppSpacing.md)],
              const HandInNoticeCard(),
              _CorrectionNotices(home.course),
              const CrashConsentCard(),
            ],
          ),
        ),
        // A course with no papers has nothing to do today: no mission.
        if (home.next is! NoPaper) Padding(padding: side, child: _Mission(home, clock)),
        _Subjects(home.activity.subjects),
        Padding(padding: side.copyWith(top: 30), child: HomeDates(home.course.course.universityCode)),
      ],
    );
  }
}

/// What the big number on the sheet says.
enum _Figure { days, readiness }

/// The student's sheet: the header, the number in bubbles, what it means, and the one thing to do next.
class _Hero extends ConsumerStatefulWidget {
  const _Hero(this.home, this.clock);

  final CourseHome home;
  final DateTime Function() clock;

  @override
  ConsumerState<_Hero> createState() => _HeroState();
}

class _HeroState extends ConsumerState<_Hero> {
  /// Chosen by a tap on the number; the days first, when the exam's date is known.
  _Figure _figure = _Figure.days;

  /// While an exam runs, the minutes left are read again every few seconds, so they count down and turn into
  /// "time is up" on a Home screen left open.
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _watch();
  }

  @override
  void didUpdateWidget(_Hero old) {
    super.didUpdateWidget(old);
    _watch();
  }

  void _watch() {
    final running = widget.home.next is ContinueExam;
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

  void _turn() => setState(() => _figure = _figure == _Figure.days ? _Figure.readiness : _Figure.days);

  /// The exam date of the target's own unit, when the guide has one that hasn't passed.
  GuideDate? _examDate() {
    final course = widget.home.course.course;
    return unitExam(
      ref.watch(guideProvider).value?.guide.universities ?? const <University>[],
      course.universityCode,
      course.unitCode,
      GuideDate.of(ref.watch(guideClockProvider)()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final home = widget.home;
    final language = Localizations.localeOf(context).languageCode;
    final course = home.course.course;
    final target = l10n.homeUnitShort(course.universityCode, course.unitCode);
    final exam = _examDate();
    final days = exam?.daysFrom(GuideDate.of(ref.watch(guideClockProvider)()));
    final ready = home.readiness;
    String number(int n) => localDigits('$n', language);

    final (List<String> figure, String spoken, String title, String sub, (int, int)? pen) = switch (home.next) {
      final ContinueExam step => switch (step.minutesLeft(widget.clock())) {
        0 => (writeBubbles(number(0), width: 20), l10n.homeTimeUp, l10n.homeMinutesTitle(0), l10n.homeTimeUp, null),
        final m => (
          writeBubbles(number(m), width: 20),
          l10n.homeMinutesLeft(m),
          l10n.homeMinutesTitle(m),
          switch (step.set) {
            final set? => l10n.homeRunningPaper(paperName(context, set)),
            null => l10n.homeRunning,
          },
          null,
        ),
      },
      NextPaper(first: true) => (
        placeBubbles(const ['#'], 20, 12),
        l10n.homeReadinessSemanticsNone,
        l10n.homeFirstBubble,
        l10n.homeFirstStepBody,
        (9, 5),
      ),
      _ when days != null && (_figure == _Figure.days || ready == null) => (
        writeBubbles(number(days), width: 20),
        l10n.homeDaysSemantics(days),
        days == 0 ? l10n.homeExamToday : l10n.homeDaysToExam(days),
        l10n.homeExamWhen(target, guideDate(exam!, language)),
        null,
      ),
      _ when ready != null => (
        writeBubbles(number(ready), width: 20),
        l10n.homeReadinessSemantics(ready),
        l10n.homeReadyTitle,
        l10n.homeReadyFrom,
        null,
      ),
      _ => (
        writeBubbles('?', width: 20),
        l10n.homeReadinessSemanticsNone,
        l10n.homeReadinessLabel,
        l10n.homeReadinessEmpty,
        null,
      ),
    };
    final both = home.next is! ContinueExam && days != null && ready != null;
    final showsReadiness =
        home.next is NextPaper && !both && ready != null && days == null || _figure == _Figure.readiness;
    final field = BubbleField(figure, margin: 1, marks: true, animate: true, pen: pen, semanticLabel: spoken);
    return SheetHero(
      padding: EdgeInsets.zero,
      borderRadius: BorderRadius.zero,
      child: Builder(
        builder: (context) {
          final text = Theme.of(context).textTheme;
          return SafeArea(
            bottom: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                HomeHeader(target: target, targetName: course.title.of(language)),
                if (both)
                  Semantics(
                    container: true, // one button that says the number, not pooled with the words under it
                    button: true,
                    label: spoken,
                    hint: _figure == _Figure.days ? l10n.homeShowReadiness : l10n.homeShowDays,
                    onTap: _turn,
                    excludeSemantics: true,
                    child: GestureDetector(
                      key: const Key('home-figure'),
                      behavior: HitTestBehavior.opaque,
                      onTap: _turn,
                      child: field,
                    ),
                  )
                else
                  field,
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, AppSpacing.sm, 20, 22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Semantics(header: true, child: Text(title, style: text.displaySmall)),
                      const SizedBox(height: 3),
                      Text(sub, style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w500)),
                      if (showsReadiness)
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: TextButton.icon(
                            key: const Key('home-see-why'),
                            style: TextButton.styleFrom(
                              foregroundColor: DefaultTextStyle.of(context).style.color,
                              padding: EdgeInsets.zero,
                            ),
                            onPressed: () => context.go(Routes.progress),
                            icon: const Icon(AppIcons.arrowForward, size: 18),
                            iconAlignment: IconAlignment.end,
                            label: Text(l10n.homeSeeWhy),
                          ),
                        ),
                      _NextStep(home.next),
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

/// The logo, the target (a tap changes it), the streak and the avatar.
class HomeHeader extends ConsumerWidget {
  const HomeHeader({required this.target, required this.targetName, super.key});

  /// The target in short ("DU Unit A"), and in full for TalkBack.
  final String target;
  final String targetName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final language = Localizations.localeOf(context).languageCode;
    final streak = ref.watch(streakProvider).value;
    final guest = ref.watch(sessionProvider).value is GuestSession;
    final ink = SheetColors.read(context).onHero;
    // At large text the target has a line of its own, else its words break beside the badge and the streak.
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.35;
    final change = Semantics(
      container: true,
      button: true,
      label: l10n.homeChangeTarget(targetName),
      onTap: () => context.push(Routes.target),
      excludeSemantics: true,
      child: InkWell(
        key: const Key('home-target'),
        borderRadius: BorderRadius.circular(AppRadius.pill),
        onTap: () => context.push(Routes.target),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSizes.minTapTarget),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(child: Text(target, style: text.titleMedium)),
                const SizedBox(width: AppSpacing.xs),
                const Icon(AppIcons.chevronDown, size: 18),
              ],
            ),
          ),
        ),
      ),
    );
    final row = Row(
      children: [
        const BrandBadge(size: 38, round: true),
        const SizedBox(width: AppSpacing.xs),
        if (large)
          const Spacer()
        else
          Expanded(
            child: Align(alignment: AlignmentDirectional.centerStart, child: change),
          ),
        if (guest)
          const Padding(
            padding: EdgeInsets.only(right: AppSpacing.sm),
            child: DemoBadge(),
          ),
        if (streak != null && streak.days > 0)
          Semantics(
            container: true,
            button: true,
            label: l10n.streakDays(streak.days),
            onTap: () => context.go(Routes.progress),
            excludeSemantics: true,
            child: Material(
              key: const Key('home-streak'),
              color: Colors.white.withValues(alpha: Theme.of(context).brightness == Brightness.dark ? 0.1 : 0.45),
              shape: const StadiumBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => context.go(Routes.progress),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: AppSizes.minTapTarget),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(AppIcons.streak, size: 18, color: ink),
                        const SizedBox(width: AppSpacing.xs),
                        Text(localDigits('${streak.days}', language), style: text.titleMedium),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        const HomeAvatar(),
      ],
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.xs, AppSpacing.sm, AppSpacing.xs),
      child: large ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [row, change]) : row,
    );
  }
}

/// The student's avatar, which opens Profile (F099): their first letter when Campus365 gave a name, else a person.
class HomeAvatar extends ConsumerWidget {
  const HomeAvatar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider).value;
    final name = session is SignedIn ? session.user?.username.trim() ?? '' : '';
    final dark = Theme.of(context).brightness == Brightness.dark;
    final sheet = SheetColors.read(context);
    final (ground, letter) = dark ? (sheet.heroDot, SheetPalette.onSheet) : (SheetPalette.onSheet, sheet.hero);
    return IconButton(
      tooltip: context.l10n.profileTitle,
      onPressed: () => context.push(Routes.profile),
      // TalkBack says "Profile" (the tooltip); the letter would only be noise.
      icon: ExcludeSemantics(
        child: Container(
          width: 42,
          height: 42,
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, color: ground),
          child: name.isEmpty
              ? Icon(AppIcons.person, color: letter, size: 22)
              : Text(
                  name.characters.first.toUpperCase(),
                  textScaler: TextScaler.noScaling, // inside a fixed circle; the tooltip carries the meaning
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(color: letter, height: 1),
                ),
        ),
      ),
    );
  }
}

/// An exam handed in without the student pressing Submit (its timer ran out while they were away or the app was
/// closed, or its paper couldn't be read again on reopen): said once, until its result is opened.
class HandInNoticeCard extends ConsumerWidget {
  const HandInNoticeCard({super.key});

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

/// The one button on the sheet: back to the running exam, or the paper to take next with its size.
class _NextStep extends StatelessWidget {
  const _NextStep(this.next);

  final NextStep next;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final (String? facts, String label, VoidCallback onPressed)? step = switch (next) {
      ContinueExam(:final exam) => (null, l10n.homeOpenExam, () => context.push(Routes.exam(exam.attemptId))),
      NextPaper(:final set, :final first) => (
        first
            ? '${paperName(context, set)} · ${l10n.homePaperFacts(set.questionCount, set.durationMin)}'
            : l10n.homePaperFacts(set.questionCount, set.durationMin),
        first ? l10n.homeFirstStepTitle : l10n.homeTodaysPaper(paperYear(context, set)),
        () => context.push(Routes.startPaper(set.noteCode)),
      ),
      NoPaper() => null,
    };
    final text = Theme.of(context).textTheme;
    if (step == null) {
      return Padding(
        padding: const EdgeInsets.only(top: AppSpacing.md),
        child: Text(l10n.homeNoPapers, style: text.bodyLarge),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (step.$1 case final facts?) ...[const SizedBox(height: AppSpacing.xs), Text(facts, style: text.bodyMedium)],
        const SizedBox(height: 18),
        PillButton(key: const Key('home-next'), tone: PillTone.ink, label: step.$2, onPressed: step.$3),
      ],
    );
  }
}

/// F092, Q-48: today's three things (an answer, a mock, a drill) as three bubbles, filled from what is stored on the
/// phone, never from a goal number. Each opens where it is done. The page waits for the streak's first read, which says
/// whether there was an answer today; a streak that can't be read is no streak (F059): "not yet".
class _Mission extends ConsumerWidget {
  const _Mission(this.home, this.clock);

  final CourseHome home;
  final DateTime Function() clock;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final sheet = SheetColors.read(context);
    final mission = TodayMission.of(
      home.activity,
      answeredToday: ref.watch(streakProvider).value?.studiedToday ?? false,
      now: clock(),
    );
    void mock() => switch (home.next) {
      NextPaper(:final set) => context.push(Routes.startPaper(set.noteCode)),
      ContinueExam(:final exam) => context.push(Routes.exam(exam.attemptId)),
      NoPaper() => null, // not shown then (see _Home)
    };
    final items = [
      (AppIcons.help, l10n.homeMissionAnswer, mission.answered, () => context.go(Routes.practice)),
      (AppIcons.timer, l10n.homeMissionMock, mission.mock, mock),
      (AppIcons.target, l10n.homeMissionDrill, mission.drill, () => context.go(Routes.practice)),
    ];
    // Side by side while the words fit; one under the other with large text.
    final stacked = MediaQuery.textScalerOf(context).scale(1) > 1.35;
    Widget item((IconData, String, bool, VoidCallback) item) {
      final (icon, label, done, onTap) = item;
      final bubble = AnimatedContainer(
        duration: AppMotion.of(context, AppDurations.short),
        width: 64,
        height: 64,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: done ? sheet.pen : sheet.pen.withValues(alpha: 0),
          border: Border.all(color: done ? sheet.pen : sheet.control, width: 1.9),
        ),
        child: Icon(done ? AppIcons.check : icon, size: 28, color: done ? sheet.onPen : brand.ink),
      );
      final words = Text(
        label,
        textAlign: stacked ? TextAlign.start : TextAlign.center,
        style: theme.textTheme.labelLarge,
      );
      return Semantics(
        container: true,
        button: true,
        label: done ? l10n.homeMissionItemDone(label) : l10n.homeMissionItemToDo(label),
        onTap: onTap,
        excludeSemantics: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.card),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
            child: stacked
                ? Row(
                    children: [
                      bubble,
                      const SizedBox(width: AppSpacing.md),
                      Expanded(child: words),
                    ],
                  )
                : Column(
                    children: [
                      bubble,
                      const SizedBox(height: AppSpacing.sm),
                      words,
                    ],
                  ),
          ),
        ),
      );
    }

    return Column(
      key: const Key('home-mission'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            Semantics(header: true, child: Text(l10n.homeMissionTitle, style: theme.textTheme.titleLarge)),
            Text(
              l10n.homeMissionProgress(mission.done, TodayMission.total),
              style: theme.textTheme.labelLarge?.copyWith(color: brand.muted),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        if (stacked)
          for (final i in items) item(i)
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [for (final i in items) Expanded(child: item(i))],
          ),
        if (mission.complete) ...[
          const SizedBox(height: AppSpacing.md),
          Text(l10n.homeMissionAllDone, style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
        ],
      ],
    );
  }
}

/// The subjects the student has answered in, the weakest first: each opens Practice on it. Nothing before an answer.
class _Subjects extends ConsumerWidget {
  const _Subjects(this.tallies);

  final List<SubjectTally> tallies;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final answered = [
      for (final t in tallies)
        if (t.percent case final percent?) (tally: t, percent: percent),
    ]..sort((a, b) => a.percent < b.percent ? -1 : (b.percent < a.percent ? 1 : 0));
    if (answered.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final language = Localizations.localeOf(context).languageCode;
    final names = ref.watch(subjectNamesProvider).value;
    final width = 154 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.8);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 30, 20, AppSpacing.md),
          child: Semantics(header: true, child: Text(l10n.homeSubjects, style: text.titleLarge)),
        ),
        SingleChildScrollView(
          key: const Key('home-subjects'),
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, s) in answered.indexed) ...[
                  if (i > 0) const SizedBox(width: AppSpacing.md),
                  SizedBox(
                    width: width,
                    child: SubjectTile(
                      key: Key('home-subject-${s.tally.subject}'),
                      subject: s.tally.subject,
                      name: subjectName(names, s.tally.subject, language),
                      line: l10n.homeSubjectRight(localDigits(s.tally.wholePercent!.format(0), language)),
                      onTap: () => context.go(Routes.practiceIn(s.tally.subject)),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The next admission dates in the guide, the target's university first.
class HomeDates extends ConsumerWidget {
  const HomeDates(this.universityCode, {super.key});

  final String universityCode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final language = Localizations.localeOf(context).languageCode;
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final guide = ref.watch(guideProvider).value?.guide;
    final today = GuideDate.of(ref.watch(guideClockProvider)());
    final routine = guide == null ? const <RoutineEntry>[] : admissionRoutine(guide.universities, today);
    // One line for a university's day, however many of its units share it.
    final next = [
      for (final day in routineDays([
        ...routine.where((e) => e.university.id == universityCode),
        ...routine.where((e) => e.university.id != universityCode),
      ]).take(2))
        (day.first, shared: day.map((e) => e.university.id).toSet().length > 1),
    ];
    return Column(
      key: const Key('home-link-dates'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(l10n.homeDatesTitle, style: theme.textTheme.titleLarge)),
        const SizedBox(height: AppSpacing.xs),
        for (final (entry, :shared) in next)
          MergeSemantics(
            child: InkWell(
              onTap: () => context.push(Routes.university(entry.university.id)),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                child: Row(
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 58),
                      child: Column(
                        children: [
                          Text(guideDay(entry.date, language), style: theme.textTheme.headlineMedium),
                          Text(guideMonth(entry.date, language), style: theme.textTheme.bodySmall),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${l10n.routineKind(entry.kind)}: '
                            '${shared ? l10n.uniTestGst : (entry.university.shortName ?? entry.university.name).of(language)}',
                            style: theme.textTheme.titleMedium,
                          ),
                          Text(
                            '${guideDate(entry.date, language)} · ${l10n.homeInDays(entry.date.daysFrom(today))}',
                            style: theme.textTheme.bodyMedium?.copyWith(color: brand.muted),
                          ),
                        ],
                      ),
                    ),
                    ExcludeSemantics(child: Icon(AppIcons.chevronRight, color: brand.muted)),
                  ],
                ),
              ),
            ),
          ),
        if (next.isEmpty) Text(l10n.homeDatesNone, style: theme.textTheme.bodyLarge?.copyWith(color: brand.muted)),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            key: const Key('home-all-dates'),
            style: TextButton.styleFrom(padding: EdgeInsets.zero),
            onPressed: () => context.go(Routes.universities),
            child: Text(l10n.homeAllDates),
          ),
        ),
      ],
    );
  }
}
