import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/api/campus365_api.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/notice.dart';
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
    return DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        appBar: AppTopBar(title: l10n.leaderboardTitle),
        body: SafeArea(
          child: Column(
            children: [
              // scrollable: at text scale 2.0 three fixed tabs on 360 dp fade their labels out
              TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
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
              FilledButton(onPressed: () => ref.invalidate(leaderboardProvider(timeframe)), child: Text(l10n.tryAgain)),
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
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        Text(l10n.leaderboardSource, style: theme.textTheme.bodySmall),
        const SizedBox(height: AppSpacing.sm),
        Card(
          color: theme.colorScheme.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Text(
              you == null
                  ? l10n.leaderboardNotRanked
                  : l10n.leaderboardYourPlace(number.format(you.rank), number.format(you.points)),
              style: theme.textTheme.titleMedium?.copyWith(color: theme.colorScheme.onPrimaryContainer),
            ),
          ),
        ),
        if (total != null) ...[const SizedBox(height: AppSpacing.sm), Text(l10n.leaderboardParticipants(total))],
        const SizedBox(height: AppSpacing.md),
        if (board.entries.isEmpty) Notice(message: l10n.leaderboardEmpty),
        for (final entry in board.entries)
          _Row(
            entry: entry,
            mine:
                entry.isCurrentUser ||
                (you?.userId != null && you?.userId?.toLowerCase() == entry.userId?.toLowerCase()),
            number: number,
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
        child: Card(
          color: mine ? theme.colorScheme.secondaryContainer : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSizes.minTapTarget + AppSpacing.sm),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md),
              // Stacked, not a ListTile: at text scale 2.0 points beside a long name leave no room (360 dp phone).
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: AppSpacing.md,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(l10n.leaderboardRank(rank), style: theme.textTheme.titleMedium),
                      Text(entry.name, style: theme.textTheme.bodyLarge),
                      if (mine) Text(l10n.leaderboardYou, style: theme.textTheme.labelLarge),
                    ],
                  ),
                  Text(l10n.leaderboardPoints(points), style: theme.textTheme.bodyMedium),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
