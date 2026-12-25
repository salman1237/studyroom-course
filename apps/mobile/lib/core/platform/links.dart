import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Opens a link outside the app (F076): a web page in the browser, a place in the phone's maps app, a number in the
/// dialer (never a call by itself) or an email draft. Through the app's own `admissionaid/links` channel
/// (MainActivity.kt, AppDelegate.swift): no package (Rule G6, Q-35).
abstract interface class LinkOpener {
  /// true when the phone opened it; false when nothing could (the caller says so and copies the link).
  Future<bool> open(Uri uri);
}

class PlatformLinkOpener implements LinkOpener {
  const PlatformLinkOpener();

  static const _channel = MethodChannel('admissionaid/links');
  static const _schemes = {'https', 'http', 'geo', 'tel', 'mailto'};

  @override
  Future<bool> open(Uri uri) async {
    if (!_schemes.contains(uri.scheme)) return false;
    try {
      return await _channel.invokeMethod<bool>('open', {'url': uri.toString()}) ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}

final linkOpenerProvider = Provider<LinkOpener>((ref) => const PlatformLinkOpener());

/// The phone's maps app at [lat], [lng], with [label] as the pin's name: a `geo:` link on Android (any maps app the
/// student has), Apple Maps on iOS.
Uri mapsUri(double lat, double lng, String label, {TargetPlatform? platform}) {
  final at = '${lat.toStringAsFixed(6)},${lng.toStringAsFixed(6)}';
  if ((platform ?? defaultTargetPlatform) == TargetPlatform.iOS) {
    return Uri.https('maps.apple.com', '/', {'ll': at, 'q': label});
  }
  return Uri.parse('geo:$at?q=${Uri.encodeQueryComponent('$at($label)')}');
}

/// `tel:` for a helpline as the guide writes it (`+880 2-9661920`): only the digits and a leading +.
Uri telUri(String phone) => Uri(scheme: 'tel', path: phone.replaceAll(RegExp(r'[^0-9+]'), ''));

Uri mailUri(String email) => Uri(scheme: 'mailto', path: email);
