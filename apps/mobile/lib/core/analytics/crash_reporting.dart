import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import '../config/app_config.dart';
import '../db/app_database.dart';
import 'crash_scrub.dart';

/// Sends crash reports (FR-18, F062, Q-31): Sentry, crash reports only, never analytics. Off until the student says
/// yes ([CrashConsent]); a build without a DSN ([configured] false) never sends anything and never asks.
abstract interface class CrashReporter {
  /// This build has somewhere to send reports (`--dart-define=SENTRY_DSN=…`).
  bool get configured;

  /// Starts reporting the app's errors. Safe to call twice.
  Future<void> start();

  /// Stops reporting; nothing more is sent.
  Future<void> stop();
}

/// Applies the privacy settings (D-061) to Sentry's [options]: crash reports of the app's own (Dart) errors only,
/// every one rebuilt by [scrubEvent]; no user, breadcrumbs, sessions, performance traces, logs, metrics, feedback,
/// screenshots, view hierarchy or replays. The native Android SDK is started because it is what delivers the reports
/// on a phone, but only as a forwarder: its own crash and ANR handlers are off here, and its NDK, app-hang and
/// historical-ANR collectors are off in AndroidManifest.xml (a crash inside Android code is not reported).
void configureCrashOptions(SentryFlutterOptions options, {required String dsn, required String environment}) {
  options
    ..dsn = dsn
    ..environment = environment
    ..sendDefaultPii = false
    ..enableNativeCrashHandling = false
    ..anrEnabled = false
    ..enableTombstone = false
    ..enableAppHangTracking = false
    ..enableWatchdogTerminationTracking = false
    ..enableAutoSessionTracking = false
    ..maxBreadcrumbs = 0
    ..enableAutoNativeBreadcrumbs = false
    ..enableUserInteractionBreadcrumbs = false
    ..enablePrintBreadcrumbs = false
    ..enableUserInteractionTracing = false
    ..enableAutoPerformanceTracing = false
    ..enableFramesTracking = false
    ..enableNdkScopeSync = false
    ..enableScopeSync = false
    ..tracesSampleRate = null
    ..attachScreenshot = false
    ..attachViewHierarchy = false
    ..attachThreads = false
    ..attachStacktrace = true
    ..reportPackages = false
    ..sendClientReports = false
    ..beforeBreadcrumb = ((breadcrumb, hint) => null)
    ..beforeSend = ((event, hint) => scrubEvent(event))
    ..beforeSendTransaction = ((transaction, hint) => null)
    ..beforeSendFeedback = ((event, hint) => null)
    ..beforeSendLog = ((log, hint) => null)
    ..beforeSendMetric = ((metric, hint) => null);
}

/// Starts Sentry with an options callback ([SentryFlutter.init]).
typedef CrashInit = Future<void> Function(FlutterOptionsConfiguration configure);

/// [CrashReporter] on Sentry. Starts and stops run one after the other, and each ends at the latest wish: a no while
/// Sentry is still starting closes it as soon as it has started.
class SentryCrashReporter implements CrashReporter {
  SentryCrashReporter({required this.dsn, required this.environment, CrashInit? init, Future<void> Function()? close})
    : _init = init ?? SentryFlutter.init,
      _close = close ?? Sentry.close;

  final String dsn;
  final String environment;
  final CrashInit _init;
  final Future<void> Function() _close;

  bool _wanted = false;
  bool _running = false;
  Future<void> _queue = Future.value();

  @override
  bool get configured => dsn.isNotEmpty;

  @override
  Future<void> start() {
    if (!configured) return Future.value();
    _wanted = true;
    return _apply();
  }

  @override
  Future<void> stop() {
    _wanted = false;
    return _apply();
  }

  Future<void> _apply() => _queue = _queue.then((_) async {
    if (_wanted && !_running) {
      try {
        await _init((options) => configureCrashOptions(options, dsn: dsn, environment: environment));
        _running = true;
      } on Object {
        // not started: a later yes tries again
      }
    } else if (!_wanted && _running) {
      _running = false;
      try {
        await _close();
      } on Object {
        // closing failed: nothing more to do
      }
    }
  });
}

final crashReporterProvider = Provider<CrashReporter>((ref) {
  final config = ref.watch(appConfigProvider);
  return SentryCrashReporter(dsn: config.sentryDsn, environment: config.demoMode ? 'demo' : 'production');
});

/// The student's answer to "send crash reports?" on this phone: true, false, or null when not asked yet (and then
/// nothing is sent). A setting of the phone, kept at sign-out like the theme. Saying yes starts [CrashReporter];
/// saying no stops it.
class CrashConsent extends AsyncNotifier<bool?> {
  AppDatabase get _db => ref.read(appDatabaseProvider);
  CrashReporter get _reporter => ref.read(crashReporterProvider);

  @override
  Future<bool?> build() async {
    final String? saved;
    try {
      saved = await _db.preference(Preference.crashReports);
    } on Object {
      return null; // unreadable: not asked, nothing sent
    }
    final consent = switch (saved) {
      'on' => true,
      'off' => false,
      _ => null,
    };
    if (consent ?? false) unawaited(_reporter.start());
    return consent;
  }

  /// Saves the answer, then starts or stops reporting. Throws when it can't be saved (then nothing changes).
  Future<void> set({required bool on}) async {
    await _db.setPreference(Preference.crashReports, on ? 'on' : 'off');
    state = AsyncData(on);
    await (on ? _reporter.start() : _reporter.stop());
  }
}

final crashConsentProvider = AsyncNotifierProvider<CrashConsent, bool?>(CrashConsent.new, retry: (_, _) => null);
