import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/api/campus365_api.dart';
import '../../../core/config/app_config.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/pill_button.dart';
import '../data/study_room.dart';
import 'account_fields.dart';
import 'account_page.dart';

/// Create a Campus365 account (F116, D-090). Everything typed here is kept only in the fields and the one request to
/// Campus365: never stored, never sent to course-service, never logged. The student then confirms the email from
/// Campus365's link and signs in.
class SignUpScreen extends ConsumerStatefulWidget {
  const SignUpScreen({this.email = '', super.key});

  /// What was typed on the sign-in page.
  final String email;

  @override
  ConsumerState<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends ConsumerState<SignUpScreen> {
  final _form = GlobalKey<FormState>();
  final _first = TextEditingController();
  final _last = TextEditingController();
  final _username = TextEditingController();
  late final _email = TextEditingController(text: widget.email);
  final _password = TextEditingController();
  final _again = TextEditingController();
  final _top = GlobalKey();
  bool _busy = false;
  Campus365Exception? _error;

  /// The email the new account was made with, once it was.
  String? _created;

  @override
  void dispose() {
    for (final field in [_first, _last, _username, _email, _password, _again]) {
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
    final email = _email.text.trim();
    Campus365Exception? error;
    try {
      await ref
          .read(campus365ApiProvider)
          .signUp(
            NewAccount(
              firstName: _first.text.trim(),
              lastName: _last.text.trim(),
              username: _username.text.trim(),
              email: email,
              password: _password.text,
            ),
          );
      TextInput.finishAutofillContext(); // the phone may save the new password
      await ref.read(studyRoomProvider).accountMade(_username.text);
    } on Campus365Exception catch (e) {
      error = e;
      // No answer, or a server error: the account may have been made all the same. It joins only if it signs in here.
      final mayExist = e is Campus365NoReply || (e is Campus365Unavailable && e.status != null && e.status != 429);
      if (mayExist) await ref.read(studyRoomProvider).accountMade(_username.text);
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
      if (error == null) {
        _created = email;
        _password.clear();
        _again.clear();
      }
    });
    if (error != null) _showTop();
  }

  /// The message stands over the form, the button under it: bring the message into view.
  void _showTop() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final top = _top.currentContext;
    if (top != null && top.mounted) Scrollable.ensureVisible(top);
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    if (_created case final email?) {
      return AccountPage(
        key: const ValueKey('created'), // not the form's: it starts at its top
        title: l10n.createAccountTitle,
        children: [
          CheckEmail(title: l10n.checkEmailTitle, body: l10n.createdBody(email), hint: l10n.emailSpamHint),
          const SizedBox(height: 28),
          PillButton(
            label: l10n.backToSignIn,
            onPressed: () => AccountPage.leave(context, email: email),
          ),
          const SizedBox(height: AppSpacing.md),
          _SendAgain(email: email),
        ],
      );
    }
    const gap = SizedBox(height: AppSpacing.md);
    return AccountPage(
      title: l10n.createAccountTitle,
      busy: _busy,
      children: [
        Text(key: _top, l10n.createAccountIntro, style: theme.textTheme.bodyLarge),
        const SizedBox(height: AppSpacing.lg),
        if (_error case final error?) ...[
          Notice(
            isError: true,
            message: switch (error) {
              Campus365Refused(status: 422 || null) => l10n.createAccountCheck,
              Campus365Refused() => l10n.createAccountRefused,
              Campus365NoReply() => l10n.createAccountNoAnswer,
              Campus365Unavailable(status: null) => l10n.signInUnavailable,
              Campus365Unavailable(status: 429) => l10n.signInServerBusy,
              Campus365Unavailable() => l10n.createAccountNoAnswer, // 408 or 5xx: it may have been made before that
              _ => l10n.createAccountFailed,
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
                NameField(
                  controller: _first,
                  enabled: !_busy,
                  label: l10n.firstNameLabel,
                  max: NewAccount.nameMax,
                  autofill: AutofillHints.givenName,
                ),
                gap,
                NameField(
                  controller: _last,
                  enabled: !_busy,
                  label: l10n.lastNameLabel,
                  max: NewAccount.nameMax,
                  autofill: AutofillHints.familyName,
                ),
                gap,
                NameField(
                  controller: _username,
                  enabled: !_busy,
                  label: l10n.usernameLabel,
                  max: NewAccount.usernameMax,
                  isUsername: true,
                ),
                gap,
                EmailField(controller: _email, enabled: !_busy, isNew: true),
                gap,
                PasswordField(controller: _password, enabled: !_busy, isNew: true),
                gap,
                PasswordField(
                  controller: _again,
                  enabled: !_busy,
                  label: l10n.repeatPasswordLabel,
                  isNew: true,
                  checkLength: false,
                  same: _password,
                  action: TextInputAction.done,
                  onSubmitted: _submit,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        PillButton(
          label: l10n.createAccountButton,
          loading: _busy,
          loadingLabel: l10n.creatingAccount,
          onPressed: _submit,
        ),
        gap,
        Text(
          l10n.createAccountPrivacy,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(color: BrandColors.of(context).muted),
        ),
        if (ref.watch(appConfigProvider).studyRoomId.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            l10n.createAccountRoom,
            key: const Key('sign-up-room'),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: BrandColors.of(context).muted),
          ),
        ],
      ],
    );
  }
}

/// The confirmation email again, for the account just made.
class _SendAgain extends ConsumerStatefulWidget {
  const _SendAgain({required this.email});

  final String email;

  @override
  ConsumerState<_SendAgain> createState() => _SendAgainState();
}

class _SendAgainState extends ConsumerState<_SendAgain> {
  bool _busy = false;
  String? _said;
  bool _failed = false;

  Future<void> _send() async {
    if (_busy) return;
    final l10n = context.l10n;
    setState(() => _busy = true);
    String said;
    var failed = true;
    try {
      await ref.read(campus365ApiProvider).resendVerification(widget.email);
      said = l10n.confirmSentBody(widget.email);
      failed = false;
    } on Campus365Refused {
      said = l10n.emailRefused;
    } on Campus365Unavailable catch (error) {
      said = error.status == null ? l10n.signInUnavailable : l10n.signInServerBusy;
    } on Campus365Exception {
      said = l10n.emailFailed;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _said = said;
      _failed = failed;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PillButton(
          label: l10n.sendAgain,
          tone: PillTone.secondary,
          loading: _busy,
          loadingLabel: l10n.sendingEmail,
          onPressed: _send,
        ),
        if (_said case final said?) ...[const SizedBox(height: AppSpacing.md), Notice(message: said, isError: _failed)],
      ],
    );
  }
}
