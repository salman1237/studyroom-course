import 'package:flutter/services.dart';

import '../../domain/timer.dart';

/// The phone's clocks for the exam timer: the wall clock, a stopwatch for this run, and Android's boot clock
/// (`MainActivity.kt`, channel `admissionaid/boot_clock`). Where there is no boot clock (iOS for now, tests) [boot] is
/// null and the timer falls back to the saved value and the wall clock (D-035).
class SystemExamClock implements ExamClock {
  SystemExamClock() : _watch = Stopwatch()..start();

  static const _channel = MethodChannel('admissionaid/boot_clock');
  final Stopwatch _watch;

  @override
  DateTime now() => DateTime.now().toUtc();

  @override
  Duration monotonic() => _watch.elapsed;

  @override
  Future<BootReading?> boot() async {
    try {
      final data = await _channel.invokeMapMethod<String, Object?>('read');
      final boot = data?['boot'];
      final ms = data?['ms'];
      if (boot is! int || boot < 0 || ms is! int || ms < 0) return null;
      return BootReading(boot, Duration(milliseconds: ms));
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}
