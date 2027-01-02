import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/analytics/crash_reporting.dart';
import '../core/auth/account_preferences.dart';
import '../core/auth/session.dart';
import '../features/auth/data/study_room.dart';
import '../features/bank/data/bank_hand_in.dart';
import '../features/reminders/presentation/reminder_settings.dart';
import '../features/result/data/attempt_sync.dart';
import '../features/result/data/correction_sync.dart';
import '../features/result/data/history_sync.dart';
import '../l10n/generated/app_localizations.dart';
import 'locale.dart';
import 'router.dart';
import 'theme/sheet.dart';
import 'theme/theme.dart';

class App extends ConsumerStatefulWidget {
  const App({super.key});

  @override
  ConsumerState<App> createState() => _AppState();
}

class _AppState extends ConsumerState<App> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Queued attempts go out when the student is signed in (launch or sign-in) and each time the app comes back
    // (FR-5.4, NFR-R3); a submit sends its own, and a failed send retries on its own timer.
    _lifecycle = AppLifecycleListener(onResume: _sync);
    // crash reports start at launch when the student said yes before (F062)
    ref.read(crashConsentProvider);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  /// Queued attempts first, then re-graded ones (F052): a corrected result is only taken for an attempt already sent.
  void _sync() {
    if (ref.read(sessionProvider).value is! SignedIn) return;
    final corrections = ref.read(correctionSyncProvider);
    final history = ref.read(historySyncProvider); // what this phone doesn't have of them (F132)
    unawaited(ref.read(attemptSyncProvider).run().then((_) => corrections.run()).then((_) => history.run()));
    unawaited(ref.read(accountPreferencesProvider).start()); // their choices, with the account (F134)
    ref.read(bankHandInProvider.notifier).retry(); // a practice that waits for its XP (F130)
  }

  @override
  Widget build(BuildContext context) {
    final sheet = ref.watch(appSheetColorProvider) ?? SheetColor.pencil;
    ref.listen(sessionProvider, (previous, next) {
      if (next.value is SignedIn && previous?.value is! SignedIn) _sync();
      if (next.value case SignedIn(:final user?)
          when switch (previous?.value) {
            SignedIn(user: final before) => before?.uid != user.uid,
            _ => true,
          }) {
        unawaited(ref.read(studyRoomProvider).signedIn(user));
      }
    });
    return MaterialApp.router(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      routerConfig: ref.watch(routerProvider),
      theme: themeFor(Brightness.light, sheet),
      darkTheme: themeFor(Brightness.dark, sheet),
      themeMode: ref.watch(appThemeModeProvider) ?? ThemeMode.system,
      locale: ref.watch(appLocaleProvider) ?? defaultLocale,
      supportedLocales: AppLocalizations.supportedLocales,
      // gen-l10n's list: the app's strings plus material_ui's Material/Cupertino/Widgets delegates (D-017).
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      // the daily reminder's words follow the app's language (F059)
      builder: (context, child) => ReminderSync(child: child ?? const SizedBox.shrink()),
      debugShowCheckedModeBanner: false,
    );
  }
}
