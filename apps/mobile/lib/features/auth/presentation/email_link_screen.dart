import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/api/campus365_api.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/pill_button.dart';
import 'account_fields.dart';
import 'account_page.dart';

/// Which email Campus365 is asked to send.
enum EmailLink {
  /// A link that sets a new password ("Forgot password?").
  resetPassword,

  /// The link that confirms a new account's email, again.
  confirmEmail,
}

/// Ask Campus365 for one of its account emails (F116). The link in it opens Campus365's own page; nothing of it comes
/// back to the app. The words never say whether an email has an account.
class EmailLinkScreen extends ConsumerStatefulWidget {
  const EmailLinkScreen({required this.link, this.email = '', super.key});

  final EmailLink link;

  /// What was typed on the sign-in page.
  final String email;

  @override
  ConsumerState<EmailLinkScreen> createState() => _EmailLinkScreenState();
}

class _EmailLinkScreenState extends ConsumerState<EmailLinkScreen> {
  final _form = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.email);
  bool _busy = false;
  String? _sentTo;
  Campus365Exception? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_busy || !(_form.currentState?.validate() ?? false)) return;
    final email = _email.text.trim();
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    Campus365Exception? error;
    try {
      final api = ref.read(campus365ApiProvider);
      await switch (widget.link) {
        EmailLink.resetPassword => api.requestPasswordReset(email),
        EmailLink.confirmEmail => api.resendVerification(email),
      };
    } on Campus365Exception catch (e) {
      error = e;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
      if (error == null) _sentTo = email;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final reset = widget.link == EmailLink.resetPassword;
    final title = reset ? l10n.resetTitle : l10n.confirmEmailTitle;
    if (_sentTo case final email?) {
      return AccountPage(
        key: const ValueKey('sent'), // not the form's: it starts at its top
        title: title,
        children: [
          CheckEmail(
            title: l10n.checkEmailTitle,
            body: reset ? l10n.resetSentBody(email) : l10n.confirmSentBody(email),
            hint: l10n.emailSpamHint,
          ),
          const SizedBox(height: 28),
          PillButton(
            label: l10n.backToSignIn,
            onPressed: () => AccountPage.leave(context, email: email),
          ),
          const SizedBox(height: AppSpacing.md),
          PillButton(
            label: l10n.sendAgain,
            tone: PillTone.secondary,
            onPressed: () => setState(() => _sentTo = null), // back to the form, the email still in it
          ),
        ],
      );
    }
    return AccountPage(
      title: title,
      busy: _busy,
      children: [
        Text(reset ? l10n.resetIntro : l10n.confirmEmailIntro, style: Theme.of(context).textTheme.bodyLarge),
        const SizedBox(height: AppSpacing.lg),
        if (_error case final error?) ...[
          Notice(
            isError: true,
            message: switch (error) {
              Campus365Refused() => l10n.emailRefused,
              Campus365Unavailable(status: null) => l10n.signInUnavailable,
              Campus365Unavailable() => l10n.signInServerBusy,
              _ => l10n.emailFailed,
            },
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        Form(
          key: _form,
          child: EmailField(controller: _email, enabled: !_busy, action: TextInputAction.done, onSubmitted: _send),
        ),
        const SizedBox(height: AppSpacing.lg),
        PillButton(label: l10n.resetButton, loading: _busy, loadingLabel: l10n.sendingEmail, onPressed: _send),
      ],
    );
  }
}
