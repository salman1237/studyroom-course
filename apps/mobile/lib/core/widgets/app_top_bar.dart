import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/tokens.dart';
import '../auth/session.dart';
import 'demo_badge.dart';

/// The app bar every signed-in or demo screen uses, so the Demo badge is on every screen in demo mode (FR-1.2).
class AppTopBar extends ConsumerWidget implements PreferredSizeWidget {
  const AppTopBar({required this.title, this.actions = const [], this.leading, super.key});

  /// Null: the screen puts its title in its body, where large text can wrap (beside the Demo badge at text scale 2.0
  /// an app bar title is cut to a few letters).
  final String? title;
  final List<Widget> actions;

  /// Replaces the automatic back button (e.g. a back that steps up inside the screen).
  final Widget? leading;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final guest = ref.watch(sessionProvider).value is GuestSession;
    return AppBar(
      leading: leading,
      title: switch (title) {
        final title? => Text(title, overflow: TextOverflow.ellipsis),
        null => null,
      },
      actions: [
        if (guest)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: AppSpacing.sm),
            child: Center(child: DemoBadge()),
          ),
        ...actions,
      ],
    );
  }
}
