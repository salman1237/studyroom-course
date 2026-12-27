import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/tokens.dart';
import '../l10n/l10n.dart';
import '../widgets/app_card.dart';
import '../widgets/pill_button.dart';
import '../widgets/switch_row.dart';
import 'crash_reporting.dart';

/// Asks "send crash reports?" on Course home from the first launch until the student answers (FR-18, F062). Shown
/// only in a build that can send them; the answer can be changed in Settings ([CrashReportsSetting]).
class CrashConsentCard extends ConsumerStatefulWidget {
  const CrashConsentCard({super.key});

  @override
  ConsumerState<CrashConsentCard> createState() => _CrashConsentCardState();
}

class _CrashConsentCardState extends ConsumerState<CrashConsentCard> {
  bool _busy = false;

  Future<void> _answer({required bool on}) async {
    if (_busy) return;
    final messenger = ScaffoldMessenger.of(context);
    final failed = context.l10n.crashConsentFailed;
    setState(() => _busy = true);
    try {
      await ref.read(crashConsentProvider.notifier).set(on: on);
    } on Object {
      messenger.showSnackBar(SnackBar(content: Text(failed)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(crashReporterProvider).configured) return const SizedBox.shrink();
    final consent = ref.watch(crashConsentProvider);
    // not read yet, or already answered: nothing to ask
    if (consent is! AsyncData<bool?> || consent.value != null) return const SizedBox.shrink();
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final muted = BrandColors.of(context).muted;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: AppCard(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                l10n.crashConsentTitle,
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(l10n.crashConsentBody, style: theme.textTheme.bodyMedium?.copyWith(color: muted)),
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                PillButton(
                  label: l10n.crashConsentYes,
                  expand: false,
                  onPressed: _busy ? null : () => _answer(on: true),
                ),
                PillButton(
                  label: l10n.crashConsentNo,
                  expand: false,
                  tone: PillTone.secondary,
                  onPressed: _busy ? null : () => _answer(on: false),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Settings → Crash reports (F062): the same answer as [CrashConsentCard], on or off. Absent from a build that can't
/// send them.
class CrashReportsSetting extends ConsumerStatefulWidget {
  const CrashReportsSetting({super.key});

  @override
  ConsumerState<CrashReportsSetting> createState() => _CrashReportsSettingState();
}

class _CrashReportsSettingState extends ConsumerState<CrashReportsSetting> {
  bool _busy = false;

  Future<void> _set({required bool on}) async {
    if (_busy) return;
    final messenger = ScaffoldMessenger.of(context);
    final failed = context.l10n.crashConsentFailed;
    setState(() => _busy = true);
    try {
      await ref.read(crashConsentProvider.notifier).set(on: on);
    } on Object {
      messenger.showSnackBar(SnackBar(content: Text(failed)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final on = ref.watch(crashConsentProvider).value ?? false;
    return SwitchRow(
      key: const Key('crash-reports-switch'),
      title: l10n.settingsCrashReportsSwitch,
      hint: l10n.settingsCrashReportsHelp,
      value: on,
      onChanged: _busy ? null : (value) => _set(on: value),
    );
  }
}
