import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/icons.dart';
import '../../app/theme/tokens.dart';
import '../auth/session.dart';
import '../l10n/l10n.dart';
import 'demo_badge.dart';
import 'round_icon_button.dart';

/// The head of a page opened over the tabs (Redesign 3.0): a round back button and the page's title, which wraps at
/// large text instead of being cut, with the Demo badge in the demo (FR-1.2). It stays while the page scrolls.
class PageTop extends ConsumerWidget {
  const PageTop({
    required this.title,
    required this.onBack,
    this.icon = AppIcons.arrowBack,
    this.tooltip,
    this.trailing = const [],
    super.key,
  });

  final String title;
  final VoidCallback onBack;
  final IconData icon;

  /// What TalkBack says for the button; "Back" when null.
  final String? tooltip;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final guest = ref.watch(sessionProvider).value is GuestSession;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, AppSpacing.xs, 14, AppSpacing.xs),
      child: Row(
        children: [
          RoundIconButton(
            icon: icon,
            tooltip: tooltip ?? context.l10n.back,
            ground: Colors.transparent,
            onPressed: onBack,
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.sm,
              children: [
                Semantics(header: true, child: Text(title, style: Theme.of(context).textTheme.titleLarge)),
                if (guest) const DemoBadge(),
              ],
            ),
          ),
          ...trailing,
        ],
      ),
    );
  }
}

/// A page with a [PageTop] that stays over its [child] (a form, a message, a spinner).
class PageFrame extends StatelessWidget {
  const PageFrame({required this.title, required this.onBack, required this.child, super.key});

  final String title;
  final VoidCallback onBack;
  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      bottom: false,
      child: Column(
        children: [
          PageTop(title: title, onBack: onBack),
          Expanded(child: child),
        ],
      ),
    ),
  );
}
