import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/icons.dart';
import '../../../app/theme/motion.dart';
import '../../../app/theme/sheet.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/auth/session.dart';
import '../../../core/bubbles/bubble_glyphs.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/bubble_message.dart';
import '../../../core/widgets/page_top.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/segmented_choice.dart';
import '../../../core/widgets/status_chip.dart';
import '../../onboarding/data/target_controller.dart';
import '../../onboarding/domain/targets.dart' show bankTargetCode;
import '../data/leaderboard_data.dart';
import '../domain/xp_board.dart';
import 'how_xp_sheet.dart';

/// Admission Aid's leaderboard (FR-8.3, F130): XP this week, this month or ever (a segmented choice, F097), everyone's or
/// the student's own unit's; their own place and how far the next one is; how XP is earned. Signed in only; in demo mode
/// it says to sign in and calls nothing.
class LeaderboardScreen extends ConsumerStatefulWidget {
  const LeaderboardScreen({super.key});

  @override
  ConsumerState<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

/// The period as a segmented choice, over boards that still swipe: the
/// choice and the swipe move together. Under Reduce Motion a chosen board is in place at once (the controller is
/// made again, at the same period, when the setting changes).
class _LeaderboardScreenState extends ConsumerState<LeaderboardScreen> with TickerProviderStateMixin {
  static const _timeframes = [LeaderboardTimeframe.weekly, LeaderboardTimeframe.monthly, LeaderboardTimeframe.allTime];

  TabController? _controller;

  /// Only XP earned for the student's own unit.
  bool _unit = false;

  TabController get _tabs => _controller!;

  void _moved() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final duration = AppMotion.of(context, kTabScrollDuration);
    final old = _controller;
    if (old != null && old.animationDuration == duration) return;
    _controller = TabController(
      length: _timeframes.length,
      vsync: this,
      initialIndex: old?.index ?? 0,
      animationDuration: duration,
    )..addListener(_moved);
    if (old != null) {
      old.removeListener(_moved);
      // the boards still hold it until they rebuild with the new one
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    }
  }

