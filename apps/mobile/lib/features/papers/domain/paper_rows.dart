/// One row of the Past papers list (FR-3.1, FR-3.2). Pure Dart.
library;

import '../../../domain/exact.dart';
import '../../course_home/domain/home.dart';
import '../data/catalog.dart';

class PaperRow {
  const PaperRow({required this.set, required this.best, required this.storedRelease});

  final SetSummary set;

  /// The best stored percent of this set's mocks, or null when it has none.
  final Exact? best;

  /// The release saved on this phone, or null when it is not downloaded.
  final String? storedRelease;

  bool get downloaded => storedRelease != null;

  /// The saved copy is an older release than the one listed: a newer version downloads when the paper is opened.
  bool get updated => storedRelease != null && storedRelease != set.release;

  /// The negative marking as an exact value (served as a decimal string, never read as a double); null if unreadable.
  Exact? get negativeMarking => Exact.tryParse(set.negativeMarking);
}

/// The rows in course-service order (newest first).
List<PaperRow> paperRows(List<SetSummary> sets, Map<String, String> stored, List<MockRecord> mocks) {
  final best = <String, Exact>{};
  for (final m in mocks) {
    final seen = best[m.noteCode];
    if (seen == null || m.percent > seen) best[m.noteCode] = m.percent;
  }
  return [for (final s in sets) PaperRow(set: s, best: best[s.noteCode], storedRelease: stored[s.noteCode])];
}
