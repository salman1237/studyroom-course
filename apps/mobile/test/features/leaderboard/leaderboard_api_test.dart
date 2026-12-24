// F043: the Study Room leaderboard call. Every response is faked by a dio adapter; nothing calls the real API. The
// response is typed `any` (Q-04): only the documented LeaderboardResponse layout is read; anything else is a shape
// error ("Not available").
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/core/api/campus365_api.dart';

import '../../helpers/fake_http.dart';

Map<String, Object?> entry(int rank, String name, int points, {bool me = false, String? username}) => {
  'user_id': '00000000-0000-4000-8000-00000000000$rank',
  'display_name': name,
  'username': username ?? 'user$rank',
  'avatar_url': null,
  'rank': rank,
  'total_points': points,
  'points_breakdown': {},
  'rank_change': null,
  'is_current_user': me,
};

void main() {
  late FakeAdapter adapter;
  late Campus365Api api;

  void serve(Reply reply) {
    adapter = FakeAdapter(reply);
    final dio = Dio(BaseOptions(baseUrl: 'https://c365.test', validateStatus: (_) => true, followRedirects: false))
      ..httpClientAdapter = adapter;
    api = Campus365Api(dio);
  }

  Future<Leaderboard> weekly() => api.studyRoomLeaderboard('test-token', timeframe: 'weekly');

  test('GET /api/v1/study-libraries/leaderboard with the timeframe, page and per_page, and the bearer token', () async {
    serve(json(200, {'period': {}, 'entries': [], 'total_participants': 0, 'pagination': {}}));
    await api.studyRoomLeaderboard('test-token', timeframe: 'monthly', perPage: 20);
    final request = adapter.requests.single;
    expect((request.method, request.path), ('GET', '/api/v1/study-libraries/leaderboard'));
    expect(request.queryParameters, {'timeframe': 'monthly', 'page': 1, 'per_page': 20});
    expect(request.headers['Authorization'], 'Bearer test-token');
  });

  test('the documented layout: entries, current_user_entry, total_participants', () async {
    serve(
      json(200, {
        'period': {'type': 'weekly'},
        'entries': [entry(1, 'Test Learner A', 1250), entry(2, 'Test Learner B', 980)],
        'total_participants': 57,
        'pagination': {'page': 1},
        'current_user_entry': entry(14, 'Test Student', 120, me: true),
        'unknown_field': 'ignored',
      }),
    );
    final board = await weekly();
    expect(
      [for (final e in board.entries) (e.rank, e.name, e.points)],
      [(1, 'Test Learner A', 1250), (2, 'Test Learner B', 980)],
    );
    expect((board.currentUser?.rank, board.currentUser?.points, board.totalParticipants), (14, 120, 57));
    expect(board.currentUser?.userId, '00000000-0000-4000-8000-00000000000${14}');
    expect(board.entries.first.userId, '00000000-0000-4000-8000-00000000000${1}');
  });

  test('without current_user_entry: the entry marked is_current_user; none: not ranked', () async {
    serve(
      json(200, {
        'entries': [entry(1, 'Test Learner A', 50), entry(2, 'Test Student', 40, me: true)],
      }),
    );
    expect((await weekly()).currentUser?.name, 'Test Student');
    serve(
      json(200, {
        'entries': [entry(1, 'Test Learner A', 50)],
        'current_user_entry': null,
      }),
    );
    final board = await weekly();
    expect((board.currentUser, board.totalParticipants), (null, null));
    serve(json(200, {'entries': [], 'total_participants': -1}));
    expect((await weekly()).totalParticipants, isNull); // not a count
  });

  test('a blank display_name falls back to username; names are trimmed', () async {
    serve(
      json(200, {
        'entries': [
          {...entry(1, '  ', 10), 'username': ' test-user '},
        ],
      }),
    );
    expect((await weekly()).entries.single.name, 'test-user');
  });

  test('any other layout or name is a shape error (Q-04): nothing guessed', () async {
    final bodies = <Object?>[
      [entry(1, 'A', 1)], // a bare list
      {
        'data': {'entries': []},
      }, // an envelope
      {'entries': 'none'},
      {
        'entries': [
          {'rank': 1, 'display_name': 'A', 'xp': 10},
        ],
      }, // another score name
      {
        'entries': [
          {...entry(1, 'A', 1), 'rank': '1'},
        ],
      }, // a rank as text
      {
        'entries': [
          {...entry(1, 'A', 1), 'total_points': 1.5},
        ],
      },
      {
        'entries': [
          {...entry(1, '', 1), 'username': null},
        ],
      }, // no name
      {
        'entries': [entry(1, 'A', 1)],
        'current_user_entry': {'rank': 3},
      },
      {
        'entries': ['A'],
      },
      'not json',
    ];
    for (final body in bodies) {
      serve(body is String ? text(200, body) : json(200, body));
      await expectLater(weekly(), throwsA(isA<Campus365ShapeError>()), reason: '$body');
    }
  });

  test('401/403 → unauthorized; 4xx (e.g. an unknown timeframe) → request error; 5xx/timeout → unavailable', () async {
    for (final (status, type) in [
      (401, isA<Campus365Unauthorized>()),
      (403, isA<Campus365Unauthorized>()),
      (422, isA<Campus365RequestError>()),
      (404, isA<Campus365RequestError>()),
      (429, isA<Campus365Unavailable>()),
      (503, isA<Campus365Unavailable>()),
    ]) {
      serve(json(status, {'detail': 'x'}));
      await expectLater(weekly(), throwsA(type), reason: '$status');
    }
    serve(dioFails(DioExceptionType.connectionTimeout));
    await expectLater(weekly(), throwsA(isA<Campus365Unavailable>()));
  });

  test('a token that cannot be sent as a header is never sent; per_page within 1-100', () async {
    serve(json(200, {'entries': []}));
    await expectLater(
      api.studyRoomLeaderboard('bad token', timeframe: 'weekly'),
      throwsA(isA<Campus365Unauthorized>()),
    );
    expect(adapter.requests, isEmpty);
    expect(() => api.studyRoomLeaderboard('test-token', timeframe: 'weekly', perPage: 101), throwsArgumentError);
  });
}