  @override
  void dispose() {
    _controller
      ?..removeListener(_moved)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final labels = {
      LeaderboardTimeframe.weekly: l10n.leaderboardWeekly,
      LeaderboardTimeframe.monthly: l10n.leaderboardMonthly,
      LeaderboardTimeframe.allTime: l10n.leaderboardAllTime,
    };
    final target = ref.watch(targetProvider).value;
    // A target from the question bank has no unit, and signed out there is nothing to choose.
    final hasUnit = target != null && bankTargetCode(target) == null && ref.watch(sessionProvider).value is SignedIn;
    // Whose XP: over each board, scrolling with it, so a small screen with large text has room for the places.
    final scope = !hasUnit
        ? null
        : Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: SegmentedChoice<bool>(
              key: const Key('leaderboard-scope'),
              options: [
                SegmentOption(value: false, label: l10n.leaderboardEveryone),
                SegmentOption(value: true, label: l10n.leaderboardMyUnit),
              ],
              selected: _unit,
              onChanged: (unit) => setState(() => _unit = unit),
            ),
          );
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            PageTop(
              title: l10n.leaderboardTitle,
              onBack: () => context.canPop() ? context.pop() : context.go(Routes.progress),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, AppSpacing.xs, 20, AppSpacing.md),
              child: SegmentedChoice<LeaderboardTimeframe>(
                key: const Key('leaderboard-tabs'),
                options: [for (final t in _timeframes) SegmentOption(value: t, label: labels[t]!)],
                selected: _timeframes[_tabs.index],
                onChanged: (t) => _tabs.animateTo(_timeframes.indexOf(t)),
              ),
            ),
            Expanded(
              child: TabBarView(
                controller: _tabs,
                children: [for (final t in _timeframes) _Board((timeframe: t, unit: hasUnit && _unit), scope: scope)],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Board extends ConsumerWidget {
  const _Board(this.board, {required this.scope});

  final BoardKey board;
  final Widget? scope;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return switch (ref.watch(leaderboardProvider(board))) {
      AsyncData(:final value) => _Rows(value, unit: board.unit, scope: scope),
      AsyncError(:final error) => _Problem(board, error, scope: scope),
      _ => Center(
        child: Semantics(label: l10n.leaderboardLoading, child: const CircularProgressIndicator()),
      ),
    };
  }
}

class _Problem extends ConsumerWidget {
  const _Problem(this.board, this.error, {required this.scope});

  final Widget? scope;

  final BoardKey board;
  final Object error;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final signedOut = error is LeaderboardSignedOut;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Column(
          children: [
            ?scope,
            BubbleMessage(
              picture: switch (error) {
                LeaderboardSignedOut() => BubblePictures.trophy,
                LeaderboardOffline() => BubblePictures.cloud,
                _ => BubblePictures.cross,
              },
              announce: !signedOut,
              title: switch (error) {
                LeaderboardSignedOut() => l10n.leaderboardSignIn,
                LeaderboardOffline() => l10n.leaderboardOffline,
                _ => l10n.leaderboardUnavailable,
              },
              action: signedOut
                  ? null
                  : PillButton(
                      label: l10n.tryAgain,
                      expand: false,
                      onPressed: () => ref.invalidate(leaderboardProvider(board)),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Rows extends StatelessWidget {
  const _Rows(this.board, {required this.unit, required this.scope});

  final Widget? scope;

  final XpBoard board;
  final bool unit;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final muted = BrandColors.of(context).muted;
    final number = NumberFormat.decimalPattern(Localizations.localeOf(context).toLanguageTag());
    // The first three as large bubbles, when they are the first three and their names have room.
    final entries = board.places;
    final podium =
        entries.length >= 3 &&
        [for (final e in entries.take(3)) e.rank].join() == '123' &&
        MediaQuery.textScalerOf(context).scale(1) <= 1.35;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, AppSpacing.sm, 20, AppSpacing.xl),
            children: [
              ?scope,
              if (entries.isEmpty) BubbleMessage(picture: BubblePictures.trophy, title: l10n.leaderboardEmpty),
              if (podium)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.sm, bottom: 22),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final i in const [1, 0, 2])
                        Expanded(
                          flex: i == 0 ? 6 : 5,
                          child: _Place(entry: entries[i], mine: entries[i].mine, number: number),
                        ),
                    ],
                  ),
                ),
              for (final entry in entries.skip(podium ? 3 : 0)) _Row(entry: entry, mine: entry.mine, number: number),
              const SizedBox(height: AppSpacing.lg),
              if (_largeText(context)) _Next(board, number),
              if (entries.isNotEmpty)
                Text(
                  l10n.leaderboardParticipants(board.total),
                  textAlign: TextAlign.center,
                  style: text.bodyMedium?.copyWith(color: muted),
                ),
              Text(
                unit ? l10n.leaderboardSourceUnit : l10n.leaderboardSource,
                textAlign: TextAlign.center,
                style: text.bodySmall?.copyWith(color: muted),
              ),
              const SizedBox(height: AppSpacing.md),
              PillButton(
                key: const Key('leaderboard-how'),
                label: l10n.xpHowTitle,
                icon: AppIcons.xp,
                tone: PillTone.secondary,
                onPressed: () => showHowXpSheet(context, visible: board.visible),
              ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          minimum: const EdgeInsets.only(bottom: AppSpacing.md),
          child: Padding(padding: const EdgeInsets.fromLTRB(20, AppSpacing.sm, 20, 0), child: _You(board, number)),
        ),
      ],
    );
  }
}

bool _largeText(BuildContext context) => MediaQuery.textScalerOf(context).scale(1) > 1.35;

/// What the next place needs, or that nobody is above; nothing for a student who isn't on the board.
class _Next extends StatelessWidget {
  const _Next(this.board, this.number);

  final XpBoard board;
  final NumberFormat number;

  @override
  Widget build(BuildContext context) {
    if (board.me == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, AppSpacing.sm),
      child: Text(
        switch (board.toNext) {
          _ when board.me!.points == 0 => l10n.leaderboardStart,
          final points? => l10n.leaderboardToNext(number.format(points)),
          null => l10n.leaderboardFirst,
        },
        key: const Key('leaderboard-next'),
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.titleSmall,
      ),
    );
  }
}

/// The student's own place, in the pen's ink at the foot, with what the next place needs over it (at a large text size
/// that stands in the list instead).
class _You extends StatelessWidget {
  const _You(this.board, this.number);

