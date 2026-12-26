import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/motion.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/campus365_api.dart';
import '../../../core/auth/session.dart';
import '../../../core/config/app_config.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/brand_header.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/rise.dart';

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
  final _scroll = ScrollController();
  bool _scrolled = false;
  bool _busy = false;
  bool _showPassword = false;
  _Failure? _failure;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      final scrolled = _scroll.offset > 0;
      if (scrolled != _scrolled) setState(() => _scrolled = scrolled);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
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
    final insets = MediaQuery.paddingOf(context);
    final bottom = insets.bottom;
    final dark = theme.brightness == Brightness.dark;
    return Scaffold(
      body: Stack(
        children: [
          SingleChildScrollView(
            controller: _scroll,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                BrandHeader(title: l10n.appTitle, subtitle: l10n.signInTagline),
                Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: 480 + insets.left + insets.right),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        AppSpacing.xl + insets.left,
                        AppSpacing.xl + 4,
                        AppSpacing.xl + insets.right,
                        AppSpacing.xl + bottom,
                      ),
                      // Leaving the screen (Try the demo, a failed attempt) must not offer to save what was typed: only a
                      // successful sign-in commits the autofill context (found on the phone, F030).
                      child: AutofillGroup(
                        onDisposeAction: AutofillContextAction.cancel,
                        child: Form(
                          key: _form,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Rise(
                                child: Text(
                                  l10n.signInSubtitle,
                                  style: theme.textTheme.titleLarge!.copyWith(fontWeight: FontWeight.w800),
                                ),
                              ),
                              const SizedBox(height: AppSpacing.lg),
                              if (message != null) ...[
                                Notice(message: message, isError: _failure != null),
                                const SizedBox(height: AppSpacing.lg),
                              ],
                              Rise(
                                delay: Rise.stagger,
                                child: TextFormField(
                                  controller: _email,
                                  enabled: !_busy,
                                  keyboardType: TextInputType.emailAddress,
                                  textInputAction: TextInputAction.next,
                                  autocorrect: false,
                                  enableSuggestions: false,
                                  autofillHints: const [AutofillHints.email],
                                  decoration: InputDecoration(
                                    labelText: l10n.emailLabel,
                                    prefixIcon: const Icon(Icons.mail_outline_rounded),
                                  ),
                                  validator: (value) {
                                    final email = (value ?? '').trim();
                                    if (email.isEmpty) return l10n.emailRequired;
                                    if (email.length > 40 || !email.contains('@')) return l10n.emailInvalid;
                                    return null;
                                  },
                                ),
                              ),
                              const SizedBox(height: AppSpacing.lg),
                              Rise(
                                delay: Rise.stagger * 2,
                                child: TextFormField(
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
                                    prefixIcon: const Icon(Icons.lock_outline_rounded),
                                    suffixIcon: IconButton(
                                      icon: Icon(
                                        _showPassword ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                                      ),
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
                              ),
                              const SizedBox(height: AppSpacing.xl),
                              Rise(
                                delay: Rise.stagger * 3,
                                child: PillButton(
                                  label: l10n.signInButton,
                                  loading: _busy,
                                  loadingLabel: l10n.signingIn,
                                  onPressed: _submit,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.md),
                              // Redesign 2.0 (F091): where the password goes, under the button that sends it.
                              Rise(
                                delay: Rise.stagger * 3,
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                      Icons.verified_user_outlined,
                                      size: 18,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                    const SizedBox(width: AppSpacing.sm),
                                    Expanded(
                                      child: Text(
                                        l10n.signInPrivacy,
                                        style: theme.textTheme.bodySmall!.copyWith(
                                          fontSize: 13,
                                          color: theme.colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (demoMode) ...[
                                const SizedBox(height: AppSpacing.xl),
                                Rise(
                                  delay: Rise.stagger * 4,
                                  child: Row(
                                    children: [
                                      const Expanded(child: Divider()),
                                      Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                                        child: Text(
                                          l10n.orDivider,
                                          style: theme.textTheme.labelLarge!.copyWith(
                                            color: theme.colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ),
                                      const Expanded(child: Divider()),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.lg),
                                Rise(
                                  delay: Rise.stagger * 4,
                                  child: PillButton(
                                    label: l10n.tryDemo,
                                    tone: PillTone.secondary,
                                    icon: Icons.play_circle_outline_rounded,
                                    onPressed: _busy ? null : () => ref.read(sessionProvider.notifier).enterDemo(),
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.sm),
                                Text(
                                  l10n.tryDemoNote,
                                  style: theme.textTheme.bodySmall!.copyWith(fontSize: 13),
                                  textAlign: TextAlign.center,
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
          // Once the form scrolls under the status bar, a strip in the ground colour sits behind it, with icons
          // that read on it (the header's white icons would vanish on the light ground).
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: insets.top,
            child: IgnorePointer(
              child: AnimatedOpacity(
                opacity: _scrolled ? 1 : 0,
                duration: AppMotion.of(context, AppDurations.tap),
                child: AnnotatedRegion<SystemUiOverlayStyle>(
                  value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
                  child: ColoredBox(color: theme.scaffoldBackgroundColor),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
