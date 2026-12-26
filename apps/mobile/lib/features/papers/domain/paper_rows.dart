/// One row of the Past papers list (FR-3.1, FR-3.2), and how the list is searched, filtered and sorted (F093). Pure
/// Dart.
library;

import '../../../domain/exact.dart';
import '../../course_home/domain/home.dart';
import '../data/catalog.dart';

class PaperRow {
  const PaperRow({
    required this.set,
    required this.best,
    required this.storedRelease,
    this.taken = 0,
    this.last,
    this.running = false,
  });

  final SetSummary set;

  /// The best stored percent of this set's mocks, or null when it has none.
  final Exact? best;

  /// The release saved on this phone, or null when it is not downloaded.
  final String? storedRelease;

  /// How many mocks of this set were handed in on this phone (results stored).
  final int taken;

  /// The latest mock of this set handed in, or null when none was.
  final MockRecord? last;

  /// This set's mock is running on the phone now (one exam at a time).
  final bool running;

  bool get downloaded => storedRelease != null;

  /// The saved copy is an older release than the one listed: a newer version downloads when the paper is opened.
  bool get updated => storedRelease != null && storedRelease != set.release;

  /// The negative marking as an exact value (served as a decimal string, never read as a double); null if unreadable.
  Exact? get negativeMarking => Exact.tryParse(set.negativeMarking);

  /// What its badge says: running now, else taken, else nothing.
  PaperStatus get status => running
      ? PaperStatus.inProgress
      : best != null
      ? PaperStatus.done
      : PaperStatus.none;
}

enum PaperStatus { inProgress, done, none }

/// The rows in course-service order (newest first). A paper's best is the percent of its attempt with the highest
/// mark, the latest on a tie, as course-service picks it (marks differ from percents across releases with another
/// number of scored questions). [running]: the note code of the mock running on the phone, if any.
List<PaperRow> paperRows(List<SetSummary> sets, Map<String, String> stored, List<MockRecord> mocks, {String? running}) {
  final best = bestMocks(mocks);
  final ordered = oldestFirst(mocks);
  final last = <String, MockRecord>{for (final m in ordered) m.noteCode: m}; // the latest wins
  final taken = <String, int>{};
  for (final m in mocks) {
    taken.update(m.noteCode, (n) => n + 1, ifAbsent: () => 1);
  }
  return [
    for (final s in sets)
      PaperRow(
        set: s,
        best: best[s.noteCode]?.percent,
        storedRelease: stored[s.noteCode],
        taken: taken[s.noteCode] ?? 0,
        last: last[s.noteCode],
        running: s.noteCode == running,
      ),
  ];
}

/// The decade a paper's academic year starts in (`2024-25` → 2020), or null when the year can't be read.
int? decadeOf(String academicYear) {
  final match = RegExp(r'^(\d{4})').firstMatch(academicYear.trim());
  if (match == null) return null;
  final year = int.parse(match.group(1)!);
  return year - year % 10;
}

/// The decades [rows] have papers in, newest first.
List<int> decadesOf(Iterable<PaperRow> rows) =>
    {for (final r in rows) ?decadeOf(r.set.academicYear)}.toList()..sort((a, b) => b.compareTo(a));

/// Which papers the list shows.
sealed class PaperFilter {
  const PaperFilter();
}

/// Every paper.
final class AllPapers extends PaperFilter {
  const AllPapers();

  @override
  bool operator ==(Object other) => other is AllPapers;

  @override
  int get hashCode => 0;
}

/// The papers whose academic year starts in [decade] (2020: 2020-21 to 2029-30).
final class DecadePapers extends PaperFilter {
  const DecadePapers(this.decade);

  final int decade;

  @override
  bool operator ==(Object other) => other is DecadePapers && other.decade == decade;

  @override
  int get hashCode => decade;
}

/// The papers the student saved.
final class SavedPapers extends PaperFilter {
  const SavedPapers();

  @override
  bool operator ==(Object other) => other is SavedPapers;

  @override
  int get hashCode => 1;
}

enum PaperSort { newest, oldest }

/// Text as search compares it: lower case, Bangla digits as ASCII digits, any dash as `-`, spaces collapsed.
String searchKey(String text) {
  final buffer = StringBuffer();
  for (final rune in text.toLowerCase().runes) {
    if (rune >= 0x09E6 && rune <= 0x09EF) {
      buffer.writeCharCode(0x30 + rune - 0x09E6); // the Bangla digits zero to nine
    } else if (rune == 0x2013 || rune == 0x2014 || rune == 0x2212) {
      buffer.write('-'); // en dash, em dash, minus sign
    } else {
      buffer.writeCharCode(rune);
    }
  }
  return buffer.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// The rows the list shows: those [filter] keeps whose [words] (what the student can read on the card, in both
/// languages) contain every word of [query], in [sort] order. Course-service lists newest first; oldest reverses it.
List<PaperRow> visiblePapers(
  List<PaperRow> rows, {
  required PaperFilter filter,
  required Set<String> saved,
  required String query,
  required String Function(PaperRow row) words,
  required PaperSort sort,
}) {
  final terms = searchKey(query).split(' ').where((t) => t.isNotEmpty).toList();
  final kept = [
    for (final row in rows)
      if (switch (filter) {
            AllPapers() => true,
            DecadePapers(:final decade) => decadeOf(row.set.academicYear) == decade,
            SavedPapers() => saved.contains(row.set.noteCode),
          } &&
          _matches(searchKey(words(row)), terms))
        row,
  ];
  return sort == PaperSort.newest ? kept : kept.reversed.toList();
}

bool _matches(String text, List<String> terms) => terms.every(text.contains);
