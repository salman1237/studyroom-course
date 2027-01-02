import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/telemetry/event_log.dart';
import 'package:studyroom_course/features/leaderboard/domain/xp_board.dart';
import 'package:studyroom_course/features/papers/data/catalog.dart';
import 'package:studyroom_course/features/result/data/correction_sync.dart';
import 'package:studyroom_course/features/progress/domain/performance.dart';
import 'package:studyroom_course/features/result/domain/correction.dart';
import 'package:studyroom_course/features/result/domain/past_attempt.dart';

/// course-service's attempts routes, faked: every call is recorded (the body exactly as sent); [onSubmit] answers a
/// POST (default: a graded result for the payload, as course-service would) and [onAttempt] a GET.
class FakeCourseApi implements CourseApi {
  final posts = <String>[];
  final gets = <String>[];

  /// The token each call carried, in call order (POSTs and GETs together).
  final tokens = <String>[];

  /// The answer to each POST (the payload is given); throw a CourseApiException to fail it.
  Future<String> Function(String payload) onSubmit = (payload) async => serverResult(payload);
  Future<String> Function(String attemptId) onAttempt = (id) async => throw const CourseApiNotFound('attempt', 404);

  @override
  Future<String> submitAttempt(String payload, {required String token}) {
    posts.add(payload);
    tokens.add(token);
    return onSubmit(payload);
  }

  @override
  Future<String> attempt(String attemptId, {required String token}) {
    gets.add(attemptId);
    tokens.add(token);
    return onAttempt(attemptId);
  }

  /// `POST /ranked/{note_code}/start` and `/submit` (F050): every call is recorded in [ranked] as `start` or `submit`,
  /// a space and the note code (a submit's body in [rankedBodies]), with its token in [tokens]. [onRankedStart] and
  /// [onRankedSubmit] answer (throw a CourseApiException to fail).
  final ranked = <String>[];
  final rankedBodies = <String>[];
  Future<String> Function(String noteCode) onRankedStart = (noteCode) async =>
      throw const CourseApiNotFound('ranked_start', 404);
  Future<String> Function(String noteCode, String payload) onRankedSubmit = (noteCode, payload) async =>
      throw const CourseApiNotFound('ranked_submit', 404);

  @override
  Future<String> startRanked(String noteCode, {required String token}) {
    ranked.add('start $noteCode');
    tokens.add(token);
    return onRankedStart(noteCode);
  }

  @override
  Future<String> submitRanked(String noteCode, String payload, {required String token}) {
    ranked.add('submit $noteCode');
    rankedBodies.add(payload);
    tokens.add(token);
    return onRankedSubmit(noteCode, payload);
  }

  /// `DELETE /me` (F060): every call's token is recorded in [deletes]; [onDeleteMe] answers (throw to fail it).
  final deletes = <String>[];
  Future<void> Function() onDeleteMe = () async {};

  /// Tokens [requestAccountDeletion] was asked with (F119), and its answer.
  final accountDeletions = <String>[];
  Future<void> Function() onDeleteAccount = () async {};

  @override
  Future<void> requestAccountDeletion({required String token}) {
    accountDeletions.add(token);
    return onDeleteAccount();
  }

  @override
  Future<void> deleteMyData({required String token}) {
    deletes.add(token);
    return onDeleteMe();
  }

  /// `POST /reports` (F061): every report is recorded in [reports] with its token; [onReport] answers (throw to fail).
  final reports = <Map<String, Object?>>[];
  Future<void> Function() onReport = () async {};

  @override
  Future<void> reportQuestion({
    required String noteCode,
    required String release,
    required String questionId,
    required String reason,
    required String? note,
    required String token,
  }) {
    reports.add({
      'note_code': noteCode,
      'release': release,
      'question_id': questionId,
      'reason': reason,
      'note': note,
      'token': token,
    });
    return onReport();
  }

  /// `GET /me/corrections` (F052): [onCorrections] answers it; every correction marked seen is recorded.
  Future<List<Correction>> Function() onCorrections = () async => const [];
  final seen = <String>[];

