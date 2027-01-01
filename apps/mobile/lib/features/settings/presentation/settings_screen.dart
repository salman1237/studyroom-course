import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_info.dart';
import '../../../app/locale.dart';
import '../../../app/routes.dart';
import '../../../app/theme/icons.dart';
import '../../../app/theme/sheet.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/analytics/crash_consent_widgets.dart';
import '../../../core/analytics/crash_reporting.dart';
import '../../../core/api/campus365_api.dart';
import '../../../core/api/course_api.dart';
import '../../../core/auth/session.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/ask_sheet.dart';
import '../../../core/widgets/nav_row.dart';
import '../../../core/widgets/page_top.dart';
import '../../../core/widgets/segmented_choice.dart';
import '../../reminders/presentation/reminder_settings.dart';
import '../data/delete_my_data.dart';

/// Settings (FR-9.1; Redesign 3.0, F109), opened from Profile's gear: the colour of the student's sheet, the app's
/// language and light, applied at once and kept on the phone (D-042); the daily reminder and crash reports as
/// switches; delete my course data (FR-9.3, signed in only); the version at the foot. The target, downloads, about and
/// sign out are on Profile.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final language = Localizations.localeOf(context).languageCode;
    Widget heading(String title) => Padding(
      padding: const EdgeInsets.only(top: 28, bottom: AppSpacing.md),
      child: Semantics(container: true, header: true, child: Text(title, style: text.titleLarge)),
    );
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            PageTop(
              title: l10n.settingsTitle,
              onBack: () => context.canPop() ? context.pop() : context.go(Routes.profile),
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.paddingOf(context).bottom + AppSpacing.xl),
                children: [
                  const SizedBox(height: AppSpacing.sm),
                  Semantics(container: true, header: true, child: Text(l10n.settingsSheet, style: text.titleLarge)),
                  const SizedBox(height: AppSpacing.md),
                  const _SheetChoice(),
                  heading(l10n.settingsLanguage),
                  _Choice<Locale>(
                    key: const Key('settings-language'),
                    provider: appLocaleProvider,
                    options: [
                      SegmentOption(value: null, label: l10n.settingsLanguageSystem),
                      // each language's own name, drawn and read out in that language
                      SegmentOption(
                        value: const Locale('bn'),
                        label: l10n.settingsLanguageBangla,
                        locale: const Locale('bn'),
                      ),
                      SegmentOption(
                        value: const Locale('en'),
                        label: l10n.settingsLanguageEnglish,
                        locale: const Locale('en'),
                      ),
                    ],
                    save: (ref, value) => ref.read(appLocaleProvider.notifier).set(value),
                  ),
                  heading(l10n.settingsTheme),
                  _Choice<ThemeMode>(
                    key: const Key('settings-theme'),
                    provider: appThemeModeProvider,
                    options: [
                      SegmentOption(value: null, label: l10n.settingsThemeSystem),
                      SegmentOption(value: ThemeMode.light, label: l10n.settingsThemeLight),
                      SegmentOption(value: ThemeMode.dark, label: l10n.settingsThemeDark),
                    ],
                    save: (ref, value) => ref.read(appThemeModeProvider.notifier).set(value),
                  ),
                  const SizedBox(height: 20),
                  const ReminderSettings(),
                  if (ref.watch(crashReporterProvider).configured) ...[
                    const Divider(height: 1),
                    const CrashReportsSetting(),
                  ],
                  const _ChangePassword(),
                  const _DeleteMyData(),
                  const _DeleteAccount(),
                  const SizedBox(height: AppSpacing.xl),
                  Text(
                    l10n.settingsVersion(localDigits(appVersion, language), localDigits('$appBuild', language)),
                    textAlign: TextAlign.center,
                    style: text.bodySmall?.copyWith(color: BrandColors.of(context).muted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Says that a choice applied but couldn't be saved, in the language just chosen: read once it has been drawn.
Future<void> _saveOrSay(BuildContext context, Future<void> Function() save) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await save();
  } on Object {
    await WidgetsBinding.instance.endOfFrame;
    if (!context.mounted) return;
    messenger.showSnackBar(SnackBar(content: Text(context.l10n.settingsSaveFailed)));
  }
}

/// The five sheets as large bubbles, the chosen one ringed with a check; applied when tapped.
class _SheetChoice extends ConsumerWidget {
  const _SheetChoice();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final brand = BrandColors.of(context);
    final chosen = ref.watch(appSheetColorProvider) ?? SheetColor.pencil;
    return LayoutBuilder(
      builder: (context, constraints) {
        // Five across; fewer when the names need more room.
        final grow = MediaQuery.textScalerOf(context).scale(1);
        final width = (constraints.maxWidth / 5).clamp(64 * grow.clamp(1.0, 2.0), 400.0);
        return Wrap(
          key: const Key('settings-sheet'),
          runSpacing: AppSpacing.md,
          children: [
            for (final sheet in SheetColor.values)
              () {
                final on = sheet == chosen;
                final name = switch (sheet) {
                  SheetColor.pencil => l10n.settingsSheetPencil,
                  SheetColor.rose => l10n.settingsSheetRose,
                  SheetColor.mint => l10n.settingsSheetMint,
                  SheetColor.sky => l10n.settingsSheetSky,
                  SheetColor.coral => l10n.settingsSheetCoral,
                };
                void choose() => _saveOrSay(context, () => ref.read(appSheetColorProvider.notifier).set(sheet));
                return SizedBox(
                  width: width - 0.01, // five of them never round up past the row
                  child: Semantics(
                    key: ValueKey('sheet-${sheet.name}'),
                    container: true,
                    inMutuallyExclusiveGroup: true,
                    checked: on,
                    label: name,
                    onTap: choose,
                    excludeSemantics: true,
                    child: InkResponse(
                      onTap: choose,
                      child: Column(
                        children: [
                          Container(
                            width: 64,
                            height: 64,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: on ? brand.ink : Colors.transparent, width: 3),
                            ),
                            padding: const EdgeInsets.all(3),
                            child: DecoratedBox(
                              decoration: BoxDecoration(shape: BoxShape.circle, color: sheet.color),
                              child: on ? const Icon(AppIcons.check, color: SheetPalette.onSheet) : null,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(name, textAlign: TextAlign.center, style: Theme.of(context).textTheme.labelMedium),
                        ],
                      ),
                    ),
                  ),
                );
              }(),
          ],
        );
      },
    );
  }
}

