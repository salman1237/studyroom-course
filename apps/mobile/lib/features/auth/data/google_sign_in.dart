import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../core/api/campus365_api.dart';
import '../../../core/auth/session.dart';
import '../../../core/auth/token_store.dart';
import '../../../core/config/app_config.dart';
import '../../../core/platform/auth_return.dart';
import '../../../core/platform/links.dart';

enum GooglePhase { idle, opening, finishing }

enum GoogleFailure { noBrowser, cancelled, old, offline, busy, other }

class GoogleSignInState {
  const GoogleSignInState({this.phase = GooglePhase.idle, this.failure, this.code = ''});

  final GooglePhase phase;
  final GoogleFailure? failure;

  /// For [GoogleFailure.other]: where it stopped and the status, e.g. `start-404`. Nothing about the student.
  final String code;
}

/// Where Google sends the browser back to: course-service's page, which opens the app (F064, D-091). Registered with
/// Campus365 and in Google's console.
String googleReturnUrl(String courseApiBase) => '$courseApiBase/auth/google/callback';

/// The one Google sign-in this phone has started: its `state`, and when. Kept in secure storage because Android may end the
/// app while the browser is in front.
final googlePendingProvider = Provider<TokenStore>(
  (ref) => const SecureTokenStore(FlutterSecureStorage(), key: 'c365_google_pending'),
);

final googleClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Only where the way back is built (Android), and with an https course-service, the address Google knows.
final googleOfferedProvider = Provider<bool>(
  (ref) =>
      defaultTargetPlatform == TargetPlatform.android &&
      ref.watch(appConfigProvider).courseApiBase.startsWith('https://'),
);

/// "Continue with Google" (F064, FR-1.5): Campus365 gives Google's address, the phone's browser opens it, the browser comes
/// back with a code, and Campus365 turns the code into the same token a password gives. Google refuses a web view, so it
/// is the browser. An answer counts only if it carries the `state` of the sign-in just started here, once, within
/// [lifetime]: anyone can send the app a link, and a stranger's code would sign the student in to the stranger's account.
class GoogleSignIn extends Notifier<GoogleSignInState> {
  static const lifetime = Duration(minutes: 15);

  Campus365Api get _api => ref.read(campus365ApiProvider);
  TokenStore get _pending => ref.read(googlePendingProvider);

  @override
  GoogleSignInState build() {
    final returns = ref.watch(authReturnsProvider)..onReturned = _returned;
    ref.onDispose(() => returns.onReturned = null);
    ref.listen(sessionProvider, (_, next) {
      // someone is in, this way or another: an old failure must not stand on the next sign-in page
      if (next.value is! SignedOut && state.phase != GooglePhase.finishing) state = const GoogleSignInState();
    });
    Future.microtask(_returned); // the answer may have started the app
    return const GoogleSignInState();
  }

  Future<void> start() async {
    if (state.phase != GooglePhase.idle) return;
    state = const GoogleSignInState(phase: GooglePhase.opening);
    GoogleSignInState end;
    try {
      final back = googleReturnUrl(ref.read(appConfigProvider).courseApiBase);
      final page = await _api.googleSignInPage(returnUrl: back);
      await _pending.write(
        jsonEncode({
          'state': page.queryParameters['state'],
          'at': ref.read(googleClockProvider)().toUtc().toIso8601String(),
        }),
      );
      final opened = await ref.read(linkOpenerProvider).open(page);
      end = opened ? const GoogleSignInState() : const GoogleSignInState(failure: GoogleFailure.noBrowser);
    } on Campus365Exception catch (error) {
      end = _failed('start', error);
    } on Exception {
      end = const GoogleSignInState(failure: GoogleFailure.other, code: 'start-store');
    }
    if (ref.mounted) state = end;
  }

  Future<void> _returned() async {
    if (!ref.mounted) return;
    final link = await ref.read(authReturnsProvider).take();
    if (link == null || !ref.mounted || state.phase == GooglePhase.finishing) return;
    if (ref.read(sessionProvider).value is SignedIn) return;
    final Map<String, String> given;
    try {
      given = link.queryParameters;
    } on Object {
      return; // bytes that are no text: not from Google
    }
    final known = await _takePending(given['state']);
    if (!ref.mounted) return;
    if (known == null) {
      state = const GoogleSignInState(failure: GoogleFailure.old);
      return;
    }
    final code = given['code'];
    if (code == null || code.isEmpty) {
      state = given['error'] == 'access_denied'
          ? const GoogleSignInState(failure: GoogleFailure.cancelled)
          : const GoogleSignInState(failure: GoogleFailure.other, code: 'google');
      return;
    }
    state = const GoogleSignInState(phase: GooglePhase.finishing);
    GoogleSignInState end;
    try {
      await ref.read(sessionProvider.notifier).signInWithGoogle(code: code, state: known);
      end = const GoogleSignInState();
    } on Campus365Exception catch (error) {
      end = _failed('finish', error);
    } on Exception {
      end = const GoogleSignInState(failure: GoogleFailure.other, code: 'finish-store');
    }
    if (ref.mounted) state = end;
  }

  /// The started sign-in's `state` if it is [given] and not too old, taken once. Another one leaves it where it is: a link
  /// from some web page must not end the sign-in the student is in the middle of.
  Future<String?> _takePending(String? given) async {
    try {
      final raw = await _pending.read();
      final saved = raw == null ? null : jsonDecode(raw);
      if (saved case {'state': final String value, 'at': final String at} when value == given) {
        await _pending.clear();
        final age = ref.read(googleClockProvider)().toUtc().difference(DateTime.parse(at));
        if (!age.isNegative && age <= lifetime) return value;
      }
    } on Exception {
      // unreadable: as if none was started
    }
    return null;
  }

  GoogleSignInState _failed(String where, Campus365Exception error) => switch (error) {
    Campus365Unavailable(status: null) => const GoogleSignInState(failure: GoogleFailure.offline),
    Campus365Unavailable() => const GoogleSignInState(failure: GoogleFailure.busy),
    Campus365ShapeError() => GoogleSignInState(failure: GoogleFailure.other, code: '$where-answer'),
    _ => GoogleSignInState(failure: GoogleFailure.other, code: '$where-${error.status ?? 'refused'}'),
  };
}

final googleSignInProvider = NotifierProvider<GoogleSignIn, GoogleSignInState>(GoogleSignIn.new);
