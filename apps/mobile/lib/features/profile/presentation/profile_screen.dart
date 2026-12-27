import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/auth/session.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/gradient_hero.dart';
import '../../../core/widgets/nav_row.dart';
import '../../../core/widgets/rise.dart';
import '../../../core/widgets/stat_tile.dart';
import '../../auth/presentation/sign_out_button.dart';
import '../../course_home/data/course_home_data.dart';
import '../../downloads/data/downloads_data.dart';
import '../../downloads/presentation/downloads_screen.dart' show sizeText;
import '../../leaderboard/data/leaderboard_data.dart';
import '../../reminders/data/streak_data.dart';
import '../data/profile_data.dart';

/// Profile (Redesign 2.0, F099), opened from Course home's avatar: the student's Campus365 username and target on
/// the brand card; the mocks taken, the weekly Study Room rank and the day streak, each only once the phone has it;
/// whether every mock has reached the account; Downloads, Change target and About; sign out (or leave the demo).
/// Settings is the gear in the bar. Every number is one the app already has: nothing is made up or estimated.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppTopBar(
        title: null,
        actions: [
          IconButton(
            tooltip: l10n.settingsTitle,
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push(Routes.settings),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.xl),
          children: [
            // the title in the body: beside the Demo badge at text scale 2.0 an app bar title is cut to a few letters
            Semantics(
              header: true,
              child: Text(
                l10n.profileTitle,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            const Rise(child: _Card()),
            const SizedBox(height: AppSpacing.md),
            const Rise(delay: Rise.stagger, child: _Stats()),
            const SizedBox(height: AppSpacing.lg),
            Rise(
              delay: Rise.stagger * 2,
              child: AppCard(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                child: Column(
                  children: [
                    const _Sync(),
                    const Divider(height: 1),
                    const _DownloadsRow(),
                    const Divider(height: 1),
                    NavRow(
                      icon: Icons.swap_horiz_rounded,
                      title: l10n.settingsTargetChange,
                      onTap: () => context.push(Routes.target),
                    ),
                    const Divider(height: 1),
                    NavRow(
                      icon: Icons.info_outline_rounded,
                      title: l10n.profileAbout,
                      onTap: () => context.push(Routes.about),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            const SignOutButton.pill(),
          ],
        ),
      ),
    );
  }
}

/// The username's first letter in a white disc, the username, what account it is and the target, on the gradient.
/// In the demo: "Demo", not signed in. Signed in offline at launch Campus365 gave no name: "Campus365 account".
class _Card extends ConsumerWidget {
  const _Card();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final session = ref.watch(sessionProvider).value;
    final guest = session is GuestSession;
    final username = session is SignedIn ? session.user?.username.trim() ?? '' : '';
    final name = guest ? l10n.profileDemoName : (username.isEmpty ? l10n.profileAccount : username);
    final account = guest ? l10n.profileDemoAccount : (username.isEmpty ? null : l10n.profileAccount);
    final course = ref
        .watch(courseHomeProvider)
        .value
        ?.course
        .course
        .title
        .of(Localizations.localeOf(context).languageCode);
    final large = MediaQuery.textScalerOf(context).scale(1) >= 1.6;
    // white on the gradient (every stop keeps 4.5:1): these styles come from the page's theme, not the hero's
    final onHero = theme.textTheme.apply(bodyColor: Colors.white, displayColor: Colors.white);
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          container: true,
          header: true,
          child: Text(name, style: onHero.titleLarge!.copyWith(fontWeight: FontWeight.w800)),
        ),
        if (account != null) ...[const SizedBox(height: 2), Text(account, style: onHero.bodyMedium)],
        if (course != null) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(l10n.profileTarget(course), style: onHero.bodyMedium!.copyWith(fontWeight: FontWeight.w700)),
        ],
      ],
    );
    return GradientHero(
      key: const Key('profile-card'),
      child: large
          ? words // at a large text size the words need the whole width; the letter only repeats the name
          : Row(
              children: [
                ExcludeSemantics(child: _Initial(guest || username.isEmpty ? null : username)),
                const SizedBox(width: AppSpacing.lg),
                Expanded(child: words),
              ],
            ),
    );
  }
}

