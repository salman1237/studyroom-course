import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/campus365_api.dart';
import '../config/app_config.dart';
import 'private_data.dart';
import 'token_store.dart';

/// Who is using the app (FR-1.1–FR-1.4).
sealed class Session {
  const Session();
}

enum SignedOutReason { expired }

final class SignedOut extends Session {
  const SignedOut({this.reason});

  /// `expired`: a stored token was refused and could not be refreshed: "Please sign in again."
  final SignedOutReason? reason;
}

/// "Try the demo" (FR-1.2): bundled demo sets, nothing synced, a Demo badge everywhere. Only when DEMO_MODE is on.
final class GuestSession extends Session {
  const GuestSession();
}

final class SignedIn extends Session {
  const SignedIn({required this.user});

  /// `null` when Campus365 couldn't be reached at launch: the stored token is kept and the app works offline
  /// (Rule I5); course-service checks the token on every call anyway.
  final Campus365User? user;
}

/// Launch check and sign-in/out. The state is never an error: every failure maps to a [Session], storage failures
/// included, and the provider never retries (a retried launch check would refresh again).
///
/// Each launch check, sign-in and sign-out takes a new generation; one that finishes after a newer one started changes
/// nothing (no token written or cleared, no state set), so a slow launch check can't undo a sign-in and a sign-out
/// can't be undone by a sign-in still in flight.
class SessionController extends AsyncNotifier<Session> {
  static const _logoutTimeout = Duration(seconds: 5);

  int _generation = 0;

  Campus365Api get _api => ref.read(campus365ApiProvider);
  TokenStore get _tokens => ref.read(tokenStoreProvider);

  @override
  Future<Session> build() async {
    final generation = ++_generation;
    final token = await _storedToken(); // unreadable storage (e.g. a key lost after a restore) reads as none
    if (token == null) return const SignedOut();
    final session = await _check(token, generation);
    if (session case SignedIn(:final user?) when !_stale(generation)) {
      await ref.read(privateDataProvider).confirmedAs(user.uid);
    }
    // a sign-in or sign-out finished meanwhile: keep its state
    return generation == _generation ? session : (state.value ?? session);
  }

  bool _stale(int generation) => generation != _generation;

  Future<String?> _storedToken() async {
    try {
      return await _tokens.read();
    } on Exception {
      return null;
    }
  }

  Future<void> _clearToken() async {
    try {
      await _tokens.clear();
    } on Exception {
      // nothing else to do: the token was refused anyway, and an unreadable store reads as signed out
    }
  }

  /// FR-1.3: `/auth/me`; a refused token is refreshed once, else back to sign-in. Campus365 accepting the token (a
  /// 2xx, even with an unknown body) or being unreachable keeps the student signed in offline. Expiry clears the
  /// token only: the student's unsent attempts stay for when they sign in again (D-028).
  Future<Session> _check(String token, int generation) async {
    try {
      return SignedIn(user: await _api.me(token));
    } on Campus365Unauthorized {
      // fall through to one refresh
    } on Campus365Exception {
      return const SignedIn(user: null);
    }
    final String fresh;
    try {
      fresh = await _api.refresh(token);
    } on Campus365Unavailable {
      return const SignedIn(user: null);
    } on Exception {
      if (!_stale(generation)) await _clearToken();
      return const SignedOut(reason: SignedOutReason.expired);
    }
    if (_stale(generation)) return const SignedOut();
    try {
      await _tokens.write(fresh);
    } on Exception {
      await _clearToken();
      return const SignedOut(reason: SignedOutReason.expired);
    }
    try {
      return SignedIn(user: await _api.me(fresh));
    } on Campus365Unauthorized {
      if (!_stale(generation)) await _clearToken();
      return const SignedOut(reason: SignedOutReason.expired);
    } on Campus365Exception {
      return const SignedIn(user: null); // same as the first check: accepted or unreachable
    }
  }

  /// FR-1.1. Throws a [Campus365Exception] (or the storage error) for the screen to explain; nothing is stored then.
  Future<void> signIn({required String email, required String password}) async {
    final generation = ++_generation;
    final token = await _api.login(email: email, password: password);
    final user = await _api.me(token);
    if (_stale(generation)) return; // signed out (or in again) meanwhile
    await ref.read(privateDataProvider).forgetTarget();
    if (_stale(generation)) return;
    // No earlier token may sit beside this student's uid, even for a moment (a stored token whose clear failed at
    // expiry would pair with it and send their attempts): cleared first, and the sign-in fails if it can't be.
    await _tokens.clear();
    if (_stale(generation)) return;
    await ref.read(privateDataProvider).signedInAs(user.uid);
    if (_stale(generation)) return;
    await _tokens.write(token);
    state = AsyncData(SignedIn(user: user));
  }

  /// FR-1.2.
  void enterDemo() {
    if (!ref.read(appConfigProvider).demoMode) return;
    ++_generation;
    state = const AsyncData(GuestSession());
  }

  /// FR-1.4: logout (best effort, short timeout), then wipe the token and private data (Rule B6). The session ends
  /// even if the wipe fails; the error is rethrown so the screen can say so.
  Future<void> signOut() async {
    ++_generation;
    if (state.value is SignedIn) {
      final token = await _storedToken();
      if (token != null) {
        try {
          await _api.logout(token).timeout(_logoutTimeout);
        } on Exception {
          // best effort: the token is wiped below either way
        }
      }
    }
    try {
      await ref.read(privateDataProvider).wipe();
    } finally {
      state = const AsyncData(SignedOut());
    }
  }
}

final sessionProvider = AsyncNotifierProvider<SessionController, Session>(
  SessionController.new,
  retry: (_, _) => null, // never re-run the launch check on its own (it calls refresh)
);
