import 'package:material_ui/material_ui.dart';

/// Reduce Motion (Android "Remove animations"): every animation in the app goes through here, and with the setting
/// on it takes no time, so nothing moves (D-045).
abstract final class AppMotion {
  static bool reduced(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// [duration], or no time at all when the student asked the phone for less motion.
  static Duration of(BuildContext context, Duration duration) => reduced(context) ? Duration.zero : duration;
}
