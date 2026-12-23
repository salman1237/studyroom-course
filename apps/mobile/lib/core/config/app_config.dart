import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Build-time configuration from `--dart-define` (docs/Technical_Requirements.md §4).
class AppConfig {
  const AppConfig({required this.courseApiBase, required this.c365ApiBase, required this.demoMode});

  factory AppConfig.fromEnvironment() => const AppConfig(
    courseApiBase: String.fromEnvironment('COURSE_API_BASE', defaultValue: 'http://localhost:8100'),
    c365ApiBase: String.fromEnvironment('C365_API_BASE', defaultValue: 'https://betapi.campus365.app'),
    demoMode: bool.fromEnvironment('DEMO_MODE'),
  );

  final String courseApiBase;
  final String c365ApiBase;
  final bool demoMode;
}

final appConfigProvider = Provider<AppConfig>((ref) => AppConfig.fromEnvironment());
