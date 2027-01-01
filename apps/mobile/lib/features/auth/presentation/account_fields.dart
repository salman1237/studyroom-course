import 'package:material_ui/material_ui.dart';

import '../../../app/theme/icons.dart';
import '../../../core/api/campus365_api.dart';
import '../../../core/l10n/l10n.dart';

/// An email field with Campus365's own limit (40 characters). Read it trimmed.
class EmailField extends StatelessWidget {
  const EmailField({
    required this.controller,
    required this.enabled,
    this.action = TextInputAction.next,
    this.onSubmitted,
    this.isNew = false,
    super.key,
  });

  final TextEditingController controller;
  final bool enabled;

  /// The email of an account being made. Campus365 signs in by email, so it is what a password manager must save as the
  /// login.
  final bool isNew;
  final TextInputAction action;
  final VoidCallback? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return TextFormField(
      controller: controller,
      enabled: enabled,
      keyboardType: TextInputType.emailAddress,
      textInputAction: action,
      autocorrect: false,
      enableSuggestions: false,
      // never the email hint on a new account: the phone then offers the password saved for the old one (seen on
      // the phone, F116)
      autofillHints: isNew ? const [AutofillHints.newUsername] : const [AutofillHints.username, AutofillHints.email],
      onFieldSubmitted: (_) => onSubmitted?.call(),
      decoration: InputDecoration(labelText: l10n.emailLabel, prefixIcon: const Icon(AppIcons.mail)),
      validator: (value) {
        final email = (value ?? '').trim();
        if (email.isEmpty) return l10n.emailRequired;
        if (email.length > NewAccount.emailMax) return l10n.fieldTooLong(NewAccount.emailMax);
        if (!email.contains('@')) return l10n.emailInvalid;
        return null;
      },
    );
  }
}

/// A password field, hidden until its eye is tapped. Sent as typed, never trimmed. [same] is the field it must repeat, [not] the
/// one it must differ from.
class PasswordField extends StatefulWidget {
  const PasswordField({
    required this.controller,
    required this.enabled,
    this.label,
    this.isNew = false,
    this.checkLength = true,
    this.same,
    this.not,
    this.action = TextInputAction.next,
    this.onSubmitted,
    super.key,
  });

  final TextEditingController controller;
  final bool enabled;

  /// "Password" when null.
  final String? label;

  /// A password being chosen: the phone's password manager may offer one and save it.
  final bool isNew;

  /// False for a field whose length is another field's business: the repeated one.
  final bool checkLength;
  final TextEditingController? same;
  final TextEditingController? not;
  final TextInputAction action;
  final VoidCallback? onSubmitted;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _shown = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return TextFormField(
      controller: widget.controller,
      enabled: widget.enabled,
      obscureText: !_shown,
      autocorrect: false,
      enableSuggestions: false,
      textInputAction: widget.action,
      autofillHints: [if (widget.isNew) AutofillHints.newPassword else AutofillHints.password],
      onFieldSubmitted: (_) => widget.onSubmitted?.call(),
      decoration: InputDecoration(
        labelText: widget.label ?? l10n.passwordLabel,
        prefixIcon: const Icon(AppIcons.lock),
        // the keyboard's "next" goes to the next field, not to the eye
        suffixIcon: ExcludeFocusTraversal(
          child: IconButton(
            icon: Icon(_shown ? AppIcons.visibilityOff : AppIcons.visibility),
            tooltip: _shown ? l10n.hidePassword : l10n.showPassword,
            onPressed: () => setState(() => _shown = !_shown),
          ),
        ),
      ),
      validator: (value) {
        final password = value ?? '';
        if (password.isEmpty) return l10n.passwordRequired;
        final length = password.runes.length;
        if (widget.checkLength && (length < NewAccount.passwordMin || length > NewAccount.passwordMax)) {
          return l10n.passwordLength;
        }
        if (widget.not case final other? when other.text == password) return l10n.passwordSame;
        if (widget.same case final same? when same.text != password) return l10n.passwordsDiffer;
        return null;
      },
    );
  }
}

/// A name or username: required, trimmed by the page that reads it, at most [max] characters.
class NameField extends StatelessWidget {
  const NameField({
    required this.controller,
    required this.enabled,
    required this.label,
    required this.max,
    this.autofill,
    this.isUsername = false,
    super.key,
  });

  final TextEditingController controller;
  final bool enabled;
  final String label;
  final int max;
  final String? autofill;

  /// No capitals and no corrections from the keyboard.
  final bool isUsername;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return TextFormField(
      controller: controller,
      enabled: enabled,
      textInputAction: TextInputAction.next,
      textCapitalization: isUsername ? TextCapitalization.none : TextCapitalization.words,
      autocorrect: false,
      enableSuggestions: !isUsername,
      autofillHints: [?autofill],
      decoration: InputDecoration(labelText: label, prefixIcon: const Icon(AppIcons.person)),
      validator: (value) {
        final text = (value ?? '').trim();
        if (text.isEmpty) return l10n.fieldRequired;
        if (text.runes.length > max) return l10n.fieldTooLong(max);
        return null;
      },
    );
  }
}
