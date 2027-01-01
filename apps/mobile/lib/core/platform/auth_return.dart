import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What the browser came back to the app with after "Continue with Google" (F064): `admissionaid://auth/google?code=…`.
/// Through the app's own `admissionaid/auth_return` channel (MainActivity.kt), never as a route, so the code can't reach
/// the navigation history or a log.
abstract interface class AuthReturns {
  /// The last answer, given once; null when there is none.
  Future<Uri?> take();

  /// Called each time one arrives while the app runs (an answer that started the app is only in [take]).
  set onReturned(void Function()? listener);
}

class PlatformAuthReturns implements AuthReturns {
  PlatformAuthReturns() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'returned') _listener?.call();
    });
  }

  static const _channel = MethodChannel('admissionaid/auth_return');
  void Function()? _listener;

  @override
  set onReturned(void Function()? listener) => _listener = listener;

  @override
  Future<Uri?> take() async {
    try {
      final link = await _channel.invokeMethod<String>('take');
      return link == null ? null : Uri.tryParse(link);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}

final authReturnsProvider = Provider<AuthReturns>((ref) => PlatformAuthReturns());
