// F039: the attempt body and the result as stored (API_Design §3, D-026).
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/features/result/domain/attempt_payload.dart';
import 'package:studyroom_course/features/result/domain/attempt_result.dart';

import '../../helpers/exam_fakes.dart';

void main() {
  final start = DateTime.utc(2026, 12, 23, 9);

  String body({Map<String, String>? answers, Set<String>? flags, String? mark, DateTime? submitted}) => attemptPayload(
    attemptId: '0b9c1d1e-6a43-4c39-9a0e-3a6f2c0e9b11',
    noteCode: 'DU_A_2025-26',
    release: 'v1-2026-12-14',
    startedAt: start,
    submittedAt: submitted ?? start.add(const Duration(minutes: 43)),
    answers: answers ?? {'q2': 'B', 'q1': 'A'},
    flags: flags ?? {'q9', 'q3'},
    clientMark: mark,
    clientPercent: mark == null ? null : '68.6',
  );

  group('the POST /attempts body', () {
    test('exactly the documented fields, UTC times, sorted, the phone\'s mark as strings', () {
      expect(jsonDecode(body(mark: '61.75')), {
        'attempt_id': '0b9c1d1e-6a43-4c39-9a0e-3a6f2c0e9b11',
        'note_code': 'DU_A_2025-26',
        'release': 'v1-2026-12-14',
        'mode': 'mock',
        'started_at': '2026-12-23T09:00:00Z',
        'submitted_at': '2026-12-23T09:43:00Z',
        'answers': {'q1': 'A', 'q2': 'B'},
        'flags': ['q3', 'q9'],
        'client_result': {'mark': '61.75', 'percent': '68.6'},
      });
      expect(body(mark: '61.75'), contains('"answers":{"q1":"A","q2":"B"}'));
    });

    test('the same attempt is always the same text (resent unchanged), whatever the map order or time zone', () {
      final local = start.toLocal();
      final again = attemptPayload(
        attemptId: '0b9c1d1e-6a43-4c39-9a0e-3a6f2c0e9b11',
        noteCode: 'DU_A_2025-26',
        release: 'v1-2026-12-14',
        startedAt: local,
        submittedAt: local.add(const Duration(minutes: 43)),
        answers: {'q1': 'A', 'q2': 'B'},
        flags: {'q3', 'q9'},
      );
      expect(again, body());
    });

    test('ungraded on the phone: no client_result', () {
      expect((jsonDecode(body()) as Map).containsKey('client_result'), isFalse);
    });

    test('never a submit time before the start (course-service refuses it for good)', () {
      expect(() => body(submitted: start.subtract(const Duration(seconds: 1))), throwsArgumentError);
    });
  });

  group('a stored result', () {
    test("the phone's and the server's read the same", () {
      final local = AttemptResult.fromJson(jsonDecode(resultText()));
      final server = AttemptResult.fromJson({
        ...jsonDecode(resultText()) as Map<String, Object?>,
        'attempt_id': 'x',
        'grade_matches_client': true,
        'answers': [],
      });
      for (final r in [local, server]) {
        expect((r.mark, r.percent, r.scoredTotal, r.timeTakenSeconds), ('61.75', '68.6', 90, 2580));
        expect((r.counts.right, r.counts.wrong, r.counts.blank, r.counts.held), (66, 17, 7, 0));
        expect(r.bySubject.keys, ['physics', 'chemistry']); // paper order kept
        expect(r.bySubject['physics']!.mark, '11.50');
      }
    });

    test('never read half: a missing or wrong field is refused', () {
      final good = jsonDecode(resultText()) as Map<String, Object?>;
      for (final bad in <Map<String, Object?>>[
        {...good, 'mark': 61.75}, // a number, not a decimal string
        {...good, 'percent': null},
        {...good}..remove('counts'),
        {...good, 'scored_total': -1},
        {
          ...good,
          'by_subject': {'physics': 1},
        },
        {...good}..remove('time_taken_seconds'),
      ]) {
        expect(() => AttemptResult.fromJson(bad), throwsFormatException, reason: '$bad');
      }
      expect(() => AttemptResult.fromJson([]), throwsFormatException);
    });
  });
}
