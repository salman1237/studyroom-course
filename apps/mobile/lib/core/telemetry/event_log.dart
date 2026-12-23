import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Named events with opaque ids only (Rule B2: never an email, name, token or a student's answers), e.g.
/// `grade_mismatch` with the attempt id, set and release (Architecture §4).
abstract interface class EventLog {
  void event(String name, Map<String, String> ids);
}

/// The device log (no analytics service in phase D).
class DeveloperEventLog implements EventLog {
  const DeveloperEventLog();

  @override
  void event(String name, Map<String, String> ids) =>
      developer.log(name, name: 'studyroom', error: ids.isEmpty ? null : ids.toString());
}

final eventLogProvider = Provider<EventLog>((ref) => const DeveloperEventLog());