/// The username's first letter (a person when there is none) in a white disc, the brand's indigo on it.
class _Initial extends StatelessWidget {
  const _Initial(this.username);

  final String? username;

  @override
  Widget build(BuildContext context) => Container(
    width: 64,
    height: 64,
    alignment: Alignment.center,
    decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
    child: switch (username) {
      final name? => Text(
        name.characters.first.toUpperCase(),
        textScaler: TextScaler.noScaling, // inside a fixed disc; the name beside it carries the meaning
        style: Theme.of(context).textTheme.headlineSmall!
            .copyWith(color: AppPalette.indigo, fontWeight: FontWeight.w800),
      ),
      null => const Icon(Icons.person_rounded, size: 34, color: AppPalette.indigo),
    },
  );
}

/// The mocks taken in this course (as on Course home), the weekly Study Room rank (signed in and ranked) and the day
/// streak, each left out until the phone has it.
class _Stats extends ConsumerWidget {
  const _Stats();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final language = Localizations.localeOf(context).languageCode;
    final signedIn = ref.watch(sessionProvider).value is SignedIn;
    final mocks = ref.watch(courseHomeProvider).value?.activity.mocksSubmittedAt.length;
    final rank = signedIn ? ref.watch(leaderboardProvider(LeaderboardTimeframe.weekly)).value?.currentUser?.rank : null;
    final streak = ref.watch(streakProvider).value;
    final answers = Theme.of(context).extension<AnswerColors>() ?? AnswerColors.light;
    return StatTileWrap(
      tiles: [
        if (mocks != null)
          StatTile(
            key: const Key('profile-stat-mocks'),
            icon: Icons.description_rounded,
            value: NumberFormat.decimalPattern(language).format(mocks),
            label: l10n.homeStatMocks,
          ),
        if (rank != null)
          StatTile(
            key: const Key('profile-stat-rank'),
            icon: Icons.leaderboard_rounded,
            value: l10n.profileRank(rank),
            label: l10n.profileStatRank,
            onTap: () => context.push(Routes.leaderboard),
          ),
        if (streak != null)
          StatTile(
            key: const Key('profile-stat-streak'),
            icon: Icons.local_fire_department_rounded,
            iconColor: answers.held,
            value: localDigits('${streak.days}', language),
            label: l10n.homeStatStreak,
          ),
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
      return NavRow(icon: Icons.phone_android_rounded, title: l10n.profileSync, subtitle: l10n.profileSyncDemo);
    }
    final unsent = ref.watch(unsentProvider);
    final (icon, color, line) = switch (unsent) {
      AsyncData(value: (mocks: 0, practice: false)) => (Icons.cloud_done_rounded, answers.correct, l10n.profileSynced),
      AsyncData(value: (:final mocks, :final practice)) => (
        Icons.cloud_upload_rounded,
        answers.held,
        [if (mocks > 0) l10n.profileUnsent(mocks), if (practice) l10n.profileUnsentPractice].join(' '),
      ),
      AsyncError() => (Icons.cloud_off_rounded, answers.blank, l10n.profileSyncUnknown),
      _ => (Icons.cloud_queue_rounded, null, null),
    };
    return NavRow(
      key: const Key('profile-sync'),
      icon: icon,
      iconColor: color,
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
      icon: Icons.download_done_rounded,
      title: l10n.settingsDownloads,
      subtitle: downloads == null
          ? null
          : l10n.downloadsSummary(downloads.length, sizeText(context, downloads.fold(0, (s, d) => s + d.bytes))),
      onTap: () => context.push(Routes.downloads),
    );
  }
}
