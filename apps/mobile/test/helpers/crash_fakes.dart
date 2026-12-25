import 'package:studyroom_course/core/analytics/crash_reporting.dart';

/// A [CrashReporter] that records starts and stops instead of calling Sentry.
class FakeCrashReporter implements CrashReporter {
  FakeCrashReporter({this.configured = true});

  @override
  final bool configured;

  int starts = 0;
  int stops = 0;

  /// Started and not stopped since.
  bool get running => starts > stops;

  @override
  Future<void> start() async => starts++;

  @override
  Future<void> stop() async => stops++;
}
