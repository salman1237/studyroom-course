import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/api/campus365_api.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/gradient_hero.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/status_chip.dart';
import '../data/leaderboard_data.dart';

/// The Campus365 Study Room leaderboard (FR-8.1): Weekly / Monthly / All time, the student's own row, read-only.
/// Signed in only; in demo mode it says to sign in and calls nothing. Names and points are shown as Campus365 sends
/// them (Campus365_Integration §8: never "fixed" here).
class LeaderboardScreen extends StatelessWidget {
  const LeaderboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tabs = [
      (LeaderboardTimeframe.weekly, l10n.leaderboardWeekly),
      (LeaderboardTimeframe.monthly, l10n.leaderboardMonthly),
      (LeaderboardTimeframe.allTime, l10n.leaderboardAllTime),
    ];
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    return DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        appBar: AppTopBar(title: l10n.leaderboardTitle),
        body: SafeArea(
          child: Column(
            children: [
              // scrollable: at text scale 2.0 three fixed tabs on 360 dp fade their labels out
              // Pills (D-045): the chosen one on the brand gradient in white (4.5:1 on every stop), the others muted.
              TabBar(
                key: const Key('leaderboard-tabs'),
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.xs),
                labelPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                dividerColor: Colors.transparent,
                indicatorSize: TabBarIndicatorSize.tab,
                indicator: BoxDecoration(
                  gradient: brand.heroGradient,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                splashBorderRadius: BorderRadius.circular(AppRadius.pill),
                labelColor: Colors.white,
                unselectedLabelColor: brand.muted,
                labelStyle: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
                unselectedLabelStyle: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
                tabs: [for (final (_, label) in tabs) Tab(text: label)],
              ),
              Expanded(child: TabBarView(children: [for (final (timeframe, _) in tabs) _Board(timeframe)])),
            ],
          ),
        ),
      ),
    );
  }
}

class _Board extends ConsumerWidget {
  const _Board(this.timeframe);

  final LeaderboardTimeframe timeframe;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return switch (ref.watch(leaderboardProvider(timeframe))) {
      AsyncData(:final value) => _Rows(value),
      AsyncError(:final error) => _Problem(timeframe, error),
      _ => Center(
        child: Semantics(label: l10n.leaderboardLoading, child: const CircularProgressIndicator()),
      ),
    };
  }
}

class _Problem extends ConsumerWidget {
  const _Problem(this.timeframe, this.error);

  final LeaderboardTimeframe timeframe;
  final Object error;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final signedOut = error is LeaderboardSignedOut;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Notice(
              message: switch (error) {
                LeaderboardSignedOut() => l10n.leaderboardSignIn,
                LeaderboardOffline() => l10n.leaderboardOffline,
                _ => l10n.leaderboardUnavailable,
              },
              isError: !signedOut,
            ),
            if (!signedOut) ...[
              const SizedBox(height: AppSpacing.lg),
              PillButton(
                icon: Icons.refresh_rounded,
                label: l10n.tryAgain,
                onPressed: () => ref.invalidate(leaderboardProvider(timeframe)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Rows extends StatelessWidget {
  const _Rows(this.board);

  final Leaderboard board;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final number = NumberFormat.decimalPattern(Localizations.localeOf(context).toLanguageTag());
    final you = board.currentUser;
    final total = board.totalParticipants;
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.xl),
      children: [
        Text(l10n.leaderboardSource, style: theme.textTheme.bodySmall?.copyWith(color: BrandColors.of(context).muted)),
        const SizedBox(height: AppSpacing.md),
        // Built inside the hero, so the words take its white text theme.
        GradientHero(
          key: const Key('leaderboard-you'),
          child: Builder(
            builder: (context) {
              final onHero = Theme.of(context).textTheme;
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.emoji_events_rounded, size: MediaQuery.textScalerOf(context).scale(28)),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          you == null
                              ? l10n.leaderboardNotRanked
                              : l10n.leaderboardYourPlace(number.format(you.rank), number.format(you.points)),
                          style: onHero.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        if (total != null) ...[
                          const SizedBox(height: AppSpacing.xs),
                          Text(l10n.leaderboardParticipants(total), style: onHero.bodyMedium),
                        ],
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        if (board.entries.isEmpty) Notice(message: l10n.leaderboardEmpty),
        for (final entry in board.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: _Row(
              entry: entry,
              mine:
                  entry.isCurrentUser ||
                  (you?.userId != null && you?.userId?.toLowerCase() == entry.userId?.toLowerCase()),
              number: number,
            ),
          ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.entry, required this.mine, required this.number});

  final LeaderboardEntry entry;
  final bool mine;
  final NumberFormat number;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final rank = number.format(entry.rank);
    final points = number.format(entry.points);
    return Semantics(
      container: true,
      label: mine
          ? l10n.leaderboardRowYouSemantics(rank, points)
          : l10n.leaderboardRowSemantics(rank, entry.name, points),
      child: ExcludeSemantics(
        child: AppCard(
          highlighted: mine, // said in words too: the "You" chip
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSizes.minTapTarget),
            // Rank, then the name above the points: at text scale 2.0 points beside a long name leave no room.
            child: Row(
              children: [
                RankBadge(rank: entry.rank, text: l10n.leaderboardRank(rank)),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.xs,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(entry.name, style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w700)),
                          if (mine)
                            StatusChip(label: l10n.leaderboardYou, icon: Icons.person_rounded, tone: ChipTone.brand),
                        ],
                      ),
                      Text(
                        l10n.leaderboardPoints(points),
                        style: theme.textTheme.bodyMedium?.copyWith(color: BrandColors.of(context).muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The place ("#4") in a circle: the top three on the brand gradient in white, the rest on a faint brand tint in
/// the brand colour. It grows with the text; a long number shrinks to fit inside.
class RankBadge extends StatelessWidget {
  const RankBadge({required this.rank, required this.text, super.key});

  final int rank;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final top = rank >= 1 && rank <= 3;
    final size = 40 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0);
    final primary = theme.colorScheme.primary;
    return Container(
      key: const Key('rank-badge'),
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.14),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: top ? brand.heroGradient : null,
        color: top ? null : StatusChip.backgroundOf(context, primary),
        border: top ? null : Border.all(color: primary.withValues(alpha: 0.3)),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          text,
          style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800, color: top ? Colors.white : primary),
        ),
      ),
    );
  }
}
