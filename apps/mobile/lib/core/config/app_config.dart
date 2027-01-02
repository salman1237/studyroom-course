import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Build-time configuration from `--dart-define` (docs/Technical_Requirements.md §4).
class AppConfig {
  const AppConfig({
    required this.courseApiBase,
    required this.c365ApiBase,
    required this.demoMode,
    this.sentryDsn = '',
    this.studyRoomId = '',
  });

  factory AppConfig.fromEnvironment() => const AppConfig(
    courseApiBase: String.fromEnvironment('COURSE_API_BASE', defaultValue: 'http://localhost:8100'),
    c365ApiBase: String.fromEnvironment('C365_API_BASE', defaultValue: 'https://api.campus365.app'),
    demoMode: bool.fromEnvironment('DEMO_MODE'),
    sentryDsn: String.fromEnvironment('SENTRY_DSN'),
    studyRoomId: String.fromEnvironment('C365_ROOM_ID'),
  );

  final String courseApiBase;
  final String c365ApiBase;
  final bool demoMode;

  /// Where crash reports go (F062); empty (the default): none are sent and the student is never asked.
  final String sentryDsn;

  /// The Admission Aid StudyRoom on Campus365 that an account made in this app joins (F128): its id, the code of its
  /// invite link (F131), or both with a comma, tried in that order (F136); empty (the default): none is
  /// joined and nothing is said of it.
  final String studyRoomId;
}

final appConfigProvider = Provider<AppConfig>((ref) => AppConfig.fromEnvironment());
