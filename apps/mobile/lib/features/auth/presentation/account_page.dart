import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/icons.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/widgets/page_top.dart';

/// The frame of an account page opened from sign-in (F116): its title over a scrolling column. Back goes to sign-in.
class AccountPage extends StatelessWidget {
  const AccountPage({
    required this.title,
    required this.children,
    this.busy = false,
    this.fallback = Routes.signIn,
    super.key,
  });

  final String title;
  final List<Widget> children;

  /// A request is under way: back waits for its outcome, which the student must see (an account may have been made).
  final bool busy;

  /// Where back goes when nothing is under this page.
  final String fallback;

  /// Back, with [email] for the sign-in page to fill in.
  static void leave(BuildContext context, {String fallback = Routes.signIn, String? email}) =>
      context.canPop() ? context.pop(email) : context.go(fallback);

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: PageFrame(
      title: title,
      onBack: () => busy ? null : leave(context, fallback: fallback),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(20, AppSpacing.sm, 20, MediaQuery.paddingOf(context).bottom + 24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
        ),
      ),
    ),
  );
}

/// "Check your email": an envelope and what to do next, read out when it appears.
class CheckEmail extends StatelessWidget {
  const CheckEmail({required this.title, required this.body, required this.hint, super.key});

  final String title;
  final String body;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: AppSpacing.md),
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(color: theme.colorScheme.primaryContainer, shape: BoxShape.circle),
            child: Icon(AppIcons.mail, size: 32, color: theme.colorScheme.primary),
          ),
          const SizedBox(height: AppSpacing.lg),
          Semantics(header: true, child: Text(title, style: theme.textTheme.headlineMedium)),
          const SizedBox(height: AppSpacing.sm),
          Text(body, style: theme.textTheme.bodyLarge),
          const SizedBox(height: AppSpacing.sm),
          Text(hint, style: theme.textTheme.bodyMedium?.copyWith(color: BrandColors.of(context).muted)),
        ],
      ),
    );
  }
}
