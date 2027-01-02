import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/leaderboard/domain/xp_board.dart';
import '../../features/papers/data/catalog.dart';
import '../../features/progress/domain/performance.dart';
import '../../features/result/domain/correction.dart';
import '../../features/result/domain/past_attempt.dart';
import '../auth/token_store.dart';
import '../config/app_config.dart';

/// Errors from course-service. Messages carry the endpoint and status only: never a token or a body.
sealed class CourseApiException implements Exception {
  const CourseApiException(this.endpoint, [this.status]);

  final String endpoint;
  final int? status;

  @override
  String toString() => '$runtimeType($endpoint${status == null ? '' : ', $status'})';
}

/// No stored token, or course-service refused it (401): the student must sign in again.
final class CourseApiUnauthorized extends CourseApiException {
  const CourseApiUnauthorized(super.endpoint, [super.status]);
}

/// 404: the course or set is not (or no longer) served.
final class CourseApiNotFound extends CourseApiException {
  const CourseApiNotFound(super.endpoint, [super.status]);
}

/// Timeout, no connection, 408, 429 or 5xx (503 `identity_unavailable`/`db_unavailable`): stored copies still work.
final class CourseApiUnavailable extends CourseApiException {
  const CourseApiUnavailable(super.endpoint, [super.status]);
}

/// 409 `attempt_conflict`: the attempt id is already stored with another payload, or by another learner.
final class CourseApiConflict extends CourseApiException {
  const CourseApiConflict(super.endpoint, [super.status]);
}

/// Any other status, or a 2xx without what the app needs.
final class CourseApiRequestError extends CourseApiException {
  const CourseApiRequestError(super.endpoint, [super.status]);
}

/// `GET /api/v1/sets/{note_code}/bundle`: the stored copy is current (304), or a new body with its tag.
sealed class BundleResponse {
  const BundleResponse();
}

final class BundleNotModified extends BundleResponse {
  const BundleNotModified();
}

final class BundleBody extends BundleResponse {
  const BundleBody(this.bundle, this.etag);

  final Bundle bundle;

  /// The `ETag` header as sent (`"<release>:<hash>"`), or null when course-service sent none.
  final String? etag;
}

/// What `GET /api/v1/guide` answered: [GuideNotModified] (the stored copy is current) or [GuideBody].
sealed class GuideResponse {
  const GuideResponse();
}

final class GuideNotModified extends GuideResponse {
  const GuideNotModified();
}

final class GuideBody extends GuideResponse {
  const GuideBody(this.text, this.etag);

  /// The response body exactly as served.
  final String text;

  /// The `ETag` header, or null when course-service sent none (or one unsafe to send back).
  final String? etag;
}

/// A student's choices as their account has them, by the app's names, and whether they ever saved one (F134).
typedef AccountChoices = ({bool saved, Map<String, String> choices});

final _headerSafe = RegExp(r'^[\x21-\x7E]+$');
final _noteCode = RegExp(r'^[A-Za-z0-9_\-]+$');
final _release = RegExp(r'^[A-Za-z0-9._\-]{1,64}$');

/// The app's course-service client (docs/API_Design.md §2-3): courses, course detail, set bundles and attempts. Every call sends
/// the Campus365 bearer token from [TokenStore]; nothing is cached here (that is the repository's job).
class CourseApi {
  CourseApi(this._dio, this._tokens);