/// One of a few values (null: follow the phone) as segments, applied when tapped. A value that can't be saved still
/// applies, and a snack bar says so.
class _Choice<T extends Object> extends ConsumerWidget {
  const _Choice({required this.provider, required this.options, required this.save, super.key});

  final NotifierProvider<SavedChoice<T>, T?> provider;
  final List<SegmentOption<T?>> options;
  final Future<void> Function(WidgetRef ref, T? value) save;

  @override
  Widget build(BuildContext context, WidgetRef ref) => SegmentedChoice<T?>(
    options: options,
    selected: ref.watch(provider),
    onChanged: (value) => _saveOrSay(context, () => save(ref, value)),
  );
}

/// To the page that changes the Campus365 password (F117). Only for a signed-in student: the demo has no account.
class _ChangePassword extends ConsumerWidget {
  const _ChangePassword();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider).value;
    if (session is! SignedIn) return const SizedBox.shrink();
    final l10n = context.l10n;
    return Column(
      children: [
        const Divider(height: 1),
        NavRow(
          key: const Key('change-password'),
          icon: AppIcons.lock,
          title: session.user?.hasPassword ?? true ? l10n.changePasswordTitle : l10n.setPasswordTitle,
          onTap: () => context.push(Routes.newPasswordPage),
        ),
      ],
    );
  }
}

/// To the page that deletes the account (F119, Google Play's rule for apps in which accounts are made). Only for a
/// signed-in student.
class _DeleteAccount extends ConsumerWidget {
  const _DeleteAccount();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(sessionProvider).value is! SignedIn) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        const Divider(height: 1),
        NavRow(
          key: const Key('delete-account'),
          icon: AppIcons.person,
          iconColor: scheme.error,
          tint: scheme.errorContainer,
          title: context.l10n.deleteAccountRow,
          titleColor: scheme.error,
          onTap: () => context.push(Routes.deleteAccount),
        ),
      ],
    );
  }
}

/// Delete my course data (FR-9.3, F060): asks first (it can't be undone), then deletes on course-service and on this
/// phone. Only for a signed-in student: the demo keeps nothing on a server. The outcome is told in a snack bar.
class _DeleteMyData extends ConsumerStatefulWidget {
  const _DeleteMyData();

  @override
  ConsumerState<_DeleteMyData> createState() => _DeleteMyDataState();
}

class _DeleteMyDataState extends ConsumerState<_DeleteMyData> {
  bool _busy = false;

  Future<void> _delete() async {
    if (_busy || !await _confirm() || !mounted) return;
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    String message;
    try {
      await ref.read(deleteMyDataProvider).run();
      message = l10n.deleteDataDone;
    } on CourseApiUnauthorized {
      message = l10n.deleteDataSignedOut; // the session has ended (or wasn't there): sign in again
    } on CourseApiUnavailable {
      message = l10n.deleteDataOffline; // nothing was deleted anywhere
    } on Campus365Unavailable {
      message = l10n.deleteDataNoCampus365; // the refresh couldn't reach Campus365: nothing was deleted
    } on CourseApiException {
      message = l10n.deleteDataRefused; // e.g. an older server without the route: nothing was deleted
    } on Object {
      message = l10n.deleteDataPhoneFailed; // the server deleted; the phone couldn't be cleared
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<bool> _confirm() {
    final l10n = context.l10n;
    return askBefore(
      context,
      title: l10n.deleteDataTitle,
      body: l10n.deleteDataBody,
      yes: l10n.deleteDataConfirm,
      no: l10n.deleteDataKeep,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (ref.watch(sessionProvider).value is! SignedIn) return const SizedBox.shrink();
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        const Divider(height: 1),
        NavRow(
          icon: AppIcons.delete,
          iconColor: scheme.error,
          tint: scheme.errorContainer,
          title: l10n.settingsDeleteData,
          titleColor: scheme.error,
          trailing: _busy
              ? SizedBox.square(
                  dimension: 24,
                  child: CircularProgressIndicator(strokeWidth: 2.5, semanticsLabel: l10n.deleteDataWorking),
                )
              : null,
          onTap: _busy ? null : _delete,
        ),
      ],
    );
  }
}
