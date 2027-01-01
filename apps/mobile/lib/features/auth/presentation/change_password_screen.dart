import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/campus365_api.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/pill_button.dart';
import '../data/change_password.dart';
import 'account_fields.dart';
import 'account_page.dart';

/// Change the Campus365 password (F117), from Settings. The passwords are kept only in the fields and the one request.
class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  ConsumerState<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends ConsumerState<ChangePasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _again = TextEditingController();
  final _top = GlobalKey();
  bool _busy = false;
  Exception? _error; // a Campus365Exception or PasswordNotChecked

  @override
  void dispose() {
    for (final field in [_current, _next, _again]) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() => _error = null);
    if (!(_form.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    final done = context.l10n.passwordChanged;
    Exception? error;
    try {
      await ref.read(changePasswordProvider).run(current: _current.text, next: _next.text);
      TextInput.finishAutofillContext(); // the phone may save the new password
    } on Exception catch (e) {
      error = e;
    }
    if (error == null) messenger.showSnackBar(SnackBar(content: Text(done)));
    if (!mounted) return; // the session ended: the router is at sign-in
    setState(() {
      _busy = false;
      _error = error;
      if (error is Campus365InvalidCredentials) _current.clear();
    });
    if (error == null) {
      // after the frame that lets the page go back again
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) AccountPage.leave(context, fallback: Routes.settings);
      });
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final top = _top.currentContext;
      if (top != null && top.mounted) Scrollable.ensureVisible(top);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    const gap = SizedBox(height: AppSpacing.md);
    return AccountPage(
      title: l10n.changePasswordTitle,
      fallback: Routes.settings,
      busy: _busy,
      children: [
        Text(key: _top, l10n.changePasswordIntro, style: theme.textTheme.bodyLarge),
        const SizedBox(height: AppSpacing.lg),
        if (_error case final error?) ...[
          Notice(
            isError: true,
            message: switch (error) {
              PasswordNotChecked() => l10n.passwordNotChecked,
              Campus365InvalidCredentials() => l10n.passwordWrongCurrent,
              Campus365Refused() => l10n.passwordRefused,
              Campus365Unauthorized() => l10n.signInAgain,
              Campus365NoReply() => l10n.passwordNoAnswer,
              Campus365Unavailable(status: null) => l10n.signInUnavailable,
              Campus365Unavailable(status: 429) => l10n.signInServerBusy,
              Campus365Unavailable() => l10n.passwordNoAnswer, // 408 or 5xx: it may have changed before that
              _ => l10n.passwordFailed,
            },
          ),
          gap,
        ],
        AutofillGroup(
          onDisposeAction: AutofillContextAction.cancel, // leaving the page must not offer to save what was typed
          child: Form(
            key: _form,
            child: Column(
              children: [
                PasswordField(
                  controller: _current,
                  enabled: !_busy,
                  label: l10n.currentPasswordLabel,
                  checkLength: false, // whatever it is, Campus365 knows it
                ),
                gap,
                PasswordField(
                  controller: _next,
                  enabled: !_busy,
                  label: l10n.newPasswordLabel,
                  isNew: true,
                  not: _current,
                ),
                gap,
                PasswordField(
                  controller: _again,
                  enabled: !_busy,
                  label: l10n.repeatPasswordLabel,
                  isNew: true,
                  checkLength: false,
                  same: _next,
                  action: TextInputAction.done,
                  onSubmitted: _submit,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        PillButton(
          label: l10n.changePasswordButton,
          loading: _busy,
          loadingLabel: l10n.changingPassword,
          onPressed: _submit,
        ),
        gap,
        Text(
          l10n.changePasswordForgot,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(color: BrandColors.of(context).muted),
        ),
      ],
    );
  }
}
