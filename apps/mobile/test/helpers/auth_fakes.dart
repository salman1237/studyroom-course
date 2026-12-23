import 'package:dio/dio.dart';
import 'package:studyroom_course/core/api/campus365_api.dart';
import 'package:studyroom_course/core/auth/private_data.dart';
import 'package:studyroom_course/core/auth/token_store.dart';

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

  @override
  Future<String?> read() async {
    if (failRead) throw Exception('unreadable');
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
  bool fail = false;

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

  @override
  Dio get dio => throw UnimplementedError('the fake has no HTTP client');

  @override
  Future<String> login({required String email, required String password}) {
    calls.add('login');
    logins.add((email, password));
    return onLogin();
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
}
