// F062 (FR-18, Q-31): crash reports through the real Sentry SDK with a capturing transport: only scrubbed reports
// leave the phone, nothing but errors (no breadcrumbs, sessions or traces), and the student's consent decides.
import 'dart:async';
import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:studyroom_course/core/analytics/crash_reporting.dart';
import 'package:studyroom_course/core/config/app_config.dart';
import 'package:studyroom_course/core/db/app_database.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/crash_fakes.dart';

class _CapturingTransport implements Transport {
  final sent = <String>[];

  /// Every envelope item's type (`event`, `transaction`, `log`, `session` …), in the order sent.
  final types = <String>[];

  @override
  Future<SentryId?> send(SentryEnvelope envelope) async {
    final parts = [jsonEncode(envelope.header.toJson())];
    for (final item in envelope.items) {
      types.add(item.header.type);
      parts.add(utf8.decode(await item.dataFactory()));
    }
    sent.add(parts.join('\n'));
    return SentryId.newId();
  }
}

class _BrokenDatabase extends AppDatabase {
  _BrokenDatabase() : super(NativeDatabase.memory());

  @override
  Future<String?> preference(Preference key) => Future.error(StateError('disk'));

  @override
  Future<void> setPreference(Preference key, String value) => Future.error(StateError('disk'));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('configureCrashOptions', () {
    test('crash reports only: no PII, breadcrumbs, sessions, traces, screenshots or native SDK', () {
      final options = SentryFlutterOptions();
      configureCrashOptions(options, dsn: 'https://public@example.com/1', environment: 'production');
      expect(options.dsn, 'https://public@example.com/1');
      expect(options.environment, 'production');
      expect(options.sendDefaultPii, isFalse);
      expect(options.autoInitializeNativeSdk, isTrue, reason: 'on a phone the native SDK delivers the reports');
      expect(options.enableTombstone, isFalse);
      expect(options.enableAppHangTracking, isFalse);
      expect(options.enableNdkScopeSync, isFalse);
      expect(options.enableScopeSync, isFalse);
      expect(options.enableFramesTracking, isFalse);
      expect(options.enablePrintBreadcrumbs, isFalse);
      expect(options.attachThreads, isFalse);
      expect(options.reportPackages, isFalse);
      expect(options.enableNativeCrashHandling, isFalse);
      expect(options.anrEnabled, isFalse);
      expect(options.enableAutoSessionTracking, isFalse);
      expect(options.maxBreadcrumbs, 0);
      expect(options.enableAutoNativeBreadcrumbs, isFalse);
      expect(options.enableUserInteractionBreadcrumbs, isFalse);
      expect(options.enableUserInteractionTracing, isFalse);
      expect(options.enableAutoPerformanceTracing, isFalse);
      expect(options.tracesSampleRate, isNull);
      expect(options.attachScreenshot, isFalse);
      expect(options.attachViewHierarchy, isFalse);
      expect(options.sendClientReports, isFalse);
      expect(options.beforeBreadcrumb!(Breadcrumb(message: 'x'), Hint()), isNull);
      expect(options.beforeSend, isNotNull);
      expect(options.beforeSendTransaction, isNotNull);
      expect(options.beforeSendFeedback!(SentryEvent(), Hint()), isNull);
      expect(options.beforeSendLog, isNotNull);
      expect(options.beforeSendMetric, isNotNull);
    });
  });

  group('through the Sentry SDK', () {
    late _CapturingTransport transport;

    setUp(() async {
      transport = _CapturingTransport();
      await SentryFlutter.init((options) {
        configureCrashOptions(options, dsn: 'https://public@example.com/1', environment: 'production');
        options.transport = transport;
      });
    });

    tearDown(Sentry.close);

    test('an error leaves with its type and stack, and without the student', () async {
      await Sentry.configureScope((scope) async {
        await scope.setUser(SentryUser(id: 'uid-1', email: 'student@example.com', name: 'Test Student'));
        await scope.setTag('who', 'secret-tag');
      });
      await Sentry.addBreadcrumb(Breadcrumb(message: 'picked B on question 7'));
      try {
        throw StateError('sign-in failed for student@example.com with token=test-token-abc');
      } on StateError catch (error, stack) {
        await Sentry.captureException(error, stackTrace: stack);
      }
      final report = transport.sent.single;
      expect(report, contains('StateError'));
      expect(report, contains('crash_reporting_test.dart'));
      for (final secret in [
        'student@example.com',
        'Test Student',
        'uid-1',
        'secret-tag',
        'picked B',
        'test-token-abc',
      ]) {
        expect(report, isNot(contains(secret)), reason: secret);
      }
    });

    test('only the error leaves: no transaction, log, feedback, session or breadcrumb items', () async {
      final span = Sentry.startTransaction('exam', 'ui.load', bindToScope: true);
      await Sentry.addBreadcrumb(Breadcrumb(message: 'opened question 7'));
      // logs are buffered and would leave later; beforeSendLog drops them (asserted in the options test)
      Sentry.logger.info('student opened question 7');
      // ignore: deprecated_member_use
      await Sentry.captureFeedback(SentryFeedback(message: 'student@example.com wrote this'));
      try {
        throw StateError('broken');
      } on StateError catch (error, stack) {
        await Sentry.captureException(error, stackTrace: stack);
      }
      await span.finish();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(transport.types, ['event']);
      expect(transport.sent.single, isNot(contains('question 7')));
      expect(transport.sent.single, isNot(contains('student@example.com')));
    });
  });

