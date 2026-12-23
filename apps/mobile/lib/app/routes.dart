/// Route paths (docs/Mobile_Guidelines.md §3).
abstract final class Routes {
  /// Shown while the stored token is checked at launch (FR-1.3).
  static const String launch = '/launch';
  static const String signIn = '/signin';

  /// Choose university → unit → language (FR-2.1): first run, and from Settings.
  static const String target = '/target';
  static const String home = '/';
  static const String papers = '/papers';
  static const String practice = '/practice';
  static const String progress = '/progress';

  /// A running exam (F038 adds the screen; Course home offers it once F037 stores running exams).
  static String exam(String attemptId) => '/exam/$attemptId';
}
