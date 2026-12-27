import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../reminders/presentation/reminder_settings.dart';
import '../../../app/app_info.dart';
import '../../../app/locale.dart';
import '../../../app/routes.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/analytics/crash_consent_widgets.dart';
import '../../../core/analytics/crash_reporting.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/nav_row.dart';
import '../../../core/widgets/segmented_choice.dart';
import '../../../core/api/campus365_api.dart';
import '../../../core/api/course_api.dart';
import '../../../core/auth/session.dart';
import '../../auth/presentation/sign_out_button.dart';
import '../../onboarding/data/target_controller.dart';
import '../../onboarding/presentation/target_screen.dart';
import '../../papers/data/catalog.dart';
import '../data/delete_my_data.dart';

/// Settings (FR-9.1; Redesign 2.0, F099), opened from Profile's gear: the app's language and theme as segments,
/// applied at once and kept on the phone (D-042); the daily reminder and crash reports as switches; the chosen target
/// and a way to change it; sign out (or leave the demo) and delete my course data (FR-9.3, signed in only); the
/// version at the foot. Each group is a card under its heading (D-045). Downloads and About are on Profile.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final language = Localizations.localeOf(context).languageCode;
    return Scaffold(
      // the title in the body: beside the Demo badge at text scale 2.0 an app bar title is cut to a few letters
      appBar: const AppTopBar(title: null),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.xl),
          children: [
            Semantics(
              header: true,
              child: Text(
                l10n.settingsTitle,
                style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            _Group(
              title: l10n.settingsLanguage,
              padded: true,
              child: _Choice<Locale>(
                key: const Key('settings-language'),
                provider: appLocaleProvider,
                options: [
                  SegmentOption(value: null, label: l10n.settingsLanguageSystem),
                  // each language's own name, drawn and read out in that language
                  SegmentOption(
                    value: const Locale('en'),
                    label: l10n.settingsLanguageEnglish,
                    locale: const Locale('en'),
                  ),
                  SegmentOption(
                    value: const Locale('bn'),
                    label: l10n.settingsLanguageBangla,
                    locale: const Locale('bn'),
                  ),
                ],
                save: (ref, value) => ref.read(appLocaleProvider.notifier).set(value),
              ),
            ),
            _Group(
              title: l10n.settingsTheme,
              padded: true,
              child: _Choice<ThemeMode>(
                key: const Key('settings-theme'),
                provider: appThemeModeProvider,
                options: [
                  SegmentOption(value: null, label: l10n.settingsThemeSystem),
                  SegmentOption(value: ThemeMode.light, label: l10n.settingsThemeLight),
                  SegmentOption(value: ThemeMode.dark, label: l10n.settingsThemeDark),
                ],
                save: (ref, value) => ref.read(appThemeModeProvider.notifier).set(value),
              ),
            ),
            _Group(
              title: l10n.settingsPreferences,
              child: Column(
                children: [
                  const ReminderSettings(),
                  if (ref.watch(crashReporterProvider).configured) ...[
                    const Divider(height: 1),
                    const CrashReportsSetting(),
                  ],
                ],
              ),
            ),
            _Group(title: l10n.settingsTarget, child: const _Target()),
            _Group(
              title: l10n.settingsAccount,
              child: const Column(children: [SignOutButton.tile(), _DeleteMyData()]),
            ),
            const SizedBox(height: AppSpacing.xl),
            Text(
              l10n.settingsVersion(localDigits(appVersion, language), localDigits('$appBuild', language)),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: BrandColors.of(context).muted),
            ),
          ],
        ),
      ),
    );
  }
}

/// A heading and its card; [padded] for a control that isn't a list of rows (the segments).
class _Group extends StatelessWidget {
  const _Group({required this.title, required this.child, this.padded = false});

  final String title;
  final Widget child;
  final bool padded;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _Header(title),
      AppCard(
        padding: padded ? const EdgeInsets.all(AppSpacing.md) : const EdgeInsets.symmetric(vertical: AppSpacing.xs),
        child: child,
      ),
    ],
  );
}

class _Header extends StatelessWidget {
  const _Header(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.xs, AppSpacing.xl, AppSpacing.xs, AppSpacing.sm),
      // its own node: beside the card's one row (Account) it would otherwise be read as part of that button
      child: Semantics(
        container: true,
        header: true,
        child: Text(
          text,
          style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary, fontWeight: FontWeight.w800),
        ),
      ),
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
    onChanged: (value) async {
      final messenger = ScaffoldMessenger.of(context);
      try {
        await save(ref, value);
      } on Object {
        // in the language just chosen: read once it has been drawn
        await WidgetsBinding.instance.endOfFrame;
        if (!context.mounted) return;
        messenger.showSnackBar(SnackBar(content: Text(context.l10n.settingsSaveFailed)));
      }
    },
  );
}

/// The chosen course and "Change target" (the picker comes back here after a choice, D-031).
class _Target extends ConsumerWidget {
  const _Target();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final id = ref.watch(targetProvider).value;
    final language = Localizations.localeOf(context).languageCode;
    final List<CourseSummary> courses = ref.watch(targetCoursesProvider).value?.value ?? const [];
    final title = courses.where((course) => course.id == id).firstOrNull?.title.of(language);
    return Column(
      children: [
        if (title != null) ...[NavRow(icon: Icons.school_outlined, title: title), const Divider(height: 1)],
        NavRow(
          icon: Icons.swap_horiz_rounded,
          title: l10n.settingsTargetChange,
          onTap: () => context.push(Routes.target),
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

  Future<bool> _confirm() async {
    final l10n = context.l10n;
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) {
        final scheme = Theme.of(context).colorScheme;
        return AlertDialog(
          scrollable: true,
          // It can't be undone: the danger colour, with an icon and words.
          icon: ExcludeSemantics(
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(color: scheme.errorContainer, shape: BoxShape.circle),
              child: Icon(Icons.delete_forever_rounded, color: scheme.onErrorContainer),
            ),
          ),
          title: Text(l10n.deleteDataTitle),
          content: Text(l10n.deleteDataBody),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(l10n.cancel)),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: FilledButton.styleFrom(backgroundColor: scheme.error, foregroundColor: scheme.onError),
              child: Text(l10n.deleteDataConfirm),
            ),
          ],
        );
      },
    );
    return yes ?? false;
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
          icon: Icons.delete_forever_rounded,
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
