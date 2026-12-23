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

/// The rows in course-service order (newest first). A paper's best is the percent of its attempt with the highest
/// mark, the latest on a tie, as course-service picks it (marks differ from percents across releases with another
/// number of scored questions).
List<PaperRow> paperRows(List<SetSummary> sets, Map<String, String> stored, List<MockRecord> mocks) {
  final ordered = [...mocks]
    ..sort((a, b) {
      final at = a.submittedAt.compareTo(b.submittedAt);
      return at != 0 ? at : a.attemptId.compareTo(b.attemptId);
    });
  final best = <String, MockRecord>{};
  for (final m in ordered) {
    final seen = best[m.noteCode];
    if (seen == null) {
      best[m.noteCode] = m;
      continue;
    }
    final (mine, theirs) = (m.mark, seen.mark);
    final notWorse = mine != null && theirs != null ? !(mine < theirs) : !(m.percent < seen.percent);
    if (notWorse) best[m.noteCode] = m; // later and as good: the latest wins a tie
  }
  return [for (final s in sets) PaperRow(set: s, best: best[s.noteCode]?.percent, storedRelease: stored[s.noteCode])];
}
