import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/icons.dart';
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
                              const SizedBox(height: AppSpacing.md),
                            ],
                            TextFormField(
                              controller: _email,
                              enabled: !_busy,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              autocorrect: false,
                              enableSuggestions: false,
                              autofillHints: const [AutofillHints.email],
                              decoration: InputDecoration(
                                labelText: l10n.emailLabel,
                                prefixIcon: const Icon(AppIcons.mail),
                              ),
                              validator: (value) {
                                final email = (value ?? '').trim();
                                if (email.isEmpty) return l10n.emailRequired;
                                if (email.length > 40 || !email.contains('@')) return l10n.emailInvalid;
                                return null;
                              },
                            ),
                            const SizedBox(height: AppSpacing.md),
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
                                prefixIcon: const Icon(AppIcons.lock),
                                suffixIcon: IconButton(
                                  icon: Icon(_showPassword ? AppIcons.visibilityOff : AppIcons.visibility),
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
                            const SizedBox(height: AppSpacing.lg),
                            PillButton(
                              label: l10n.signInButton,
                              loading: _busy,
                              loadingLabel: l10n.signingIn,
                              onPressed: _submit,
                            ),
                            const SizedBox(height: AppSpacing.md),
                            // Where the password goes, under the button that sends it (F091).
                            Text(
                              l10n.signInPrivacy,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall?.copyWith(color: BrandColors.of(context).muted),
                            ),
                            if (demoMode) ...[
                              const SizedBox(height: 28),
                              PillButton(
                                key: const ValueKey('try-demo'),
                                label: l10n.tryDemo,
                                tone: PillTone.secondary,
                                onPressed: _busy ? null : () => ref.read(sessionProvider.notifier).enterDemo(),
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
