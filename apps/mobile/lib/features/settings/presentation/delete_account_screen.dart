import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/campus365_api.dart';
import '../../../core/api/course_api.dart';
import '../../../core/auth/session.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/pill_button.dart';
import '../../auth/presentation/account_page.dart';
import '../data/delete_account.dart';

/// Delete my account (F119), from Settings: what goes at once, what Campus365 deletes after that, and the username typed
/// to confirm. Afterwards the student is signed out and told so on the sign-in page.
class DeleteAccountScreen extends ConsumerStatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  ConsumerState<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends ConsumerState<DeleteAccountScreen> {
  final _typed = TextEditingController();
  final _notice = GlobalKey();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _typed.addListener(() => setState(() {})); // the button follows what is typed
  }

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    if (_busy) return;
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context); // it outlives this page, which closes when the session ends
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    String? told;
    try {
      await ref.read(deleteAccountProvider).run();
      told = l10n.deleteAccountDone;
    } on PhoneNotCleared {
      told = l10n.deleteAccountPhoneFailed;
    } on CourseApiUnauthorized {
      told = l10n.deleteAccountSignedOut; // the router is at sign-in already
    } on CourseApiUnavailable catch (e) {
      // course-service's own 503 means that nothing was deleted or asked for; no answer, or a proxy's 502, can mean either
      error = e.status == 503 ? l10n.deleteAccountBusy : l10n.deleteAccountOffline;
    } on Campus365Unavailable {
      error = l10n.deleteAccountNoCampus365;
    } on Object {
      error = l10n.deleteAccountRefused;
    }
    if (told != null) {
      messenger.showSnackBar(SnackBar(content: Text(told), duration: const Duration(seconds: 10)));
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _error = error;
      });
      if (error != null) {
        // it stands over the field, the student is at the button under it
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final notice = _notice.currentContext;
          if (notice != null && notice.mounted) Scrollable.ensureVisible(notice);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final session = ref.watch(sessionProvider).value;
    final username = session is SignedIn ? session.user?.username.trim() ?? '' : '';
    final word = username.isEmpty ? 'DELETE' : username; // no name when Campus365 wasn't reached at launch
    Widget part(String title, String body) => Padding(
      padding: const EdgeInsets.only(top: AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(header: true, child: Text(title, style: text.titleMedium)),
          const SizedBox(height: AppSpacing.xs),
          Text(body, style: text.bodyLarge),
        ],
      ),
    );
    return AccountPage(
      title: l10n.deleteAccountRow,
      fallback: Routes.settings,
      busy: _busy,
      children: [
        Text(l10n.deleteAccountIntro, style: text.bodyLarge),
        part(l10n.deleteAccountNowTitle, l10n.deleteAccountNowBody),
        part(l10n.deleteAccountLaterTitle, l10n.deleteAccountLaterBody),
        const SizedBox(height: AppSpacing.lg),
        Text(l10n.deleteAccountOnlyData, style: text.bodyMedium?.copyWith(color: BrandColors.of(context).muted)),
        const SizedBox(height: AppSpacing.xl),
        if (_error case final error?) ...[
          Notice(key: _notice, message: error, isError: true),
          const SizedBox(height: AppSpacing.md),
        ],
        Text(l10n.deleteAccountType(word), style: text.titleMedium),
        const SizedBox(height: AppSpacing.sm),
        Semantics(
          label: l10n.deleteAccountType(word),
          child: TextField(
            key: const Key('delete-account-word'),
            controller: _typed,
            enabled: !_busy,
            autocorrect: false,
            enableSuggestions: false,
            autofillHints: null,
            decoration: const InputDecoration(),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        PillButton(
          label: l10n.deleteAccountButton,
          tone: PillTone.danger,
          loading: _busy,
          loadingLabel: l10n.deleteAccountWorking,
          onPressed: _typed.text.trim() == word ? _delete : null,
        ),
      ],
    );
  }
}
