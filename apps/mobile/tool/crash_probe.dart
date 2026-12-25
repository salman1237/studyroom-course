// Device check for crash reports (F062, D-061), not part of the app. Runs the app's real SentryCrashReporter on an
// Android emulator and sends to scripts/crash_probe_listener.py on this computer, which checks what arrives:
//
//   python3 scripts/crash_probe_listener.py --port 8399 &
//   cd apps/mobile && flutter run --debug -d emulator-5554 -t tool/crash_probe.dart \
//     --dart-define=SENTRY_DSN=http://probe@10.0.2.2:8399/1
//
// Order: an error before consent (must not arrive), a yes, a planted user, tag, breadcrumb and an error message with
// an email, token and phone number (arrives scrubbed), an uncaught error and a Flutter error (arrive), a no, an error
// after it (must not arrive). Debug builds only: plain HTTP to 10.0.2.2 is allowed by the debug network config.
import 'dart:async';
import 'dart:developer' as developer;

import 'package:material_ui/material_ui.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:studyroom_course/core/analytics/crash_reporting.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final status = ValueNotifier('probe running');
  runApp(
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: ValueListenableBuilder(valueListenable: status, builder: (context, value, _) => Text(value)),
        ),
      ),
    ),
  );
  const dsn = String.fromEnvironment('SENTRY_DSN');
  final reporter = SentryCrashReporter(dsn: dsn, environment: 'probe');

  await Sentry.captureException(StateError('probe-0 before consent'));

  await reporter.start();
  await Sentry.configureScope((scope) async {
    await scope.setUser(SentryUser(id: 'probe-uid', email: 'test@example.com', name: 'Probe Student'));
    await scope.setTag('who', 'probe-tag');
  });
  await Sentry.addBreadcrumb(Breadcrumb(message: 'probe breadcrumb'));
  try {
    throw StateError('probe-1 after yes for test@example.com token=probe-token-xyz phone 01712345678');
  } on StateError catch (error, stack) {
    await Sentry.captureException(error, stackTrace: stack);
  }
  unawaited(Future<void>(() => throw StateError('probe-2 uncaught')));
  FlutterError.reportError(FlutterErrorDetails(exception: StateError('probe-3 flutter error')));

  await Future<void>.delayed(const Duration(seconds: 5));
  await reporter.stop();
  await Sentry.captureException(StateError('probe-4 after no'));
  await Future<void>.delayed(const Duration(seconds: 2));
  developer.log('probe done', name: 'crash_probe');
  status.value = 'probe done';
}
