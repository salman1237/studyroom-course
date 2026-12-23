/// Readiness estimate 0–100 (docs/Exam_Engine_Spec.md §6): the same rules and outputs as course-service's
/// `app/domain/readiness.py`, from rules.json `readiness`, checked against the same golden cases.
///
/// readiness = half-up(w_a·A + w_c·C + w_s·S): A = mean percent of the last `last_mocks` mocks, C = coverage percent
/// (as shown: 1 decimal, D-027), S = min(100, minutes in the last 7 days / `minutes_for_full_consistency` × 100).
/// Null until the first mock (shown as "—", never 0). Exact arithmetic, so the app and the server agree on every half.
library;

import 'exact.dart';
import 'grading.dart';

const _weights = ['accuracy', 'coverage', 'consistency'];
const _keys = {'weights', 'last_mocks', 'minutes_for_full_consistency', 'rounding', 'null_until_first_mock'};

int _positiveInt(Object? value, String what) {
  if (value is! int || value < 1) throw GradingError('readiness $what must be a positive integer, got $value');
  return value;
}

Exact _percent(Exact value, String what) {
  if (value.isNegative || value > Exact.hundred) throw GradingError('$what must be 0-100, got $value');
  return value;
}

final class ReadinessRules {
  const ReadinessRules._({
    required this.accuracy,
    required this.coverage,
    required this.consistency,
    required this.lastMocks,
    required this.minutesForFullConsistency,
    required this.nullUntilFirstMock,
  });

  /// From the whole rules.json object (its `readiness` member).
  factory ReadinessRules.fromJson(Map<String, Object?> rules) {
    final data = rules['readiness'];
    if (data is! Map<String, Object?>) throw const GradingError("rules has no 'readiness' object");
    final unknown = data.keys.where((k) => !_keys.contains(k)).toList()..sort();
    if (unknown.isNotEmpty) throw GradingError('readiness has keys this engine does not implement: $unknown');
    if (data['rounding'] != 'half_up') {
      throw GradingError("readiness rounding must be 'half_up', got ${data['rounding']}");
    }
    final weights = data['weights'];
    if (weights is! Map<String, Object?> || weights.length != _weights.length || !_weights.every(weights.containsKey)) {
      throw GradingError('readiness weights must be exactly $_weights, got $weights');
    }
    final w = {for (final k in _weights) k: parseDecimal(weights[k], 'readiness weight $k')};
    if (w.values.any((v) => v.isNegative) || w.values.fold(Exact.zero, (a, b) => a + b) != Exact.one) {
      throw GradingError('readiness weights must be >= 0 and sum to 1, got $weights');
    }
    final nullUntil = data['null_until_first_mock'];
    if (nullUntil is! bool) throw GradingError('readiness null_until_first_mock must be true or false, got $nullUntil');
    return ReadinessRules._(
      accuracy: w['accuracy']!,
      coverage: w['coverage']!,
      consistency: w['consistency']!,
      lastMocks: _positiveInt(data['last_mocks'], 'last_mocks'),
      minutesForFullConsistency: _positiveInt(data['minutes_for_full_consistency'], 'minutes_for_full_consistency'),
      nullUntilFirstMock: nullUntil,
    );
  }

  final Exact accuracy;
  final Exact coverage;
  final Exact consistency;
  final int lastMocks;
  final int minutesForFullConsistency;
  final bool nullUntilFirstMock;
}

/// The estimate, or null before the first mock (when the rules say so).
int? readiness(List<Exact> mockPercentsOldestFirst, Exact coveragePercent, int minutesLast7Days, ReadinessRules rules) {
  if (minutesLast7Days < 0) throw GradingError('minutes_last_7_days must be >= 0, got $minutesLast7Days');
  final mocks = [for (final p in mockPercentsOldestFirst) _percent(p, 'a mock percent')];
  final coverage = _percent(coveragePercent, 'coverage_percent');
  if (mocks.isEmpty && rules.nullUntilFirstMock) return null;
  final last = mocks.length > rules.lastMocks ? mocks.sublist(mocks.length - rules.lastMocks) : mocks;
  final accuracy = last.isEmpty ? Exact.zero : last.fold(Exact.zero, (a, b) => a + b) / Exact.integer(last.length);
  var consistency = Exact.integer(minutesLast7Days * 100) / Exact.integer(rules.minutesForFullConsistency);
  if (consistency > Exact.hundred) consistency = Exact.hundred;
  final value = rules.accuracy * accuracy + rules.coverage * coverage + rules.consistency * consistency;
  return value.halfUp(0).floor().toInt(); // half-up; value is never negative
}
