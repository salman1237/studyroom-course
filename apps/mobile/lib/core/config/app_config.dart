import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Build-time configuration from `--dart-define` (docs/Technical_Requirements.md §4).
class AppConfig {
  const AppConfig({
    required this.courseApiBase,
    required this.c365ApiBase,
    required this.demoMode,
    this.sentryDsn = '',
  });

  factory AppConfig.fromEnvironment() => const AppConfig(
    courseApiBase: String.fromEnvironment('COURSE_API_BASE', defaultValue: 'http://localhost:8100'),
    c365ApiBase: String.fromEnvironment('C365_API_BASE', defaultValue: 'https://betapi.campus365.app'),
    demoMode: bool.fromEnvironment('DEMO_MODE'),
    sentryDsn: String.fromEnvironment('SENTRY_DSN'),
  );

  final String courseApiBase;
  final String c365ApiBase;
  final bool demoMode;

  /// Where crash reports go (F062); empty (the default): none are sent and the student is never asked.
  final String sentryDsn;
}

final appConfigProvider = Provider<AppConfig>((ref) => AppConfig.fromEnvironment());
