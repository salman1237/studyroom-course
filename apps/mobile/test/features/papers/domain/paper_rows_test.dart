// F036: a paper's row from the course's sets, what is saved on the phone and the stored mocks.
import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/domain/exact.dart';
import 'package:studyroom_course/features/course_home/domain/home.dart';
import 'package:studyroom_course/features/papers/domain/paper_rows.dart';

import '../../../helpers/activity_fakes.dart';
import '../../../helpers/papers_fakes.dart';

MockRecord mock(String noteCode, String percent, int day) => testMock(noteCode, percent, day);

void main() {
  final sets = [testSet('Y26', '2025-26', release: 'v2'), testSet('Y25', '2024-25', release: 'v1')];

  test('rows keep course-service order (newest first)', () {
    expect(paperRows(sets, const {}, const []).map((r) => r.set.noteCode), ['Y26', 'Y25']);
  });

  test('best is the highest percent of that paper only, null when never taken', () {
    final rows = paperRows(sets, const {}, [mock('Y26', '40.5', 1), mock('Y26', '62.5', 2), mock('Y26', '50', 3)]);
    expect(rows[0].best, Exact.tryParse('62.5'));
    expect(rows[1].best, isNull);
  });

  test(
    "best is the attempt with the highest mark (course-service's pick), the latest on a tie, shown by its percent",
    () {
      MockRecord m(String id, String mark, String percent, int day) => MockRecord(
        attemptId: id,
        noteCode: 'Y26',
        percent: Exact.tryParse(percent)!,
        mark: Exact.tryParse(mark),
        submittedAt: DateTime.utc(2026, 12, day),
      );
      // A corrected release scores fewer questions: a higher percent with a lower mark is not the best.
      expect(
        paperRows(sets, const {}, [m('b', '60.00', '75.0', 2), m('a', '62.00', '70.0', 1)])[0].best,
        Exact.tryParse('70.0'),
      );
      // Same mark: the later one (its percent can differ across releases).
      expect(
        paperRows(sets, const {}, [m('b', '62.00', '72.0', 2), m('a', '62.00', '70.0', 1)])[0].best,
        Exact.tryParse('72.0'),
      );
    },
  );

  test('downloaded when a release is saved; updated only when the saved one is older than the listed one', () {
    final rows = paperRows(sets, {'Y26': 'v1', 'Y25': 'v1'}, const []);
    expect(rows[0].downloaded, isTrue);
    expect(rows[0].updated, isTrue); // saved v1, listed v2
    expect(rows[1].downloaded, isTrue);
    expect(rows[1].updated, isFalse);
    final none = paperRows(sets, const {}, const []);
    expect(none.map((r) => (r.downloaded, r.updated)), [(false, false), (false, false)]);
  });

  test('negative marking is read exactly from its decimal text', () {
    expect(
      paperRows([testSet('A', '2025-26', negative: '0.20')], const {}, const []).single.negativeMarking,
      Exact.tryParse('0.2'),
    );
    expect(
      paperRows([testSet('A', '2025-26', negative: '0.00')], const {}, const []).single.negativeMarking,
      Exact.zero,
    );
  });

  group('F093: taken, last, running, status', () {
    test('how many mocks, the latest one, and the badge', () {
      final rows = paperRows(sets, const {}, [
        mock('Y26', '40.5', 3),
        mock('Y26', '62.5', 1),
        mock('Y25', '10', 2),
      ], running: 'Y25');
      expect(rows[0].taken, 2);
      expect(rows[0].last?.attemptId, 'attempt-Y26-3', reason: 'the latest by time, not the last in the list');
      expect(rows[0].best, Exact.tryParse('62.5'));
      expect(rows[0].status, PaperStatus.done);
      expect(rows[1].status, PaperStatus.inProgress, reason: 'running wins over taken');
      expect(paperRows(sets, const {}, const []).map((r) => (r.taken, r.last, r.status)), [
        (0, null, PaperStatus.none),
        (0, null, PaperStatus.none),
      ]);
    });

    test('two mocks handed in at the same instant: the attempt id breaks the tie, as course-service does', () {
      final a = MockRecord(
        attemptId: 'b',
        noteCode: 'Y26',
        percent: Exact.tryParse('1')!,
        submittedAt: DateTime.utc(2026),
      );
      final b = MockRecord(
        attemptId: 'a',
        noteCode: 'Y26',
        percent: Exact.tryParse('2')!,
        submittedAt: DateTime.utc(2026),
      );
      expect(paperRows(sets, const {}, [a, b])[0].last?.attemptId, 'b');
    });
  });

  group('F093: decades', () {
    test('the decade an academic year starts in', () {
      expect(decadeOf('2024-25'), 2020);
      expect(decadeOf('2020-21'), 2020);
      expect(decadeOf('2019-20'), 2010);
      expect(decadeOf('2009-10'), 2000);
      expect(decadeOf(' 2030-31 '), 2030);
      expect(decadeOf('unknown'), isNull);
      expect(decadeOf(''), isNull);
    });

    test('the decades offered: those with papers, newest first, each once', () {
      final rows = paperRows(
        [
          testSet('A', '2019-20'),
          testSet('B', '2024-25'),
          testSet('C', '2009-10'),
          testSet('D', '2021-22'),
          testSet('E', 'n/a'),
        ],
        const {},
        const [],
      );
      expect(decadesOf(rows), [2020, 2010, 2000]);
    });
  });

  group('F093: search, filter and sort', () {
    final rows = paperRows(
      [
        testSet('A26', '2025-26'),
        testSet('A24', '2023-24', setLabel: 'Set B'),
        testSet('A19', '2018-19'),
        testSet('A09', '2008-09'),
      ],
      const {},
      const [],
    );
    String words(PaperRow r) => '${r.set.yearLabel.en} ${r.set.yearLabel.bn} ${r.set.setLabel ?? ''} admission test';
    List<String> codes({
      PaperFilter filter = const AllPapers(),
      Set<String> saved = const {},
      String query = '',
      PaperSort sort = PaperSort.newest,
    }) => visiblePapers(
      rows,
      filter: filter,
      saved: saved,
      query: query,
      words: words,
      sort: sort,
    ).map((r) => r.set.noteCode).toList();

    test('all, newest first as listed; oldest first reverses it', () {
      expect(codes(), ['A26', 'A24', 'A19', 'A09']);
      expect(codes(sort: PaperSort.oldest), ['A09', 'A19', 'A24', 'A26']);
    });

    test('a decade keeps only its papers', () {
      expect(codes(filter: const DecadePapers(2020)), ['A26', 'A24']);
      expect(codes(filter: const DecadePapers(2010)), ['A19']);
      expect(codes(filter: const DecadePapers(1990)), isEmpty);
    });

    test('bookmarks keep only the bookmarked papers, in list order', () {
      expect(codes(filter: const SavedPapers(), saved: {'A09', 'A24', 'GONE'}), ['A24', 'A09']);
      expect(codes(filter: const SavedPapers()), isEmpty);
    });

    test('search: every word must be found, case and dash do not matter, Bangla digits find the year', () {
      expect(codes(query: '2023'), ['A24']);
      expect(codes(query: '  SET   b '), ['A24']);
      expect(codes(query: '2023-24'), ['A24'], reason: 'a hyphen finds the en dash of the label');
      expect(codes(query: '২০১৮'), ['A19'], reason: 'Bangla digits read as ASCII');
      expect(codes(query: 'set 2025'), isEmpty, reason: 'every word');
      expect(codes(query: 'admission'), hasLength(4));
      expect(codes(query: ''), hasLength(4));
    });

    test('search and filter together, then sorted', () {
      expect(codes(filter: const DecadePapers(2020), query: 'admission', sort: PaperSort.oldest), ['A24', 'A26']);
      expect(codes(filter: const DecadePapers(2010), query: '2023'), isEmpty);
    });

    test('searchKey: lower case, Bangla digits, every dash, spaces', () {
      expect(searchKey('  ২০২৪–২৫  Set\tB — X−1 '), '2024-25 set b - x-1');
    });

    test('filters compare by value', () {
      expect(const DecadePapers(2020), const DecadePapers(2020));
      expect(const DecadePapers(2020) == const DecadePapers(2010), isFalse);
      expect(const AllPapers() == const SavedPapers(), isFalse);
    });
  });
}