  final XpBoard board;
  final NumberFormat number;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final sheet = SheetColors.read(context);
    final you = board.me;
    final style = text.titleLarge?.copyWith(color: sheet.onPen);
    final none = board.visible ? l10n.leaderboardNotRanked : l10n.leaderboardHidden;
    final place = Semantics(
      key: const Key('leaderboard-you'),
      container: true,
      label: you == null ? none : l10n.leaderboardRowYouSemantics(number.format(you.rank), number.format(you.points)),
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: 60),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: AppSpacing.sm),
        decoration: BoxDecoration(color: sheet.pen, borderRadius: BorderRadius.circular(30)),
        child: you == null
            ? Align(
                alignment: AlignmentDirectional.centerStart,
                widthFactor: 1,
                heightFactor: 1,
                child: Text(none, style: text.titleMedium?.copyWith(color: sheet.onPen)),
              )
            // The points go under at a large text size.
            : Align(
                heightFactor: 1,
                child: SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 14,
                    children: [
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(text: number.format(you.rank)),
                            const WidgetSpan(child: SizedBox(width: 14)),
                            TextSpan(text: l10n.leaderboardYou),
                          ],
                        ),
                        style: style,
                      ),
                      Text(l10n.xpAmount(number.format(you.points)), style: style),
                    ],
                  ),
                ),
              ),
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [if (!_largeText(context)) _Next(board, number), place],
    );
  }
}

/// One of the first three: the place in a large bubble, the name and the points.
class _Place extends StatelessWidget {
  const _Place({required this.entry, required this.mine, required this.number});

  final XpPlace entry;
  final bool mine;
  final NumberFormat number;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final rank = number.format(entry.rank);
    final points = number.format(entry.points);
    final (size, cover) = switch (entry.rank) {
      1 => (112.0, SheetPalette.covers[0]),
      2 => (82.0, SheetPalette.covers[1]),
      _ => (70.0, SheetPalette.covers[2]),
    };
    return Semantics(
      container: true,
      label: mine
          ? l10n.leaderboardRowYouSemantics(rank, points)
          : l10n.leaderboardRowSemantics(rank, entry.name, points),
      excludeSemantics: true,
      child: Column(
        key: ValueKey('leaderboard-place-${entry.rank}'),
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(shape: BoxShape.circle, color: cover),
            child: Text(
              rank,
              style: text.displaySmall?.copyWith(fontSize: size * 0.42, height: 1.1, color: SheetPalette.onSheet),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            mine ? l10n.leaderboardYou : entry.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: text.titleSmall,
          ),
          Text(l10n.xpAmount(points), style: text.titleSmall?.copyWith(color: BrandColors.of(context).muted)),
        ],
      ),
    );
  }
}

/// A place in the list: its number, the name, the points; the student's own on the pen's soft ground with "You".
class _Row extends StatelessWidget {
  const _Row({required this.entry, required this.mine, required this.number});

  final XpPlace entry;
  final bool mine;
  final NumberFormat number;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final brand = BrandColors.of(context);
    final rank = number.format(entry.rank);
    final points = number.format(entry.points);
    final place = Text(
      rank,
      textAlign: TextAlign.center,
      style: text.titleMedium?.copyWith(color: brand.muted),
    );
    // At a large text size the place stands over the name, which then has the whole width.
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.35;
    return Semantics(
      container: true,
      label: mine
          ? l10n.leaderboardRowYouSemantics(rank, points)
          : l10n.leaderboardRowSemantics(rank, entry.name, points),
      excludeSemantics: true,
      child: Container(
        key: ValueKey('leaderboard-row-${entry.rank}'),
        constraints: const BoxConstraints(minHeight: 58),
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        decoration: BoxDecoration(
          color: mine ? SheetColors.read(context).penSoft : null,
          border: Border(top: BorderSide(color: brand.border)),
        ),
        child: Row(
          children: [
            if (!large) ConstrainedBox(constraints: const BoxConstraints(minWidth: 44), child: place),
            const SizedBox(width: AppSpacing.sm),
            // The points go under a long name at a large text size.
            Expanded(
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpacing.md,
                children: [
                  Wrap(
                    spacing: AppSpacing.sm,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (large) place,
                      Text(entry.name, style: text.titleMedium),
                      if (mine) StatusChip(label: l10n.leaderboardYou, icon: AppIcons.person, tone: ChipTone.brand),
                    ],
                  ),
                  Text(l10n.xpAmount(points), style: text.titleMedium),
                ],
              ),
            ),
            if (mine) const SizedBox(width: AppSpacing.sm),
          ],
        ),
      ),
    );
  }
}
