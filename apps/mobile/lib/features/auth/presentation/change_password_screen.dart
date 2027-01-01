import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/campus365_api.dart';
import '../../../core/auth/session.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/pill_button.dart';
import '../data/change_password.dart';
import 'account_fields.dart';
import 'account_page.dart';

/// Change the Campus365 password (F117), or set the first one of an account made with Google (F064), from Settings. The passwords are kept only in the fields and the one request.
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

  /// No password yet. Read once: it turns true the moment the password is set, while this page is still shown.
  late final bool _first = switch (ref.read(sessionProvider).value) {
    SignedIn(:final user?) => !user.hasPassword,
    _ => false,
  };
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
    final first = _first;
    final done = first ? context.l10n.passwordSet : context.l10n.passwordChanged;
    Exception? error;
    try {
      final change = ref.read(changePasswordProvider);
      await (first ? change.setFirst(_next.text) : change.run(current: _current.text, next: _next.text));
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
      title: _first ? l10n.setPasswordTitle : l10n.changePasswordTitle,
      fallback: Routes.settings,
      busy: _busy,
      children: [
        Text(key: _top, _first ? l10n.setPasswordIntro : l10n.changePasswordIntro, style: theme.textTheme.bodyLarge),
        const SizedBox(height: AppSpacing.lg),
        if (_error case final error?) ...[
          Notice(
            isError: true,
            message: switch (error) {
              PasswordNotChecked() => l10n.passwordNotChecked,
              PasswordAlreadySet() => l10n.passwordAlreadySet,
              Campus365InvalidCredentials() => _first ? l10n.passwordSetRefused : l10n.passwordWrongCurrent,
              Campus365Refused() => _first ? l10n.passwordSetRefused : l10n.passwordRefused,
              Campus365Unauthorized() => l10n.signInAgain,
              Campus365NoReply() => _first ? l10n.passwordSetNoAnswer : l10n.passwordNoAnswer,
              Campus365Unavailable(status: null) => l10n.signInUnavailable,
              Campus365Unavailable(status: 429) => l10n.signInServerBusy,
              Campus365Unavailable() =>
                _first
                    ? l10n.passwordSetNoAnswer
                    : l10n.passwordNoAnswer, // 408 or 5xx: it may have changed before that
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
                if (!_first) ...[
                  PasswordField(
                    controller: _current,
                    enabled: !_busy,
                    label: l10n.currentPasswordLabel,
                    checkLength: false, // whatever it is, Campus365 knows it
                  ),
                  gap,
                ],
                PasswordField(
                  controller: _next,
                  enabled: !_busy,
                  label: l10n.newPasswordLabel,
                  isNew: true,
                  not: _first ? null : _current,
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
          label: _first ? l10n.setPasswordButton : l10n.changePasswordButton,
          loading: _busy,
          loadingLabel: _first ? l10n.settingPassword : l10n.changingPassword,
          onPressed: _submit,
        ),
        if (!_first) ...[
          gap,
          Text(
            l10n.changePasswordForgot,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: BrandColors.of(context).muted),
          ),
        ],
      ],
    );
  }
}
