import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';

/// Errors from the Campus365 API. Messages carry the endpoint and status only: never a token, a password or a body.
sealed class Campus365Exception implements Exception {
  const Campus365Exception(this.endpoint, [this.status]);

  final String endpoint;
  final int? status;

  @override
  String toString() => '$runtimeType($endpoint${status == null ? '' : ', $status'})';
}

/// Login refused (400/401/403/422), or email/password outside `UserLoginModel` limits (then nothing is sent).
final class Campus365InvalidCredentials extends Campus365Exception {
  const Campus365InvalidCredentials(super.endpoint, [super.status]);
}

/// The token is not accepted (401/403), or it can't be sent as a header.
final class Campus365Unauthorized extends Campus365Exception {
  const Campus365Unauthorized(super.endpoint, [super.status]);
}

/// Timeout, no connection, 408, 429 or 5xx: try again later; downloaded sets keep working.
final class Campus365Unavailable extends Campus365Exception {
  const Campus365Unavailable(super.endpoint, [super.status]);
}

/// Any other non-2xx status (e.g. 404 from a wrong base URL).
final class Campus365RequestError extends Campus365Exception {
  const Campus365RequestError(super.endpoint, [super.status]);
}

/// A 2xx response without what we need. `any`-typed responses are parsed defensively (Rule I2).
final class Campus365ShapeError extends Campus365Exception {
  const Campus365ShapeError(super.endpoint, [super.status]);
}

/// From `GET /api/v1/auth/me` (`CurrentUserModel`). Only what the app needs; kept in memory, never logged.
class Campus365User {
  const Campus365User({required this.uid, required this.username});

  final String uid;
  final String username;
}

/// One row of the Study Room leaderboard. Only the documented `LeaderboardEntry` names are read (Q-04): `rank`,
/// `display_name` (or `username`), `total_points`, `is_current_user`. Shown on screen, never logged or stored.
class LeaderboardEntry {
  const LeaderboardEntry({
    required this.rank,
    required this.name,
    required this.points,
    this.isCurrentUser = false,
    this.userId,
  });

  final int rank;
  final String name;
  final int points;
  final bool isCurrentUser;

  /// `user_id`, only to tell the student's own row (`current_user_entry`) in `entries`; never shown or stored.
  final String? userId;
}

/// `GET /api/v1/study-libraries/leaderboard` for one timeframe, in the documented `LeaderboardResponse` layout.
class Leaderboard {
  const Leaderboard({required this.entries, this.currentUser, this.totalParticipants});

  final List<LeaderboardEntry> entries;

  /// `current_user_entry`, or else the entry marked `is_current_user`; null when the student isn't ranked.
  final LeaderboardEntry? currentUser;
  final int? totalParticipants;
}

final _uuid = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$', caseSensitive: false);
final _headerSafe = RegExp(r'^[\x21-\x7E]+$');

/// The app's only Campus365 client (Mobile_Guidelines §2): login, refresh, me, logout, the Study Room leaderboard
/// (read-only). Paths are from
/// `packages/campus365-openapi/openapi.beta.json`; no other endpoint is called in phase D (Rule I3).
class Campus365Api {
  Campus365Api(this._dio);

