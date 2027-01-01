import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/tokens.dart';
import '../auth/session.dart';
import 'demo_badge.dart';

/// The large title of a tab's page (Redesign 3.0), with the Demo badge in the demo (FR-1.2) and the page's own buttons.
class TabTitle extends ConsumerWidget {
  const TabTitle(this.title, {this.trailing = const [], super.key});

  final String title;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final guest = ref.watch(sessionProvider).value is GuestSession;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSizes.minTapTarget),
      child: Row(
        children: [
          Expanded(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.md,
              children: [
                Semantics(header: true, child: Text(title, style: Theme.of(context).textTheme.headlineLarge)),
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

/// A tab that has nothing to show yet: its [TabTitle] (so the Demo badge is there too, FR-1.2) over [child], a spinner
/// or what went wrong.
class TabFrame extends StatelessWidget {
  const TabFrame({required this.title, required this.child, this.trailing = const [], super.key});

  final String title;
  final List<Widget> trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, AppSpacing.sm, 14, 0),
          child: TabTitle(title, trailing: trailing),
        ),
        Expanded(child: child),
      ],
    ),
  );
}
