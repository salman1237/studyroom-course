// F130: course-service's leaderboard and XP answers as the app reads them, and the calls it makes for them.
import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/features/leaderboard/domain/xp_board.dart';

import '../../helpers/auth_fakes.dart';
import '../../helpers/fake_http.dart';

const _me = {'rank': 4, 'username': 'test_student', 'total_points': 2, 'is_current_user': true};
const _board = {
  'timeframe': 'weekly',
  'unit': null,
  'entries': [
    {'rank': 1, 'username': 'top', 'total_points': 40, 'is_current_user': false},
  ],
  'current_user_entry': _me,
  'total_participants': 4,
  'points_to_next': 7,
  'visible': true,
};

void main() {
  test('a board: its places, mine, and what the next one needs', () {
    final board = XpBoard.fromJson(_board);
    expect((board.places.single.rank, board.places.single.name, board.places.single.points), (1, 'top', 40));
    expect((board.me?.rank, board.me?.mine, board.total, board.toNext, board.visible), (4, true, 4, 7, true));
    final none = XpBoard.fromJson({..._board, 'current_user_entry': null, 'points_to_next': null, 'visible': false});
    expect((none.me, none.toNext, none.visible), (null, null, false));
  });

  for (final (what, answer) in [
    ('not an object', <Object?>[]),
    ('no entries', {..._board, 'entries': null}),
    (
      'a place without its XP',
      {
        ..._board,
        'entries': [
          {'rank': 1, 'username': 'top'},
        ],
      },
    ),
    ('no number of students', {..._board, 'total_participants': null}),
    ('not said whether I am shown', {..._board, 'visible': null}),
  ]) {
    test('refused, never half-read: $what', () => expect(() => XpBoard.fromJson(answer), throwsFormatException));
  }

  test('the XP rules; one missing is refused', () {
    const rules = {'right': 2, 'fixed': 3, 'mock': 20, 'mock_again': 10, 'both': 10, 'practice_a_day': 300};
    expect(MyXp.fromJson(const {'total': 9, 'rules': rules}).rules.mockAgain, 10);
    expect(
      () => MyXp.fromJson({
        'total': 9,
        'rules': {...rules}..remove('mock'),
      }),
      throwsFormatException,
    );
  });

  test('the calls: the period and the course asked for, the token sent, the choice posted', () async {
    final http = FakeAdapter(json(200, _board));
    final api = CourseApi.forBase('http://course.test', MemoryTokenStore('stored'));
    api.dio.httpClientAdapter = http;
    await api.leaderboard(timeframe: 'weekly', perPage: 50, token: 'test-token', courseId: 'DU-A-bn');
    await api.leaderboard(timeframe: 'all', perPage: 50, token: 'test-token');
    http.reply = text(204, '');
    await api.showOnLeaderboard(visible: false, token: 'test-token');
    expect(
      [for (final r in http.requests) '${r.method} ${r.uri.path}?${r.uri.query}'],
      [
        'GET /api/v1/leaderboard?timeframe=weekly&per_page=50&course_id=DU-A-bn',
        'GET /api/v1/leaderboard?timeframe=all&per_page=50',
        'POST /api/v1/me/leaderboard?',
      ],
    );
    expect(http.requests.every((r) => r.headers['Authorization'] == 'Bearer test-token'), isTrue);
    expect(http.requests.last.data, '{"visible":false}');
  });
}