  /// The token each corrections call carried (kept apart from [tokens]: a hand-in asks for corrections after its send).
  final correctionTokens = <String>[];

  /// The answer to `POST /me/corrections/{id}/seen`; throw a CourseApiException to fail it.
  Future<void> Function(String id) onSeen = (id) async {};

  @override
  Future<List<Correction>> corrections({required String token}) {
    correctionTokens.add(token);
    return onCorrections();
  }

  @override
  Future<void> correctionSeen(String correctionId, {required String token}) async {
    correctionTokens.add(token);
    await onSeen(correctionId);
    seen.add(correctionId);
  }

  @override
  Dio get dio => throw UnimplementedError();

  /// part and query → the answer, e.g. `bank subjects {university: DU}` (F112).
  Future<Map<Object?, Object?>> Function(String part, Map<String, Object?> query) onBank = (part, query) async =>
      throw const CourseApiUnavailable('bank');
  final banks = <String>[];

  @override
  Future<Map<Object?, Object?>> bank(String part, {required String token, Map<String, Object?> query = const {}}) {
    banks.add('$part $query $token');
    return onBank(part, query);
  }

  /// `GET /attempts` (F132): the student's attempts on course-service, newest first, served in pages; each call's page and
  /// token in [listed]. [onAttempt] and [onBundle] answer for each one.
  List<PastAttempt> history = [];
  final listed = <String>[];
  Future<void> Function() onList = () async {};

  @override
  Future<({List<PastAttempt> items, int total})> attempts({
    required int page,
    required int perPage,
    required String token,
  }) async {
    listed.add('$page $token');
    await onList();
    return (items: history.skip((page - 1) * perPage).take(perPage).toList(), total: history.length);
  }

  /// `GET /leaderboard` (F130): timeframe, or `timeframe unit` when a course is asked for, → the board; one missing is a
  /// 4xx. [boardToken] is the only token accepted (else 401). Each call is recorded in [boardCalls].
  Map<String, Future<XpBoard> Function()> boards = {};
  String boardToken = 'test-token';
  final boardCalls = <String>[];

  @override
  Future<XpBoard> leaderboard({
    required String timeframe,
    required int perPage,
    required String token,
    String? courseId,
  }) {
    boardCalls.add([timeframe, ?courseId, token].join(' '));
    if (token != boardToken) return Future.error(const CourseApiUnauthorized('leaderboard', 401));
    final answer = boards[courseId == null ? timeframe : '$timeframe unit'];
    return answer == null ? Future.error(const CourseApiRequestError('leaderboard', 422)) : answer();
  }

  /// `GET` and `PATCH /me/preferences` (F134): what the account keeps (null: never saved any); each change is recorded.
  Map<String, String>? keptChoices;
  final changedChoices = <Map<String, String?>>[];
  Future<void> Function() onChoices = () async {};

  @override
  Future<AccountChoices> preferences({required String token}) async {
    await onChoices();
    return (saved: keptChoices != null, choices: {...?keptChoices});
  }

  @override
  Future<void> changePreferences(Map<String, String?> choices, {required String token}) async {
    await onChoices();
    changedChoices.add(choices);
    keptChoices = {
      for (final MapEntry(:key, :value) in {...?keptChoices, ...choices}.entries) key: ?value,
    };
  }

  /// `GET /me/performance` (F133): what it answers; by default there is none to show.
  Future<Performance> Function() onPerformance = () async =>
      const Performance(answered: 0, accuracy: null, minutes: 0, activeDays: 0, subjects: []);
  var performances = 0;

  @override
  Future<Performance> performance({required String token}) {
    performances++;
    return onPerformance();
  }

  /// `GET /me/xp` (F130).
  Future<MyXp> Function() onMyXp = () async =>
      const MyXp(total: 1234, rules: XpRules(right: 2, fixed: 3, mock: 20, mockAgain: 10, both: 10, practiceADay: 300));

