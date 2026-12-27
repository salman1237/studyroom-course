import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/session.dart';
import '../../../core/db/exam_store.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/nav_row.dart';
import '../../../core/widgets/pill_button.dart';

/// Sign out (FR-1.4) or leave the demo. Signing out asks first: it removes the student's data from this phone.
/// Disabled while signing out (logout can take up to 5 s). An icon in an app bar, a row in Settings ([tile]), a
/// full-width button at the foot of Profile ([pill]).
class SignOutButton extends ConsumerStatefulWidget {
  const SignOutButton({super.key}) : tile = false, pill = false;

  /// A list row (Settings → Account) instead of an icon.
  const SignOutButton.tile({super.key}) : tile = true, pill = false;

  /// A full-width secondary button (Profile, F099).
  const SignOutButton.pill({super.key}) : tile = false, pill = true;

  final bool tile;
  final bool pill;

  @override
  ConsumerState<SignOutButton> createState() => _SignOutButtonState();
}

class _SignOutButtonState extends ConsumerState<SignOutButton> {
  bool _busy = false;

  Future<void> _signOut(bool guest) async {
    if (_busy) return;
    if (!guest && !await _confirm()) return;
    if (!mounted) return;
    // the app-wide messenger outlives this screen, which closes when the session ends
    final messenger = ScaffoldMessenger.of(context);
    final incomplete = context.l10n.signOutIncomplete;
    setState(() => _busy = true);
    try {
      await ref.read(sessionProvider.notifier).signOut();
    } on Exception {
      messenger.showSnackBar(SnackBar(content: Text(incomplete)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirm() async {
    final int unsent;
    final bool practice;
    try {
      final store = ref.read(examStoreProvider);
      unsent = await store.queuedCount();
      practice = await store.unsentPractice();
    } on Object {
      // can't tell: the usual warning still says answers on the phone are removed
      return _ask(0, practice: false);
    }
    return _ask(unsent, practice: practice);
  }

  /// [unsent] mocks, and practice answers ([practice]), not yet sent to course-service would be lost (Rule B6 wipes
  /// them): the dialog says so.
  Future<bool> _ask(int unsent, {required bool practice}) async {
    if (!mounted) return false;
    final l10n = context.l10n;
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        // Signing out removes the student's answers from the phone: the danger colour, with an icon and words.
        icon: ExcludeSemantics(
          child: Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(color: Theme.of(context).colorScheme.errorContainer, shape: BoxShape.circle),
            child: Icon(Icons.logout_rounded, color: Theme.of(context).colorScheme.onErrorContainer),
          ),
        ),
        title: Text(l10n.signOutConfirmTitle),
        content: Text(
          [
            l10n.signOutConfirmBody,
            if (unsent > 0) l10n.signOutUnsent(unsent),
            if (practice) l10n.signOutUnsentPractice,
          ].join('\n\n'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(l10n.cancel)),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            child: Text(l10n.signOut),
          ),
        ],
      ),
    );
    return yes ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final guest = ref.watch(sessionProvider).value is GuestSession;
    if (widget.pill) {
      return PillButton(
        tone: PillTone.secondary,
        icon: guest ? Icons.exit_to_app : Icons.logout_rounded,
        label: guest ? l10n.leaveDemo : l10n.signOut,
        onPressed: _busy ? null : () => _signOut(guest),
      );
    }
    if (widget.tile) {
      return NavRow(
        icon: guest ? Icons.exit_to_app : Icons.logout_rounded,
        title: guest ? l10n.leaveDemo : l10n.signOut,
        onTap: _busy ? null : () => _signOut(guest),
      );
    }
    return IconButton(
      icon: Icon(guest ? Icons.exit_to_app : Icons.logout),
      tooltip: guest ? l10n.leaveDemo : l10n.signOut,
      onPressed: _busy ? null : () => _signOut(guest),
    );
  }
}