  group('CrashConsent', () {
    late FakeCrashReporter reporter;
    late AppDatabase db;

    ProviderContainer container({AppDatabase? database}) {
      final c = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(database ?? db),
          crashReporterProvider.overrideWithValue(reporter),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    setUp(() {
      reporter = FakeCrashReporter();
      db = memoryDatabase();
    });

    test('not asked yet: null, and nothing is started', () async {
      expect(await container().read(crashConsentProvider.future), isNull);
      expect(reporter.starts, 0);
    });

    test('yes is saved and starts reporting; no stops it', () async {
      final c = container();
      await c.read(crashConsentProvider.future);
      await c.read(crashConsentProvider.notifier).set(on: true);
      expect(c.read(crashConsentProvider).value, isTrue);
      expect(await db.preference(Preference.crashReports), 'on');
      expect(reporter.running, isTrue);
      await c.read(crashConsentProvider.notifier).set(on: false);
      expect(c.read(crashConsentProvider).value, isFalse);
      expect(await db.preference(Preference.crashReports), 'off');
      expect(reporter.running, isFalse);
    });

    test('a yes from before starts reporting at launch; a no does not', () async {
      await db.setPreference(Preference.crashReports, 'on');
      expect(await container().read(crashConsentProvider.future), isTrue);
      expect(reporter.starts, 1);

      reporter = FakeCrashReporter();
      await db.setPreference(Preference.crashReports, 'off');
      expect(await container().read(crashConsentProvider.future), isFalse);
      expect(reporter.starts, 0);
    });

    test('an unreadable answer counts as not asked; an unsaved one changes nothing', () async {
      final broken = _BrokenDatabase();
      addTearDown(broken.close);
      final c = container(database: broken);
      expect(await c.read(crashConsentProvider.future), isNull);
      await expectLater(c.read(crashConsentProvider.notifier).set(on: true), throwsStateError);
      expect(c.read(crashConsentProvider).value, isNull);
      expect(reporter.starts, 0);
    });
  });

  group('SentryCrashReporter', () {
    test('a no while Sentry is still starting closes it once it has started', () async {
      final calls = <String>[];
      final started = Completer<void>();
      final reporter = SentryCrashReporter(
        dsn: 'https://public@example.com/1',
        environment: 'demo',
        init: (configure) async {
          calls.add('init');
          await started.future;
        },
        close: () async => calls.add('close'),
      );
      final starting = reporter.start();
      await pumpEventQueue();
      expect(calls, ['init']);
      final stopping = reporter.stop();
      await pumpEventQueue();
      expect(calls, ['init'], reason: 'the no waits for the start to finish');
      started.complete();
      await Future.wait([starting, stopping]);
      expect(calls, ['init', 'close']);
    });

    test('a yes taken back before it ran never starts Sentry', () async {
      final calls = <String>[];
      final reporter = SentryCrashReporter(
        dsn: 'https://public@example.com/1',
        environment: 'demo',
        init: (configure) async => calls.add('init'),
        close: () async => calls.add('close'),
      );
      await Future.wait([reporter.start(), reporter.stop()]);
      expect(calls, isEmpty);
    });

    test('yes, no, yes ends started; a failed start is tried again on the next yes', () async {
      final calls = <String>[];
      var fail = true;
      final reporter = SentryCrashReporter(
        dsn: 'https://public@example.com/1',
        environment: 'demo',
        init: (configure) async {
          calls.add('init');
          if (fail) throw StateError('no');
        },
        close: () async => calls.add('close'),
      );
      await reporter.start();
      expect(calls, ['init']);
      await reporter.stop();
      expect(calls, ['init'], reason: 'never started: nothing to close');
      fail = false;
      await Future.wait([reporter.start(), reporter.stop(), reporter.start()]);
      expect(calls, ['init', 'init']);
      await reporter.stop();
      expect(calls, ['init', 'init', 'close']);
    });

    test('init gets the privacy options', () async {
      SentryFlutterOptions? seen;
      final reporter = SentryCrashReporter(
        dsn: 'https://public@example.com/1',
        environment: 'production',
        init: (configure) async {
          seen = SentryFlutterOptions();
          await configure(seen!);
        },
        close: () async {},
      );
      await reporter.start();
      expect(seen!.dsn, 'https://public@example.com/1');
      expect(seen!.environment, 'production');
      expect(seen!.maxBreadcrumbs, 0);
      expect(seen!.sendDefaultPii, isFalse);
    });

    test('a build without a DSN is not configured and never starts', () async {
      final reporter = SentryCrashReporter(dsn: '', environment: 'demo');
      expect(reporter.configured, isFalse);
      await reporter.start();
      expect(Sentry.isEnabled, isFalse);
    });

    test('the DSN comes from the build (SENTRY_DSN), empty by default', () {
      expect(AppConfig.fromEnvironment().sentryDsn, '');
      final c = ProviderContainer(overrides: [appConfigProvider.overrideWithValue(testConfig)]);
      addTearDown(c.dispose);
      expect(c.read(crashReporterProvider).configured, isFalse);
    });
  });
}
