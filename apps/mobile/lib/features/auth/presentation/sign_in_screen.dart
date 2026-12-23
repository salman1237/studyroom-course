import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/api/campus365_api.dart';
import '../../../core/auth/session.dart';
import '../../../core/config/app_config.dart';
import '../../../core/l10n/l10n.dart';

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
  bool _showPassword = false;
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

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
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
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              // Leaving the screen (Try the demo, a failed attempt) must not offer to save what was typed: only a
              // successful sign-in commits the autofill context (found on the phone, F030).
              child: AutofillGroup(
                onDisposeAction: AutofillContextAction.cancel,
                child: Form(
                  key: _form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(l10n.appTitle, style: theme.textTheme.headlineSmall, textAlign: TextAlign.center),
                      const SizedBox(height: AppSpacing.sm),
                      Text(l10n.signInSubtitle, style: theme.textTheme.bodyLarge, textAlign: TextAlign.center),
                      const SizedBox(height: AppSpacing.xl),
                      if (message != null) ...[
                        _Notice(message: message, isError: _failure != null),
                        const SizedBox(height: AppSpacing.lg),
                      ],
                      TextFormField(
                        controller: _email,
                        enabled: !_busy,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autocorrect: false,
                        enableSuggestions: false,
                        autofillHints: const [AutofillHints.email],
                        decoration: InputDecoration(labelText: l10n.emailLabel, border: const OutlineInputBorder()),
                        validator: (value) {
                          final email = (value ?? '').trim();
                          if (email.isEmpty) return l10n.emailRequired;
                          if (email.length > 40 || !email.contains('@')) return l10n.emailInvalid;
                          return null;
                        },
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      TextFormField(
                        controller: _password,
                        enabled: !_busy,
                        obscureText: !_showPassword,
                        autocorrect: false,
                        enableSuggestions: false,
                        textInputAction: TextInputAction.done,
                        autofillHints: const [AutofillHints.password],
                        onFieldSubmitted: (_) => _submit(),
                        decoration: InputDecoration(
                          labelText: l10n.passwordLabel,
                          border: const OutlineInputBorder(),
                          suffixIcon: IconButton(
                            icon: Icon(_showPassword ? Icons.visibility_off : Icons.visibility),
                            tooltip: _showPassword ? l10n.hidePassword : l10n.showPassword,
                            onPressed: () => setState(() => _showPassword = !_showPassword),
                          ),
                        ),
                        validator: (value) {
                          final password = value ?? '';
                          if (password.isEmpty) return l10n.passwordRequired;
                          if (password.length < 6 || password.length > 100) return l10n.passwordLength;
                          return null;
                        },
                      ),
                      const SizedBox(height: AppSpacing.xl),
                      FilledButton(
                        onPressed: _busy ? null : _submit,
                        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(AppSizes.minTapTarget)),
                        child: _busy
                            ? Semantics(
                                label: l10n.signingIn,
                                child: const SizedBox.square(
                                  dimension: 20,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                ),
                              )
                            : Text(l10n.signInButton),
                      ),
                      if (demoMode) ...[
                        const SizedBox(height: AppSpacing.xl),
                        Text(l10n.orDivider, style: theme.textTheme.labelLarge, textAlign: TextAlign.center),
                        const SizedBox(height: AppSpacing.md),
                        OutlinedButton(
                          onPressed: _busy ? null : () => ref.read(sessionProvider.notifier).enterDemo(),
                          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(AppSizes.minTapTarget)),
                          child: Text(l10n.tryDemo),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Text(l10n.tryDemoNote, style: theme.textTheme.bodySmall, textAlign: TextAlign.center),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// An error (icon + words, Rule E5) or an information line, read out by screen readers when it appears.
class _Notice extends StatelessWidget {
  const _Notice({required this.message, required this.isError});

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final background = isError ? scheme.errorContainer : scheme.secondaryContainer;
    final foreground = isError ? scheme.onErrorContainer : scheme.onSecondaryContainer;
    return Semantics(
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(AppRadius.sm)),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              Icon(isError ? Icons.error_outline : Icons.info_outline, color: foreground),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(message, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: foreground)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