  @override
  Future<MyXp> myXp({required String token}) => onMyXp();

  /// `POST /me/leaderboard` (F130): every choice is recorded; [onShowMe] answers (throw to fail).
  final shown = <bool>[];
  Future<void> Function() onShowMe = () async {};

  @override
  Future<void> showOnLeaderboard({required bool visible, required String token}) {
    shown.add(visible);
    return onShowMe();
  }

  /// `POST /bank/practices` (F130).
  final practices = <String>[];
  Future<Map<Object?, Object?>> Function(String payload) onPractice = (payload) async => {'xp': 0};

  @override
  Future<Map<Object?, Object?>> handInBankPractice(String payload, {required String token}) {
    practices.add('$payload $token');
    return onPractice(payload);
  }

  @override
  Future<List<CourseSummary>> courses() => throw UnimplementedError();

  @override
  Future<CourseDetail> course(String courseId) => throw UnimplementedError();

  @override
  Future<GuideResponse> guide({String? ifNoneMatch}) => throw UnimplementedError();

  /// `GET /sets/{note_code}/bundle?release=` (F052): [onBundle] answers it; each (note code, release) asked is recorded.
  Future<BundleResponse> Function(String noteCode, String? release) onBundle = (noteCode, release) async =>
      throw const CourseApiNotFound('bundle', 404);
  final bundleCalls = <(String, String?)>[];

  @override
  Future<BundleResponse> bundle(String noteCode, {String? ifNoneMatch, String? release, String? token}) {
    bundleCalls.add((noteCode, release));
    if (token != null) correctionTokens.add(token);
    return onBundle(noteCode, release);
  }
}

/// A result shaped like course-service's `AttemptResult` for [payload]: its client mark (or [mark]), and
/// `grade_matches_client` true unless [mark] differs. [stored]: as `GET /attempts/{id}` gives it, with `answers` (the
/// payload's choices, or [answers] instead, plus one question left blank).
String serverResult(
  String payload, {
  String? mark,
  String percent = '50.0',
  bool stored = false,
  Map<String, String>? answers,
}) {
  final p = jsonDecode(payload) as Map<String, Object?>;
  final client = p['client_result'] as Map<String, Object?>?;
  final shown = mark ?? (client?['mark'] as String?) ?? '1.00';
  return jsonEncode({
    'attempt_id': p['attempt_id'],
    'note_code': p['note_code'],
    'release': p['release'],
    'mode': 'mock',
    'started_at': p['started_at'],
    'submitted_at': p['submitted_at'],
    'time_taken_seconds': 600,
    'mark': shown,
    'percent': (client?['percent'] as String?) ?? percent,
    'scored_total': 4,
    'counts': {'right': 1, 'wrong': 0, 'blank': 2, 'bonus': 1, 'held': 1},
    'by_subject': {
      'physics': {'mark': '1.00', 'percent': '50.0', 'right': 1, 'wrong': 0, 'blank': 1},
    },
    'grade_matches_client': client == null ? null : shown == client['mark'],
    if (stored)
      'answers': [
        for (final (i, MapEntry(:key, :value))
            in (answers ?? (p['answers'] as Map).cast<String, String>()).entries.indexed)
          {'question_id': key, 'num': i + 1, 'choice': value, 'outcome': 'right', 'flagged': false},
        {'question_id': 'q-blank', 'num': 99, 'choice': null, 'outcome': 'blank', 'flagged': false},
      ],
  });
}

/// Events logged, with their ids.
class SpyEventLog implements EventLog {
  final events = <(String, Map<String, String>)>[];

  @override
  void event(String name, Map<String, String> ids) => events.add((name, ids));
}

/// A correction sync that does nothing: for tests of the attempt queue, where a hand-in would otherwise go on to ask
/// for corrections (and read the token) in the background.
class NoCorrectionSync implements CorrectionSync {
  int runs = 0;

  @override
  Future<void> run() async => runs++;

  @override
  void dispose() {}
}