  factory Campus365Api.forBase(String baseUrl) => Campus365Api(
    Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(seconds: 15),
        sendTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 15),
        followRedirects: false, // a redirect would carry the Authorization header elsewhere
        validateStatus: (_) => true, // statuses are mapped here, not thrown by dio
      ),
    ),
  );

  final Dio _dio;

  @visibleForTesting
  Dio get dio => _dio;

  /// `POST /api/v1/auth/login` → the access token. The response is typed `any` (Q-01a): the token is read from
  /// `access_token`, then `token`, then `data.access_token`. Never retried.
  Future<String> login({required String email, required String password}) async {
    const endpoint = 'login';
    if (email.isEmpty || email.length > 40 || password.length < 6 || password.length > 100) {
      throw const Campus365InvalidCredentials(endpoint);
    }
    final response = await _send(
      endpoint,
      () => _dio.post<Object?>('/api/v1/auth/login', data: {'email': email, 'password': password}),
    );
    final status = response.statusCode ?? 0;
    if (const {400, 401, 403, 422}.contains(status)) throw Campus365InvalidCredentials(endpoint, status);
    _check(endpoint, status);
    return _token(endpoint, status, response.data);
  }

  /// `POST /api/v1/auth/refresh`: a still-valid token for a fresh one (same `any` parsing as login).
  Future<String> refresh(String token) async {
    const endpoint = 'refresh';
    final response = await _send(
      endpoint,
      () => _dio.post<Object?>('/api/v1/auth/refresh', options: _auth(endpoint, token)),
    );
    final status = response.statusCode ?? 0;
    _checkAuthed(endpoint, status);
    return _token(endpoint, status, response.data);
  }

  /// `GET /api/v1/auth/me`: `uid` (a canonical UUID) and `username` are required.
  Future<Campus365User> me(String token) async {
    const endpoint = 'me';
    final response = await _send(endpoint, () => _dio.get<Object?>('/api/v1/auth/me', options: _auth(endpoint, token)));
    final status = response.statusCode ?? 0;
    _checkAuthed(endpoint, status);
    final body = _json(response.data);
    if (body is Map) {
      final uid = body['uid'];
      final username = body['username'];
      if (uid is String && _uuid.hasMatch(uid) && username is String && username.isNotEmpty) {
        return Campus365User(uid: uid.toLowerCase(), username: username); // canonical, like course-service
      }
    }
    throw Campus365ShapeError(endpoint, status);
  }

  /// `POST /api/v1/auth/logout`. 401/403 count as done: the session is already over.
  Future<void> logout(String token) async {
    const endpoint = 'logout';
    final Options options;
    try {
      options = _auth(endpoint, token);
    } on Campus365Unauthorized {
      return;
    }
    final response = await _send(endpoint, () => _dio.post<Object?>('/api/v1/auth/logout', options: options));
    final status = response.statusCode ?? 0;
    if (status == 401 || status == 403) return;
    _check(endpoint, status);
  }

  /// The most rows one page may ask for (the documented global leaderboard's limit; the study-room one is `any`).
  static const leaderboardPerPageMax = 100;

  /// `GET /api/v1/study-libraries/leaderboard` (typed `any`, Q-04). Only the documented `LeaderboardResponse` layout is
  /// accepted: an object with a list of `entries`; `current_user_entry` and `total_participants` optional. No other
  /// name or layout is guessed (a lifetime score shown as a weekly one would mislead students): anything else is a
  /// [Campus365ShapeError], and a 4xx (e.g. a timeframe the server doesn't know) a [Campus365RequestError]. Both show
  /// as "Not available". The same rules as course-service's client (Campus365_Integration §2a), plus two the app
  /// needs and both read documented fields: the own row from `is_current_user` when there is no `current_user_entry`,
  /// and a negative `total_participants` ignored.
  Future<Leaderboard> studyRoomLeaderboard(
    String token, {
    required String timeframe,
    int page = 1,
    int perPage = 20,
  }) async {
    const endpoint = 'leaderboard';
    if (page < 1 || perPage < 1 || perPage > leaderboardPerPageMax) {
      throw ArgumentError('page $page, per_page $perPage');
    }
    final response = await _send(
      endpoint,
      () => _dio.get<Object?>(
        '/api/v1/study-libraries/leaderboard',
        queryParameters: {'timeframe': timeframe, 'page': page, 'per_page': perPage},
        options: _auth(endpoint, token),
      ),
    );
    final status = response.statusCode ?? 0;
    _checkAuthed(endpoint, status);
    final body = _json(response.data);
    if (body is! Map || body['entries'] is! List) throw Campus365ShapeError(endpoint, status);
    final entries = [for (final e in body['entries'] as List) _entry(e, status)];
    final current = body['current_user_entry'];
    final total = body['total_participants'];
    return Leaderboard(
      entries: entries,
      currentUser: current != null ? _entry(current, status) : entries.where((e) => e.isCurrentUser).firstOrNull,
      totalParticipants: total is int && total >= 0 ? total : null,
    );
  }

  LeaderboardEntry _entry(Object? raw, int status) {
    if (raw is! Map) throw Campus365ShapeError('leaderboard', status);
    final rank = raw['rank'];
    final points = raw['total_points'];
    String? text(Object? v) => v is String && v.trim().isNotEmpty ? v.trim() : null;
    final name = text(raw['display_name']) ?? text(raw['username']);
    if (rank is! int || points is! int || name == null) throw Campus365ShapeError('leaderboard', status);
    return LeaderboardEntry(
      rank: rank,
      name: name,
      points: points,
      isCurrentUser: raw['is_current_user'] == true,
      userId: text(raw['user_id']),
    );
  }

  Options _auth(String endpoint, String token) {
    if (!_headerSafe.hasMatch(token)) throw Campus365Unauthorized(endpoint);
    return Options(headers: {'Authorization': 'Bearer $token'});
  }

  Future<Response<Object?>> _send(String endpoint, Future<Response<Object?>> Function() call) async {
    try {
      return await call();
    } on DioException {
      // timeouts, no connection, TLS failures. The exception (and its request, which holds the Authorization header
      // and the password) is dropped, never chained or logged.
      throw Campus365Unavailable(endpoint);
    }
  }

  void _checkAuthed(String endpoint, int status) {
    if (status == 401 || status == 403) throw Campus365Unauthorized(endpoint, status);
    _check(endpoint, status);
  }

  void _check(String endpoint, int status) {
    if (status >= 200 && status < 300) return;
    if (status == 408 || status == 429 || status >= 500) throw Campus365Unavailable(endpoint, status);
    throw Campus365RequestError(endpoint, status);
  }

  String _token(String endpoint, int status, Object? data) {
    final body = _json(data);
    if (body is Map) {
      final nested = body['data'];
      for (final candidate in [body['access_token'], body['token'], if (nested is Map) nested['access_token']]) {
        if (candidate is String && _headerSafe.hasMatch(candidate)) return candidate;
      }
    }
    throw Campus365ShapeError(endpoint, status);
  }

  Object? _json(Object? data) {
    if (data is! String) return data;
    try {
      return jsonDecode(data);
    } on FormatException {
      return null;
    }
  }
}

final campus365ApiProvider = Provider<Campus365Api>(
  (ref) => Campus365Api.forBase(ref.watch(appConfigProvider).c365ApiBase),
);