  factory CourseApi.forBase(String baseUrl, TokenStore tokens) => CourseApi(
    Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(seconds: 15),
        sendTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 30), // a bundle is ~0.5 MB
        followRedirects: false, // a redirect would carry the Authorization header elsewhere
        validateStatus: (_) => true, // statuses are mapped here, not thrown by dio
        responseType: ResponseType.plain, // a bundle is stored as the exact text served
      ),
    ),
    tokens,
  );

  final Dio _dio;
  final TokenStore _tokens;

  @visibleForTesting
  Dio get dio => _dio;

  static const maxPages = 20;

  /// Every course, following `GET /api/v1/courses?page=&per_page=100` until `total` is reached (at most [maxPages]).
  Future<List<CourseSummary>> courses() async {
    const endpoint = 'courses';
    final items = <CourseSummary>[];
    for (var page = 1; page <= maxPages; page++) {
      final body = _object(endpoint, await _get(endpoint, '/api/v1/courses', query: {'page': page, 'per_page': 100}));
      final pageItems = body['items'];
      final total = body['total'];
      if (pageItems is! List || total is! int) throw const CourseApiRequestError(endpoint, 200);
      try {
        items.addAll(pageItems.map(CourseSummary.fromJson));
      } on CatalogShapeError {
        throw const CourseApiRequestError(endpoint, 200);
      }
      if (items.length >= total || pageItems.isEmpty) return items;
    }
    throw const CourseApiRequestError(endpoint, 200); // more pages than any real catalogue: refuse, don't truncate
  }

  /// `GET /api/v1/courses/{course_id}`: the course with its sets, newest first.
  Future<CourseDetail> course(String courseId) async {
    const endpoint = 'course';
    if (!_noteCode.hasMatch(courseId)) throw const CourseApiNotFound(endpoint);
    final body = _object(endpoint, await _get(endpoint, '/api/v1/courses/$courseId'));
    try {
      return CourseDetail.fromJson(body);
    } on CatalogShapeError {
      throw const CourseApiRequestError(endpoint, 200);
    }
  }

  /// `GET /api/v1/sets/{note_code}/bundle`, revalidating a stored copy with `If-None-Match: <etag>`. [release]: that
  /// stored release of the set instead of the current one (F052: a re-graded attempt's own paper), sent with [token]
  /// as in [submitAttempt] (the stored token when null).
  Future<BundleResponse> bundle(String noteCode, {String? ifNoneMatch, String? release, String? token}) async {
    const endpoint = 'bundle';
    if (!_noteCode.hasMatch(noteCode)) throw const CourseApiNotFound(endpoint);
    if (release != null && !_release.hasMatch(release)) throw const CourseApiNotFound(endpoint);
    final sendTag = ifNoneMatch != null && _headerSafe.hasMatch(ifNoneMatch) ? ifNoneMatch : null;
    final response = await _send(
      endpoint,
      '/api/v1/sets/$noteCode/bundle',
      ifNoneMatch: sendTag,
      query: release == null ? null : {'release': release},
      token: token,
    );
    final status = response.statusCode ?? 0;
    if (status == 304) {
      if (sendTag == null) throw const CourseApiRequestError(endpoint, 304);
      return const BundleNotModified();
    }
    _check(endpoint, status);
    final text = response.data;
    if (text is! String) throw CourseApiRequestError(endpoint, status);
    try {
      final etag = response.headers.value('etag');
      return BundleBody(Bundle.parse(noteCode, text), etag != null && _headerSafe.hasMatch(etag) ? etag : null);
    } on CatalogShapeError {
      throw CourseApiRequestError(endpoint, status);
    }
  }

  /// `GET /api/v1/guide` (F074): the university admission guide, as the exact text served, revalidating a stored copy
  /// with `If-None-Match: <etag>`. Public facts: sent without the bearer token, so it works signed out and in the demo.
  /// The body is parsed by the guide repository, not here.
  Future<GuideResponse> guide({String? ifNoneMatch}) async {
    const endpoint = 'guide';
    final sendTag = ifNoneMatch != null && _headerSafe.hasMatch(ifNoneMatch) ? ifNoneMatch : null;
    final response = await _send(endpoint, '/api/v1/guide', ifNoneMatch: sendTag, public: true);
    final status = response.statusCode ?? 0;
    if (status == 304) {
      if (sendTag == null) throw const CourseApiRequestError(endpoint, 304);
      return const GuideNotModified();
    }
    _check(endpoint, status);
    final text = response.data;
    if (text is! String) throw CourseApiRequestError(endpoint, status);
    final etag = response.headers.value('etag');
    return GuideBody(text, etag != null && _headerSafe.hasMatch(etag) ? etag : null);
  }

  /// `POST /api/v1/attempts` with [payload] (the queued body, sent unchanged): course-service's graded result, as
  /// text. Throws [CourseApiConflict] on 409: course-service holds a different body under this id (or another
  /// learner's). [token] is the one the caller checked the attempt's owner against: sent as it is, never re-read, so
  /// a sign-in by someone else meanwhile can't put this attempt in their account.
  Future<String> submitAttempt(String payload, {required String token}) async {
    const endpoint = 'attempts';
    final response = await _send(endpoint, '/api/v1/attempts', body: payload, token: token);
    _check(endpoint, response.statusCode ?? 0);
    final text = response.data;
    if (text == null || text.isEmpty) throw CourseApiRequestError(endpoint, response.statusCode);
    return text;
  }

  /// `POST /api/v1/ranked/{note_code}/start` (F050): my one ranked mock of [noteCode], as text (201 new, 200 the same
  /// one again, with the same times). Throws [CourseApiConflict] when I have already handed it in, and
  /// [CourseApiNotFound] for a paper that isn't ranked (any more). Parsed by `RankedStart.parse`.
  Future<String> startRanked(String noteCode, {required String token}) async {
    const endpoint = 'ranked_start';
    if (!_noteCode.hasMatch(noteCode)) throw const CourseApiNotFound(endpoint);
    final response = await _send(endpoint, '/api/v1/ranked/$noteCode/start', body: '{}', token: token);
    _check(endpoint, response.statusCode ?? 0);
    final text = response.data;
    if (text == null || text.isEmpty) throw CourseApiRequestError(endpoint, response.statusCode);
    return text;
  }

  /// `POST /api/v1/ranked/{note_code}/submit` with [payload] (the queued body, sent unchanged): course-service's graded
  /// result with `on_time` and the full paper, as text. [CourseApiConflict]: it holds a different hand-in under this
  /// id. [token] as in [submitAttempt].
  Future<String> submitRanked(String noteCode, String payload, {required String token}) async {
    const endpoint = 'ranked_submit';
    if (!_noteCode.hasMatch(noteCode)) throw const CourseApiNotFound(endpoint);
    final response = await _send(endpoint, '/api/v1/ranked/$noteCode/submit', body: payload, token: token);
    _check(endpoint, response.statusCode ?? 0);
    final text = response.data;
    if (text == null || text.isEmpty) throw CourseApiRequestError(endpoint, response.statusCode);
    return text;
  }

  /// `GET /api/v1/attempts/{attempt_id}`: my stored attempt (its result with per-question answers), as text.
  /// [token] as in [submitAttempt].
  Future<String> attempt(String attemptId, {required String token}) async {
    const endpoint = 'attempt';
    if (!_noteCode.hasMatch(attemptId)) throw const CourseApiNotFound(endpoint);
    return await _get(endpoint, '/api/v1/attempts/$attemptId', token: token) ??
        (throw const CourseApiRequestError(endpoint, 200));
  }

  /// `GET /api/v1/attempts` (F132): one page of my attempts in every course, newest first.
  Future<({List<PastAttempt> items, int total})> attempts({
    required int page,
    required int perPage,
    required String token,
  }) => _parsed(
    'attempts_list',
    '/api/v1/attempts',
    pastAttempts,
    token: token,
    query: {'page': page, 'per_page': perPage},
  );

  /// `GET /api/v1/me/corrections`: my attempts re-graded after a corrected release that this app hasn't marked seen
  /// (F052), newest first. [token] as in [submitAttempt].
  Future<List<Correction>> corrections({required String token}) async {
    const endpoint = 'corrections';
    final text = await _get(endpoint, '/api/v1/me/corrections', token: token);
    try {
      return correctionsFromJson(text == null ? null : jsonDecode(text));
    } on FormatException {
      throw const CourseApiRequestError(endpoint, 200);
    } on CorrectionShapeError {
      throw const CourseApiRequestError(endpoint, 200);
    }
  }

  /// `POST /api/v1/me/corrections/{correction_id}/seen` (204): the re-graded result is stored on this phone.
  Future<void> correctionSeen(String correctionId, {required String token}) async {
    const endpoint = 'correction_seen';
    if (!_noteCode.hasMatch(correctionId)) throw const CourseApiNotFound(endpoint);
    final response = await _send(endpoint, '/api/v1/me/corrections/$correctionId/seen', body: '{}', token: token);
    _check(endpoint, response.statusCode ?? 0);
  }

  /// `POST /api/v1/reports` (F061, FR-5.5): reports question [questionId] of release [release] of [noteCode]. 201 a
  /// new report, 200 when it replaced the student's open report on that question: both are done. 404
  /// ([CourseApiNotFound]): course-service has no such question in that release. [token] as in [submitAttempt].
  Future<void> reportQuestion({
    required String noteCode,
    required String release,
    required String questionId,
    required String reason,
    required String? note,
    required String token,
  }) async {
    const endpoint = 'reports';
    final body = jsonEncode({
      'note_code': noteCode,
      'release': release,
      'question_id': questionId,
      'reason': reason,
      'note': note,
    });
    final response = await _send(endpoint, '/api/v1/reports', body: body, token: token);
    _check(endpoint, response.statusCode ?? 0);
  }

  /// `GET /api/v1/bank/{part}` (F111, F112): the question bank's `universities`, `subjects` or `questions`, for practice
  /// only. 404 ([CourseApiNotFound]): no such university in the bank. Parsed by the bank repository. [token] as in
  /// [submitAttempt].
  Future<Map<Object?, Object?>> bank(
    String part, {
    required String token,
    Map<String, Object?> query = const {},
  }) async {
    const endpoint = 'bank';
    return _object(endpoint, await _get(endpoint, '/api/v1/bank/$part', query: query, token: token));
  }

  /// `POST /api/v1/bank/practices` with [payload] (F129): hands in a practice from the question bank; its counts and XP.
  /// Sending the same one again is fine. [token] as in [submitAttempt].
  Future<Map<Object?, Object?>> handInBankPractice(String payload, {required String token}) async {
    const endpoint = 'bank_practice';
    final response = await _send(endpoint, '/api/v1/bank/practices', body: payload, token: token);
    _check(endpoint, response.statusCode ?? 0);
    return _object(endpoint, response.data);
  }

  /// `GET /api/v1/leaderboard` (F129): students by XP; [courseId]: only XP earned for that course's unit.
  Future<XpBoard> leaderboard({
    required String timeframe,
    required int perPage,
    required String token,
    String? courseId,
  }) => _parsed(
    'leaderboard',
    '/api/v1/leaderboard',
    XpBoard.fromJson,
    token: token,
    query: {'timeframe': timeframe, 'per_page': perPage, 'course_id': ?courseId},
  );

  /// `GET /api/v1/me/xp` (F129).
  Future<MyXp> myXp({required String token}) => _parsed('my_xp', '/api/v1/me/xp', MyXp.fromJson, token: token);

  /// `GET /api/v1/me/performance` (F133).
  Future<Performance> performance({required String token}) =>
      _parsed('performance', '/api/v1/me/performance', Performance.fromJson, token: token);

  /// `GET /api/v1/me/preferences` (F134).
  Future<AccountChoices> preferences({required String token}) => _parsed(
    'preferences',
    '/api/v1/me/preferences',
    (json) => switch (json) {
      {'saved': final bool saved, 'choices': final Map<Object?, Object?> choices} => (
        saved: saved,
        choices: {
          for (final MapEntry(:key, :value) in choices.entries)
            if (key is String && value is String) key: value,
        },
      ),
      _ => throw const FormatException('preferences'),
    },
    token: token,
  );

  /// `PATCH /api/v1/me/preferences` (204, F134): only these change; null puts one back to its default.
  Future<void> changePreferences(Map<String, String?> choices, {required String token}) async {
    const endpoint = 'change_preferences';
    final body = jsonEncode({'choices': choices});
    final response = await _send(endpoint, '/api/v1/me/preferences', body: body, token: token, patch: true);
    _check(endpoint, response.statusCode ?? 0);
  }

  /// `POST /api/v1/me/leaderboard` (204, F129): be on the leaderboards or not.
  Future<void> showOnLeaderboard({required bool visible, required String token}) async {
    const endpoint = 'show_me';
    final body = jsonEncode({'visible': visible});
    final response = await _send(endpoint, '/api/v1/me/leaderboard', body: body, token: token);
    _check(endpoint, response.statusCode ?? 0);
  }

  Future<T> _parsed<T>(
    String endpoint,
    String path,
    T Function(Object? json) parse, {
    required String token,
    Map<String, Object?>? query,
  }) async {
    final body = _object(endpoint, await _get(endpoint, path, query: query, token: token));
    try {
      return parse(body);
    } on FormatException {
      throw CourseApiRequestError(endpoint, 200);
    }
  }

  /// `DELETE /api/v1/me` (204, F060): deletes the student's course data on course-service (attempts with their answers
  /// and corrections, and the learner row). Repeating it is fine.
  Future<void> deleteMyData({required String token}) async {
    const endpoint = 'delete_me';
    final response = await _send(endpoint, '/api/v1/me', token: token, delete: true);
    _check(endpoint, response.statusCode ?? 0);
  }

  /// `POST /api/v1/me/account-deletion` (202, F118): deletes the course data and asks staff to have Campus365 delete the
  /// account. Repeating it is fine: the first request stays.
  Future<void> requestAccountDeletion({required String token}) async {
    const endpoint = 'delete_account';
    final response = await _send(endpoint, '/api/v1/me/account-deletion', token: token, body: '{}');
    _check(endpoint, response.statusCode ?? 0);
  }

  Future<String?> _get(String endpoint, String path, {Map<String, Object?>? query, String? token}) async {
    final response = await _send(endpoint, path, query: query, token: token);
    final status = response.statusCode ?? 0;
    _check(endpoint, status);
    return response.data;
  }

  Future<Response<String>> _send(
    String endpoint,
    String path, {
    Map<String, Object?>? query,
    String? ifNoneMatch,
    String? body,
    String? token,
    bool delete = false,
    bool patch = false,
    bool public = false,
  }) async {
    if (public) {
      try {
        final headers = {'If-None-Match': ?ifNoneMatch};
        return await _dio.get<String>(
          path,
          queryParameters: query,
          options: Options(headers: headers),
        );
      } on DioException {
        throw CourseApiUnavailable(endpoint);
      }
    }
    if (token == null) {
      try {
        token = await _tokens.read();
      } on Object {
        throw CourseApiUnauthorized(endpoint); // unreadable storage reads as signed out, as in SessionController
      }
    }
    if (token == null || !_headerSafe.hasMatch(token)) throw CourseApiUnauthorized(endpoint);
    try {
      final headers = {'Authorization': 'Bearer $token', 'If-None-Match': ?ifNoneMatch};
      if (delete) return await _dio.delete<String>(path, options: Options(headers: headers));
      if (body != null) {
        final options = Options(headers: headers, contentType: Headers.jsonContentType);
        return patch
            ? await _dio.patch<String>(path, data: body, options: options)
            : await _dio.post<String>(path, data: body, options: options);
      }
      return await _dio.get<String>(
        path,
        queryParameters: query,
        options: Options(headers: headers),
      );
    } on DioException {
      // The exception (and its request, which holds the Authorization header) is dropped, never chained or logged.
      throw CourseApiUnavailable(endpoint);
    }
  }

  void _check(String endpoint, int status) {
    if (status >= 200 && status < 300) return;
    if (status == 401) throw CourseApiUnauthorized(endpoint, status);
    if (status == 404) throw CourseApiNotFound(endpoint, status);
    if (status == 409) throw CourseApiConflict(endpoint, status);
    if (status == 408 || status == 429 || status >= 500) throw CourseApiUnavailable(endpoint, status);
    throw CourseApiRequestError(endpoint, status);
  }

  Map<Object?, Object?> _object(String endpoint, String? text) {
    if (text != null) {
      try {
        final data = jsonDecode(text);
        if (data is Map) return data;
      } on FormatException {
        // falls through
      }
    }
    throw CourseApiRequestError(endpoint, 200);
  }
}

final courseApiProvider = Provider<CourseApi>(
  (ref) => CourseApi.forBase(ref.watch(appConfigProvider).courseApiBase, ref.watch(tokenStoreProvider)),
);
