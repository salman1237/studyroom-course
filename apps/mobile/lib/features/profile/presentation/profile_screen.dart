import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/icons.dart';
import '../../../app/theme/sheet.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/auth/session.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/brand_badge.dart';
import '../../../core/widgets/nav_row.dart';
import '../../../core/widgets/page_top.dart';
import '../../../core/widgets/round_icon_button.dart';
import '../../../core/widgets/sheet_hero.dart';
import '../../auth/presentation/sign_out_button.dart';
import '../../bank/presentation/bank_target_screens.dart';
import '../../onboarding/data/target_controller.dart';
import '../../course_home/data/course_home_data.dart';
import '../../downloads/data/downloads_data.dart';
import '../../downloads/presentation/downloads_screen.dart' show sizeText;
import '../../leaderboard/data/leaderboard_data.dart';
import '../../reminders/data/streak_data.dart';
import '../../universities/data/guide_repository.dart';
import '../../universities/domain/guide.dart';
import '../../universities/presentation/guide_text.dart';
import '../data/profile_data.dart';

/// Profile (Redesign 3.0, F109), opened from Course home's avatar: the student's admit card (their Campus365 username,
/// target, exam date and three numbers), then the ways on: change target, downloads, whether every mock has reached
/// the account, the leaderboard, about, sign out (or leave the demo). Settings is the gear at the top. Every number is
/// one the app already has: nothing is made up or estimated.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    const line = Divider(height: 1);
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            PageTop(
              title: l10n.profileTitle,
              onBack: () => context.canPop() ? context.pop() : context.go(Routes.home),
              trailing: [
                RoundIconButton(
                  icon: AppIcons.settings,
                  tooltip: l10n.settingsTitle,
                  ground: Colors.transparent,
                  onPressed: () => context.push(Routes.settings),
                ),
              ],
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(20, AppSpacing.xs, 20, MediaQuery.paddingOf(context).bottom + 24),
                children: [
                  const _AdmitCard(),
                  const SizedBox(height: 14),
                  NavRow(
                    icon: AppIcons.target,
                    title: l10n.settingsTargetChange,
                    onTap: () => context.push(Routes.target),
                  ),
                  line,
                  const _DownloadsRow(),
                  line,
                  const _Sync(),
                  line,
                  const _LeaderboardRow(),
                  NavRow(icon: AppIcons.info, title: l10n.settingsAbout, onTap: () => context.push(Routes.about)),
                  line,
                  const SignOutButton(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The student as an exam admit card on their sheet, with the scanner's marks at its edge: the username's first letter,
/// the username, the target and its exam date, and the mocks, answers and day streak, each once the phone has it. In
/// the demo: "Demo", not signed in. Signed in offline at launch Campus365 gave no name: "Campus365 account".
class _AdmitCard extends ConsumerWidget {
  const _AdmitCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final language = Localizations.localeOf(context).languageCode;
    final session = ref.watch(sessionProvider).value;
    final guest = session is GuestSession;
    final username = session is SignedIn ? session.user?.username.trim() ?? '' : '';
    final name = guest ? l10n.profileDemoName : (username.isEmpty ? l10n.profileAccount : username);
    final account = guest ? l10n.profileDemoAccount : null;
    final bank = ref.watch(bankTargetProvider); // F114: no course, so no mocks to count
    final home = bank == null ? ref.watch(courseHomeProvider).value : null;
    final course = home?.course.course;
    final exam = course == null
        ? null
        : unitExam(
            ref.watch(guideProvider).value?.guide.universities ?? const [],
            course.universityCode,
            course.unitCode,
            GuideDate.of(ref.watch(guideClockProvider)()),
          );
    final streak = ref.watch(streakProvider).value;
    final number = NumberFormat.decimalPattern(language);
    final numbers = [
      if (home != null) ...[
        ('mocks', home.activity.mocksSubmittedAt.length, l10n.profileStatMocks),
        ('answers', home.activity.answered, l10n.profileStatAnswers),
      ],
      if (streak != null) ('streak', streak.days, l10n.profileStatStreak),
    ];
    final large = MediaQuery.textScalerOf(context).scale(1) >= 1.6;
    return SheetHero(
      key: const Key('profile-card'),
      borderRadius: BorderRadius.circular(30),
      padding: EdgeInsets.zero,
      child: Builder(
        builder: (context) {
          final text = Theme.of(context).textTheme;
          final body = text.bodyLarge?.copyWith(fontWeight: FontWeight.w500, height: 1.35);
          final words = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(container: true, header: true, child: Text(name, style: text.headlineMedium)),
              if (account != null) Text(account, style: body),
              if (course != null) Text(course.title.of(language), style: body),
              if (bank != null) Text(bankName(ref, bank, language), style: body),
              if (exam != null) Text(l10n.profileExamOn(guideDate(exam, language)), style: body),
            ],
          );
          return CustomPaint(
            painter: _EdgeMarks(SheetColors.read(context).heroDot),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(26, 18, 18, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(l10n.profileAdmitCard, style: text.titleMedium)),
                      const ExcludeSemantics(child: BrandBadge(size: 34, round: true)),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  if (large)
                    words // at a large text size the words need the whole width; the letter only repeats the name
                  else
                    Row(
                      children: [
                        ExcludeSemantics(child: _Photo(guest || username.isEmpty ? null : username)),
                        const SizedBox(width: AppSpacing.lg),
                        Expanded(child: words),
                      ],
                    ),
                  if (numbers.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final (key, value, label) in numbers)
                          Expanded(
                            child: Semantics(
                              key: Key('profile-stat-$key'),
                              container: true,
                              label: '${number.format(value)}, $label',
                              excludeSemantics: true,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: AlignmentDirectional.centerStart,
                                    child: Text(number.format(value), style: text.headlineMedium),
                                  ),
                                  Text(label, style: text.bodySmall?.copyWith(fontWeight: FontWeight.w500)),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// The scanner's marks down the card's left edge.
class _EdgeMarks extends CustomPainter {
  const _EdgeMarks(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (var y = 18.0; y + 8 < size.height - 12; y += 18) {
      canvas.drawRect(Rect.fromLTWH(0, y, 9, 8), paint);
    }
  }

  @override
  bool shouldRepaint(_EdgeMarks old) => old.color != color;
}

/// Where an admit card has the photo: the username's first letter (a person when there is none), in the pen's ink.
class _Photo extends StatelessWidget {
  const _Photo(this.username);

  final String? username;

  @override
  Widget build(BuildContext context) {
    final sheet = SheetColors.read(context);
    return Container(
      width: 84,
      height: 96,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: sheet.pen, borderRadius: BorderRadius.circular(20)),
      child: switch (username) {
        final name? => Text(
          name.characters.first.toUpperCase(),
          textScaler: TextScaler.noScaling, // inside a fixed frame; the name beside it carries the meaning
          style: Theme.of(context).textTheme.displaySmall?.copyWith(fontSize: 40, height: 1.2, color: sheet.onPen),
        ),
        null => Icon(AppIcons.person, size: 40, color: sheet.onPen),
      },
    );
  }
}

/// The Study Room leaderboard (FR-8.1, signed in only), with this week's place once Campus365 gives one.
class _LeaderboardRow extends ConsumerWidget {
  const _LeaderboardRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(sessionProvider).value is! SignedIn) return const SizedBox.shrink();
    final l10n = context.l10n;
    final rank = ref.watch(leaderboardProvider(LeaderboardTimeframe.weekly)).value?.currentUser?.rank;
    return Column(
      children: [
        NavRow(
          key: const Key('profile-leaderboard'),
          icon: AppIcons.trophy,
          title: l10n.leaderboardTitle,
          subtitle: rank == null ? null : l10n.profileRankThisWeek(rank),
          onTap: () => context.push(Routes.leaderboard),
        ),
        const Divider(height: 1),
      ],
    );
  }
}

/// "Sync and backup": every mock saved to the account, or how many wait to be sent (they go once online). Words, not
/// a button: sending happens by itself.
class _Sync extends ConsumerWidget {
  const _Sync();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final answers = Theme.of(context).extension<AnswerColors>() ?? AnswerColors.light;
    if (ref.watch(sessionProvider).value is! SignedIn) {
      return NavRow(icon: AppIcons.phone, title: l10n.profileSync, subtitle: l10n.profileSyncDemo);
    }
    final unsent = ref.watch(unsentProvider);
    final (icon, color, line) = switch (unsent) {
      AsyncData(value: (mocks: 0, practice: false)) => (AppIcons.cloudDone, answers.correct, l10n.profileSynced),
      AsyncData(value: (:final mocks, :final practice)) => (
        AppIcons.cloudUpload,
        answers.held,
        [if (mocks > 0) l10n.profileUnsent(mocks), if (practice) l10n.profileUnsentPractice].join(' '),
      ),
      AsyncError() => (AppIcons.cloudOff, answers.blank, l10n.profileSyncUnknown),
      _ => (AppIcons.cloud, null, null),
    };
    return NavRow(
      key: const Key('profile-sync'),
      icon: icon,
      iconColor: color,
      tint: color == answers.correct
          ? answers.correctSoft
          : color == answers.held
          ? answers.heldSoft
          : null,
      title: l10n.profileSync,
      subtitle: line,
    );
  }
}

/// Downloads, with how many papers and how much storage they take once read.
class _DownloadsRow extends ConsumerWidget {
  const _DownloadsRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final downloads = ref.watch(downloadsProvider).value;
    return NavRow(
      icon: AppIcons.downloaded,
      title: l10n.settingsDownloads,
      subtitle: downloads == null
          ? null
          : l10n.downloadsSummary(downloads.length, sizeText(context, downloads.fold(0, (s, d) => s + d.bytes))),
      onTap: () => context.push(Routes.downloads),
    );
  }
}
