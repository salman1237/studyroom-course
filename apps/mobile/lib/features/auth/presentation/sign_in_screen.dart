import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/campus365_api.dart';
import '../../../core/auth/session.dart';
import '../../../core/bubbles/bubble_field.dart';
import '../../../core/config/app_config.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/sheet_hero.dart';
import '../../../core/widgets/sheet_page.dart';
import '../data/google_sign_in.dart';
import 'account_fields.dart';
import 'google_button.dart';

/// Sign in with a Campus365 account (FR-1.1), or "Try the demo" when DEMO_MODE is on (FR-1.2).
/// The email and password are kept only in the text fields and the one login request: never stored or logged.
class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

enum _Failure { invalidCredentials, offline, serverBusy, other }

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  _Failure? _failure;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() => _failure = null);
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    _Failure? failure;
    try {
      await ref.read(sessionProvider.notifier).signIn(email: _email.text.trim(), password: _password.text);
      TextInput.finishAutofillContext();
    } on Campus365InvalidCredentials {
      failure = _Failure.invalidCredentials;
    } on Campus365Unavailable catch (error) {
      // no status: no connection or a timeout; 408/429/5xx: Campus365 answered but is overloaded or down
      failure = error.status == null ? _Failure.offline : _Failure.serverBusy;
    } on Exception {
      failure = _Failure.other; // an unknown response shape or another status: no detail for the student
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _failure = failure;
          if (failure == _Failure.invalidCredentials) _password.clear();
        });
      }
    }
  }

  /// An account page starts with the email typed here and gives back the one used there (in memory, never in the URL).
  Future<void> _open(String page) async {
    final email = await context.push<String>(page, extra: _email.text.trim());
    if (mounted && email != null) _email.text = email;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // Google's answer is being handed in: another way in now would drop it, and it works only once
    final google = ref.watch(googleOfferedProvider) && ref.watch(googleSignInProvider).phase == GooglePhase.finishing;
    final locked = _busy || google;
    final theme = Theme.of(context);
    final demoMode = ref.watch(appConfigProvider).demoMode;
    final session = ref.watch(sessionProvider).value;
    final expired = session is SignedOut && session.reason == SignedOutReason.expired;
    final message = switch (_failure) {
      _Failure.invalidCredentials => l10n.signInWrongCredentials,
      _Failure.offline => l10n.signInUnavailable,
      _Failure.serverBusy => l10n.signInServerBusy,
      _Failure.other => l10n.signInFailed,
      null => expired ? l10n.signInAgain : null,
    };
    return Scaffold(
      body: SheetPage(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SheetHero(
                borderRadius: BorderRadius.zero,
                padding: const EdgeInsets.only(top: 20, bottom: 26),
                child: Builder(
                  builder: (context) {
                    final text = Theme.of(context).textTheme;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Campus365's own number, as its logo writes it, the same in both languages.
                        BubbleField(writeBubbles('365', width: 26), margin: 1, marks: true, animate: true),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, AppSpacing.md, 20, 0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Semantics(header: true, child: Text(l10n.signInTitle, style: text.displaySmall)),
                              Text(l10n.signInSubtitle, style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w500)),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(20, 24, 20, 24 + MediaQuery.paddingOf(context).bottom),
                    // Leaving the screen (the demo, a failed attempt) must not offer to save what was typed: only a
                    // successful sign-in commits the autofill context (found on the phone, F030).
                    child: AutofillGroup(
                      onDisposeAction: AutofillContextAction.cancel,
                      child: Form(
                        key: _form,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (message != null) ...[
                              Notice(message: message, isError: _failure != null),
                              // Campus365 doesn't say why it refused: an unconfirmed new account may be one reason.
                              if (_failure == _Failure.invalidCredentials)
                                TextButton(
                                  key: const Key('confirm-email'),
                                  onPressed: locked ? null : () => _open(Routes.confirmEmail),
                                  child: Text(l10n.confirmEmailLink, textAlign: TextAlign.center),
                                ),
                              const SizedBox(height: AppSpacing.md),
                            ],
                            EmailField(controller: _email, enabled: !locked),
                            const SizedBox(height: AppSpacing.md),
                            PasswordField(
                              controller: _password,
                              enabled: !locked,
                              action: TextInputAction.done,
                              onSubmitted: google ? null : _submit,
                            ),
                            Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: TextButton(
                                key: const Key('forgot-password'),
                                onPressed: locked ? null : () => _open(Routes.forgot),
                                child: Text(l10n.forgotPassword),
                              ),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            PillButton(
                              label: l10n.signInButton,
                              loading: _busy,
                              loadingLabel: l10n.signingIn,
                              onPressed: google ? null : _submit,
                            ),
                            const SizedBox(height: AppSpacing.md),
                            // Where the password goes, under the button that sends it (F091).
                            Text(
                              l10n.signInPrivacy,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall?.copyWith(color: BrandColors.of(context).muted),
                            ),
                            if (ref.watch(appConfigProvider).studyRoomId.isNotEmpty) ...[
                              const SizedBox(height: AppSpacing.sm),
                              Text(
                                l10n.signInRoom,
                                key: const Key('sign-in-room'),
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodySmall?.copyWith(color: BrandColors.of(context).muted),
                              ),
                            ],
                            GoogleButton(enabled: !_busy),
                            const SizedBox(height: AppSpacing.sm),
                            TextButton(
                              key: const Key('create-account'),
                              onPressed: locked ? null : () => _open(Routes.createAccount),
                              child: Text(l10n.createAccountLink, textAlign: TextAlign.center),
                            ),
                            if (demoMode) ...[
                              const SizedBox(height: AppSpacing.lg),
                              PillButton(
                                key: const ValueKey('try-demo'),
                                label: l10n.tryDemo,
                                tone: PillTone.secondary,
                                onPressed: locked ? null : () => ref.read(sessionProvider.notifier).enterDemo(),
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              Text(
                                l10n.tryDemoNote,
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodySmall?.copyWith(color: BrandColors.of(context).muted),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
