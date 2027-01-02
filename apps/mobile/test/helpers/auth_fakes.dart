import 'dart:async';

import 'package:dio/dio.dart';
import 'package:studyroom_course/core/api/campus365_api.dart';
import 'package:studyroom_course/core/auth/private_data.dart';
import 'package:studyroom_course/core/auth/token_store.dart';
import 'package:studyroom_course/core/db/target_store.dart';

/// Synthetic values only (Campus365_Integration §7): never a real token or account.
const testUid = '00000000-0000-4000-8000-000000000001';
const testUser = Campus365User(uid: testUid, username: 'test-student');
const testEmail = 'test@example.com';
const testPassword = 'test-password';

class MemoryTokenStore implements TokenStore {
  MemoryTokenStore([this.token]);

  String? token;
  bool failRead = false;
  bool failWrite = false;
  bool failClear = false;

  /// Called on every read (a test can change [token] there, as a refresh between two reads would).
  void Function()? onRead;

  @override
  Future<String?> read() async {
    if (failRead) throw Exception('unreadable');
    onRead?.call();
    return token;
  }

  @override
  Future<void> write(String token) async {
    if (failWrite) throw Exception('unwritable');
    this.token = token;
  }

  @override
  Future<void> clear() async {
    if (failClear) throw Exception('unclearable');
    token = null;
  }
}

/// Counts wipes; clears the token like the real one unless [fail] is set.
class SpyPrivateData implements PrivateData {
  SpyPrivateData(this.tokens);

  final MemoryTokenStore tokens;
  int wipes = 0;
  int targetForgets = 0;
  bool fail = false;

  @override
  Future<void> forgetTarget() async => targetForgets++;

  /// uids passed to [signedInAs] and [confirmedAs], in order.
  final signedInAsUids = <String>[];
  final confirmedAsUids = <String>[];

  /// The token stored when [signedInAs] ran (a sign-in must clear other students' exams before saving its token).
  final tokenAtSignedInAs = <String?>[];

  /// Makes [signedInAs] throw (its exams can't be cleared): the sign-in must fail and save no token.
  bool failSignedInAs = false;

  @override
  Future<void> signedInAs(String uid) async {
    signedInAsUids.add(uid);
    tokenAtSignedInAs.add(tokens.token);
    if (failSignedInAs) throw Exception('exams not cleared');
  }

  @override
  Future<void> confirmedAs(String uid) async => confirmedAsUids.add(uid);

  @override
  Future<void> wipe() async {
    wipes++;
    if (fail) throw Exception('wipe failed');
    await tokens.clear();
  }
}

typedef Answer<T> = Future<T> Function();

/// A Campus365 API whose answers each test sets; records every call (endpoint + token, never a password).
class FakeCampus365Api implements Campus365Api {
  final calls = <String>[];
  final logins = <(String, String)>[];
  Answer<String> onLogin = () async => 'test-token';
  Answer<String> onRefresh = () async => throw const Campus365Unauthorized('refresh', 401);
  Map<String, Answer<Campus365User>> meByToken = {'test-token': () async => testUser};
  Answer<void> onLogout = () async {};

  /// Accounts asked for (F116), and the emails asked for: (which, address).
  final signUps = <NewAccount>[];
  final emails = <(String, String)>[];
  Answer<void> onSignUp = () async {};
  Answer<void> onEmail = () async {};

  /// Password changes asked for (F117): (token, current, new).
  final passwordChanges = <(String, String, String)>[];
  Answer<void> Function(String token)? onChangePassword;

  @override
  Dio get dio => throw UnimplementedError('the fake has no HTTP client');

  @override
  Future<String> login({required String email, required String password}) {
    calls.add('login');
    logins.add((email, password));
    return onLogin();
  }

  @override
  Future<void> signUp(NewAccount account) {
    calls.add('signup');
    signUps.add(account);
    return onSignUp();
  }

