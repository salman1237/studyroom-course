import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/icons.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/switch_row.dart';
import '../data/leaderboard_data.dart';
import '../domain/xp_board.dart';

/// "How do I earn XP?" (F130): what earns how much, as course-service counts it, and the switch to leave the boards.
Future<void> showHowXpSheet(BuildContext context, {required bool visible}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useRootNavigator: true,
  builder: (context) => _HowXpSheet(visible: visible),
);

class _HowXpSheet extends ConsumerStatefulWidget {
  const _HowXpSheet({required this.visible});

  final bool visible;

  @override
  ConsumerState<_HowXpSheet> createState() => _HowXpSheetState();
}

class _HowXpSheetState extends ConsumerState<_HowXpSheet> {
  late bool _visible = widget.visible;
  bool _busy = false;
  bool _failed = false;

  Future<void> _show(bool visible) async {
    setState(() {
      _busy = true;
      _failed = false;
    });
    var failed = false;
    try {
      await ref.read(showOnBoardsProvider)(visible: visible);
    } on LeaderboardProblem {
      failed = true;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _failed = failed;
      if (!failed) _visible = visible;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final muted = BrandColors.of(context).muted;
    final number = NumberFormat.decimalPattern(Localizations.localeOf(context).toLanguageTag());
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(header: true, child: Text(l10n.xpHowTitle, style: text.headlineMedium)),
            const SizedBox(height: AppSpacing.md),
            ...switch (ref.watch(myXpProvider)) {
              AsyncData(value: MyXp(:final rules)) => [
                for (final (points, what) in [
                  (rules.right, l10n.xpRuleRight),
                  (rules.fixed, l10n.xpRuleFixed),
                  (rules.mock, l10n.xpRuleMock),
                  (rules.mockAgain, l10n.xpRuleMockAgain),
                  (rules.both, l10n.xpRuleBoth),
                ])
                  _Rule(points: l10n.xpEarned(points), what: what),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  l10n.xpRuleLimits(number.format(rules.practiceADay)),
                  style: text.bodyMedium?.copyWith(color: muted),
                ),
              ],
              AsyncError(:final error) => [
                Text(
                  error is LeaderboardOffline ? l10n.leaderboardOffline : l10n.leaderboardUnavailable,
                  style: text.bodyLarge,
                ),
              ],
              _ => const [Center(child: CircularProgressIndicator())],
            },
            const SizedBox(height: AppSpacing.md),
            SwitchRow(
              key: const Key('leaderboard-show-me'),
              icon: AppIcons.person,
              title: l10n.leaderboardShowMe,
              hint: l10n.leaderboardShowMeHint,
              value: _visible,
              onChanged: _busy ? null : _show,
            ),
            if (_failed) Notice(message: l10n.leaderboardShowFailed, isError: true),
          ],
        ),
      ),
    );
  }
}

class _Rule extends StatelessWidget {
  const _Rule({required this.points, required this.what});

  final String points;
  final String what;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: Wrap(
          spacing: AppSpacing.md,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(points, style: text.titleMedium?.copyWith(color: Theme.of(context).colorScheme.primary)),
            Text(what, style: text.bodyLarge),
          ],
        ),
      ),
    );
  }
}
