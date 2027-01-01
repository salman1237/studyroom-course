import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/icons.dart';
import '../../../core/auth/session.dart';
import '../../../core/db/exam_store.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/ask_sheet.dart';
import '../../../core/widgets/nav_row.dart';

/// Sign out (FR-1.4) or leave the demo. Signing out asks first: it removes the student's data from this phone.
/// Disabled while signing out (logout can take up to 5 s). A row of Profile's list.
class SignOutButton extends ConsumerStatefulWidget {
  const SignOutButton({super.key});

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
    return askBefore(
      context,
      title: l10n.signOutConfirmTitle,
      body: [
        l10n.signOutConfirmBody,
        if (unsent > 0) l10n.signOutUnsent(unsent),
        if (practice) l10n.signOutUnsentPractice,
      ].join('\n\n'),
      yes: l10n.signOut,
      no: l10n.signOutStay,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final guest = ref.watch(sessionProvider).value is GuestSession;
    final scheme = Theme.of(context).colorScheme;
    return NavRow(
      key: const Key('sign-out'),
      icon: AppIcons.leave,
      iconColor: scheme.error,
      tint: scheme.errorContainer,
      title: guest ? l10n.leaveDemo : l10n.signOut,
      trailing: const SizedBox.shrink(), // nothing opens
      onTap: _busy ? null : () => _signOut(guest),
    );
  }
}