  @override
  Future<void> resendVerification(String email) {
    calls.add('resend_verification');
    emails.add(('confirm', email));
    return onEmail();
  }

  @override
  Future<void> requestPasswordReset(String email) {
    calls.add('password_reset_request');
    emails.add(('reset', email));
    return onEmail();
  }

  @override
  Future<void> changePassword(String token, {required String current, required String next}) {
    calls.add('change_password $token');
    passwordChanges.add((token, current, next));
    return onChangePassword?.call(token)() ?? Future.value();
  }

  /// "Continue with Google" (F064): the return addresses asked with, and the (code, state) pairs handed in.
  final googlePages = <String>[];
  final googleCodes = <(String, String)>[];
  Answer<Uri>? onGooglePage;
  Answer<String> onGoogleCallback = () async => 'test-token';

  @override
  Future<Uri> googleSignInPage({required String returnUrl}) {
    calls.add('google_login');
    googlePages.add(returnUrl);
    return onGooglePage?.call() ??
        Future.value(
          Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {'redirect_uri': returnUrl, 'state': 'test-state'}),
        );
  }

  @override
  Future<String> googleCallback({required String code, required String state}) {
    calls.add('google_callback');
    googleCodes.add((code, state));
    return onGoogleCallback();
  }

  /// First passwords set: (token, password).
  final firstPasswords = <(String, String)>[];
  Answer<void> onSetPassword = () async {};

  @override
  Future<void> setPassword(String token, String password) {
    calls.add('set_password $token');
    firstPasswords.add((token, password));
    return onSetPassword();
  }

  @override
  Future<String> refresh(String token) {
    calls.add('refresh $token');
    return onRefresh();
  }

  @override
  Future<Campus365User> me(String token) {
    calls.add('me $token');
    final answer = meByToken[token];
    return answer == null ? Future.error(const Campus365Unauthorized('me', 401)) : answer();
  }

  @override
  Future<void> logout(String token) {
    calls.add('logout $token');
    return onLogout();
  }

  /// `POST /study-libraries/{id}/join` (F128): recorded in [calls]; [onJoin] answers (throw to fail).
  Answer<void> onJoin = () async {};

  @override
  Future<void> joinStudyRoom(String token, String roomId) {
    calls.add('join $roomId $token');
    return onJoin();
  }

  /// timeframe → the leaderboard served for it; one missing is a 4xx (`Campus365RequestError`). [leaderboardToken]
  /// is the only token accepted (else 401).
  Map<String, Answer<Leaderboard>> leaderboards = {};
  String leaderboardToken = 'test-token';

  @override
  Future<Leaderboard> studyRoomLeaderboard(String token, {required String timeframe, int page = 1, int perPage = 20}) {
    calls.add('leaderboard $timeframe $token');
    if (token != leaderboardToken) return Future.error(const Campus365Unauthorized('leaderboard', 401));
    final answer = leaderboards[timeframe];
    return answer == null ? Future.error(const Campus365RequestError('leaderboard', 422)) : answer();
  }
}

/// The chosen target in memory (F031). `DU-A-bn` is a made-up choice for tests that need one.
class MemoryTargetStore implements TargetStore {
  MemoryTargetStore([this.courseId]);

  String? courseId;
  bool failRead = false;
  bool failWrite = false;
  bool failClear = false;
  int writes = 0;
  int reads = 0;
  int clears = 0;

  /// When set, a write waits for it (a slow save).
  Completer<void>? holdWrite;

  @override
  Future<String?> read() async {
    reads++;
    if (failRead) throw Exception('unreadable');
    return courseId;
  }

  @override
  Future<void> write(String courseId) async {
    writes++;
    await holdWrite?.future;
    if (failWrite) throw Exception('unwritable');
    this.courseId = courseId;
  }

  @override
  Future<void> clear() async {
    clears++;
    if (failClear) throw Exception('uncleared');
    courseId = null;
  }
}
