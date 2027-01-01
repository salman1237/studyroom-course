import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/pill_button.dart';
import '../data/google_sign_in.dart';

/// "Continue with Google" with what it does and why it failed (F064); nothing where it isn't offered.
class GoogleButton extends ConsumerStatefulWidget {
  const GoogleButton({this.enabled = true, super.key});

  /// False while the email sign-in runs.
  final bool enabled;

  @override
  ConsumerState<GoogleButton> createState() => _GoogleButtonState();
}

class _GoogleButtonState extends ConsumerState<GoogleButton> {
  /// It stands under the email form: when an answer arrives, what becomes of it must be seen.
  void _show() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) Scrollable.ensureVisible(context, alignment: 0.5);
  });

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(googleOfferedProvider)) return const SizedBox.shrink();
    ref.listen(googleSignInProvider, (_, next) {
      if (next.phase == GooglePhase.finishing || next.failure != null) _show();
    });
    final l10n = context.l10n;
    final state = ref.watch(googleSignInProvider);
    final failure = switch (state.failure) {
      null => null,
      GoogleFailure.noBrowser => l10n.googleNoBrowser,
      GoogleFailure.cancelled => l10n.googleCancelled,
      GoogleFailure.old => l10n.googleOld,
      GoogleFailure.offline => l10n.signInUnavailable,
      GoogleFailure.busy => l10n.signInServerBusy,
      GoogleFailure.other => l10n.googleFailed(state.code),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: AppSpacing.md),
        if (failure != null) ...[
          Notice(message: failure, isError: state.failure != GoogleFailure.cancelled),
          const SizedBox(height: AppSpacing.md),
        ],
        PillButton(
          key: const Key('google-sign-in'),
          label: l10n.googleButton,
          leading: SvgPicture.asset('assets/brand/google_g.svg', width: 22, height: 22, excludeFromSemantics: true),
          tone: PillTone.secondary,
          loading: state.phase != GooglePhase.idle,
          loadingLabel: state.phase == GooglePhase.finishing ? l10n.googleFinishing : l10n.googleOpening,
          onPressed: widget.enabled ? () => ref.read(googleSignInProvider.notifier).start() : null,
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          l10n.googleNew,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: BrandColors.of(context).muted),
        ),
      ],
    );
  }
}
