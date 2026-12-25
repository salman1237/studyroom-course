import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../reminders/presentation/reminder_settings.dart';
import '../../downloads/data/downloads_data.dart';
import '../../downloads/presentation/downloads_screen.dart';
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
import '../../../core/api/campus365_api.dart';
import '../../../core/api/course_api.dart';
import '../../../core/auth/session.dart';
import '../../auth/presentation/sign_out_button.dart';
import '../../onboarding/data/target_controller.dart';
import '../../onboarding/presentation/target_screen.dart';
import '../../papers/data/catalog.dart';
import '../data/delete_my_data.dart';

/// Settings (FR-9.1): language and theme, applied at once and kept on the phone (D-042); the chosen target and a way
/// to change it; sign out (or leave the demo); About with the version, the disclaimer, the sources and the open-source
/// licences (the bundled fonts' OFL among them); delete my course data (FR-9.3, signed in only). Each group is a card
/// under its heading (D-045).
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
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
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            _Group(
              title: l10n.settingsLanguage,
              child: _Choice<Locale>(
                provider: appLocaleProvider,
                options: [
                  (null, l10n.settingsLanguageSystem),
                  (const Locale('en'), l10n.settingsLanguageEnglish),
                  (const Locale('bn'), l10n.settingsLanguageBangla),
                ],
                labelLocale: (value) => value, // each language's own name read out in that language
                save: (ref, value) => ref.read(appLocaleProvider.notifier).set(value),
              ),
            ),
            _Group(
              title: l10n.settingsTheme,
              child: _Choice<ThemeMode>(
                provider: appThemeModeProvider,
                options: [
                  (null, l10n.settingsThemeSystem),
                  (ThemeMode.light, l10n.settingsThemeLight),
                  (ThemeMode.dark, l10n.settingsThemeDark),
                ],
                save: (ref, value) => ref.read(appThemeModeProvider.notifier).set(value),
              ),
            ),
            _Group(title: l10n.settingsTarget, child: const _Target()),
            _Group(title: l10n.settingsReminder, child: const ReminderSettings()),
            if (ref.watch(crashReporterProvider).configured)
              _Group(title: l10n.settingsCrashReports, child: const CrashReportsSetting()),
            _Group(title: l10n.settingsStorage, child: const _Downloads()),
            _Group(
              title: l10n.settingsAccount,
              child: const Column(children: [SignOutButton.tile(), _DeleteMyData()]),
            ),
            _Group(title: l10n.settingsAbout, child: const _About()),
          ],
        ),
      ),
    );
  }
}

/// A heading and its card.
class _Group extends StatelessWidget {
  const _Group({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _Header(title),
      AppCard(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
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

/// One of a few values (null: follow the phone), applied when tapped.
class _Choice<T extends Object> extends ConsumerWidget {
  const _Choice({required this.provider, required this.options, required this.save, this.labelLocale});

  final NotifierProvider<SavedChoice<T>, T?> provider;

  /// The language an option's label is written in, when it isn't the app's (a language's own name).
  final Locale? Function(T? value)? labelLocale;
  final List<(T?, String)> options;
  final Future<void> Function(WidgetRef ref, T? value) save;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(provider);
    return RadioGroup<_Option<T>>(
      groupValue: _Option(current),
      onChanged: (option) async {
        if (option == null) return;
        final messenger = ScaffoldMessenger.of(context);
        try {
          await save(ref, option.value);
        } on Object {
          // in the language just chosen: read once it has been drawn
          await WidgetsBinding.instance.endOfFrame;
          if (!context.mounted) return;
          messenger.showSnackBar(SnackBar(content: Text(context.l10n.settingsSaveFailed)));
        }
      },
      child: Column(
        children: [
          for (final (value, label) in options)
            RadioListTile<_Option<T>>(
              value: _Option(value),
              title: Text(label, locale: labelLocale?.call(value)),
            ),
        ],
      ),
    );
  }
}

/// A radio value that can be "none" (a radio group's value can't be null for a selectable option).
@immutable
class _Option<T extends Object> {
  const _Option(this.value);

  final T? value;

  @override
  bool operator ==(Object other) => other is _Option<T> && other.value == value;

  @override
  int get hashCode => value.hashCode;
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
        if (title != null) ListTile(leading: const Icon(Icons.school_outlined), title: Text(title)),
        ListTile(
          leading: const Icon(Icons.swap_horiz),
          title: Text(l10n.settingsTargetChange),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push(Routes.target),
        ),
      ],
    );
  }
}

/// Downloads (FR-3.5, F063): how much the stored papers take, and the screen that deletes them.
class _Downloads extends ConsumerWidget {
  const _Downloads();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final downloads = ref.watch(downloadsProvider).value;
    return ListTile(
      leading: const Icon(Icons.download_done_rounded),
      title: Text(l10n.settingsDownloads),
      subtitle: downloads == null
          ? null
          : Text(l10n.downloadsSummary(downloads.length, sizeText(context, downloads.fold(0, (s, d) => s + d.bytes)))),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.push(Routes.downloads),
    );
  }
}

class _About extends StatelessWidget {
  const _About();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final language = Localizations.localeOf(context).languageCode;
    Widget heading(String text, TextStyle? style) => Semantics(header: true, child: Text(text, style: style));
    final version = l10n.settingsVersion(localDigits(appVersion, language), localDigits('$appBuild', language));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // A node of its own: otherwise its words join the licences row below and are read as part of that button.
        Semantics(
          container: true,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.md, AppSpacing.lg, AppSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                heading(l10n.appTitle, theme.textTheme.titleMedium),
                const SizedBox(height: AppSpacing.xs),
                Text(version),
                const SizedBox(height: AppSpacing.md),
                heading(l10n.settingsDisclaimerTitle, theme.textTheme.titleSmall),
                const SizedBox(height: AppSpacing.xs),
                Text(l10n.settingsDisclaimer),
                const SizedBox(height: AppSpacing.md),
                heading(l10n.settingsSourcesTitle, theme.textTheme.titleSmall),
                const SizedBox(height: AppSpacing.xs),
                Text(l10n.settingsSources),
              ],
            ),
          ),
        ),
        const Divider(height: 1),
        ListTile(
          leading: const Icon(Icons.article_outlined),
          title: Text(l10n.settingsLicences),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => showLicensePage(context: context, applicationName: l10n.appTitle, applicationVersion: version),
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
    return ListTile(
      leading: Icon(Icons.delete_forever_rounded, color: scheme.error),
      title: Text(l10n.settingsDeleteData, style: TextStyle(color: scheme.error)),
      trailing: _busy
          ? SizedBox.square(
              dimension: 24,
              child: CircularProgressIndicator(strokeWidth: 2.5, semanticsLabel: l10n.deleteDataWorking),
            )
          : null,
      enabled: !_busy,
      onTap: _delete,
    );
  }
}
