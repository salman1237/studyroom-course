import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/campus365_api.dart';
import '../config/app_config.dart';
import 'account_preferences.dart';
import 'private_data.dart';
import 'token_store.dart';

/// Who is using the app (FR-1.1–FR-1.4).
/// A Campus365 token as read for one call, with the session it was read in (so a late refusal can't touch a later
/// session).
typedef SessionToken = ({String token, int generation});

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
    await _enter(await _api.login(email: email, password: password), generation);
  }

  /// F064: [code] and [state] as Google gave them to the browser. Throws like [signIn].
  Future<void> signInWithGoogle({required String code, required String state}) async {
    final generation = ++_generation;
    await _enter(await _api.googleCallback(code: code, state: state), generation);
  }

  /// A first password was set (F064): Settings offers to change it from now on.
  void passwordSet() {
    if (state.value case SignedIn(:final user?)) {
      state = AsyncData(
        SignedIn(
          user: Campus365User(uid: user.uid, username: user.username),
        ),
      );
    }
  }

  Future<void> _enter(String token, int generation) async {
    final user = await _api.me(token);
    if (_stale(generation)) return; // signed out (or in again) meanwhile
    await ref.read(accountPreferencesProvider).signingIn(user.uid);
    await ref.read(privateDataProvider).forgetTarget();
    if (_stale(generation)) return;
    // No earlier token may sit beside this student's uid, even for a moment (a stored token whose clear failed at
    // expiry would pair with it and send their attempts): cleared first, and the sign-in fails if it can't be.
    await _tokens.clear();
    if (_stale(generation)) return;
    await ref.read(privateDataProvider).signedInAs(user.uid);
    if (_stale(generation)) return;
    await _tokens.write(token);
    await ref
        .read(accountPreferencesProvider)
        .signedIn(user.uid, token); // their target and settings, before the app shows (F134)
    if (_stale(generation)) return;
    state = AsyncData(SignedIn(user: user));
  }

  /// The stored token with the session it belongs to, for a call made mid-session; null when there is none (or it
  /// can't be read). Pass it back to [renew] or [expireIf] if the call is refused.
  Future<SessionToken?> currentToken() async {
    final generation = _generation;
    final token = await _storedToken();
    if (token == null || _stale(generation)) return null;
    return (token: token, generation: generation);
  }

  /// Rule I4 for a call refused mid-session (401/403): one refresh. The fresh token is stored and returned; a refresh
  /// that is refused (or can't be stored) ends the session as expired ("Please sign in again") and returns null.
  /// Campus365 unreachable rethrows [Campus365Unavailable]: the caller says so and the session stays.
  ///
  /// Only for the session [refused] was read in: after a sign-out or another sign-in it returns null and changes
  /// nothing (an old student's token must never be stored beside a new student's uid). A token already replaced (by a
  /// refresh that finished meanwhile) returns the stored one without refreshing again. Calls refused at the same time
  /// share one refresh (a second refresh of the same token would be refused once the first has replaced it).
  Future<SessionToken?> renew(SessionToken refused) {
    if (_stale(refused.generation)) return Future.value();
    final running = _renewing;
    if (running != null && running.$1 == refused) return running.$2;
    final renewal = _renew(refused);
    _renewing = (refused, renewal);
    return renewal.whenComplete(() {
      if (identical(_renewing?.$2, renewal)) _renewing = null;
    });
  }

  (SessionToken, Future<SessionToken?>)? _renewing;

  /// Still the session [held] was read in, with [held]'s token stored.
  Future<bool> _holds(SessionToken held) async {
    if (_stale(held.generation)) return false;
    final stored = await _storedToken();
    return !_stale(held.generation) && stored == held.token;
  }

  /// A token stored in [refused]'s session in place of it (a refresh finished meanwhile), or null.
  Future<SessionToken?> _replaced(SessionToken refused) async {
    final stored = await _storedToken();
    if (_stale(refused.generation) || stored == null || stored == refused.token) return null;
    return (token: stored, generation: refused.generation);
  }

  Future<SessionToken?> _renew(SessionToken refused) async {
    final generation = refused.generation;
    final before = await _replaced(refused);
    if (before != null) return before; // replaced meanwhile: use it
    if (!await _holds(refused)) return null; // signed out (or in again), or no token any more
    final String fresh;
    try {
      fresh = await _api.refresh(refused.token);
    } on Campus365Unavailable {
      rethrow;
    } on Exception {
      final meanwhile = await _replaced(refused);
      if (meanwhile != null) return meanwhile;
      if (!_stale(generation)) await expire();
      return null;
    }
    final meanwhile = await _replaced(refused);
    if (meanwhile != null) return meanwhile;
    if (!await _holds(refused)) return null; // signed out (or in again) meanwhile: this refresh is no one's now
    try {
      await _tokens.write(fresh);
    } on Exception {
      if (!_stale(generation)) await expire();
      return null;
    }
    return _stale(generation) ? null : (token: fresh, generation: generation);
  }

  /// [held] refused again after its refresh: back to sign-in with "Please sign in again", unless the session has
  /// moved on (signed out, signed in again, or the token replaced) meanwhile. As at launch, only the token is
  /// cleared; unsent attempts stay for when the student signs in again (D-028).
  Future<void> expireIf(SessionToken held) async {
    if (await _holds(held)) await expire();
  }

  Future<void> expire() async {
    ++_generation;
    await _clearToken();
    state = const AsyncData(SignedOut(reason: SignedOutReason.expired));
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
    ++_generation; // first: whatever runs for this session stops here
    if (state.value is SignedIn) {
      await ref.read(accountPreferencesProvider).signingOut(); // their last choices, with a token read anew (F134)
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
