import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// The app language chosen in Settings; `null` follows the device (EN or BN, else EN).
class AppLocale extends Notifier<Locale?> {
  @override
  Locale? build() => null;

  void set(Locale? locale) => state = locale;
}

final appLocaleProvider = NotifierProvider<AppLocale, Locale?>(AppLocale.new);

/// The first device language the app supports (by language code), else English. Flutter's default would fall back to
/// the first supported locale, which gen-l10n sorts as Bangla.
Locale resolveAppLocale(List<Locale>? deviceLocales, Iterable<Locale> supported) {
  for (final device in deviceLocales ?? const <Locale>[]) {
    for (final candidate in supported) {
      if (candidate.languageCode == device.languageCode) return candidate;
    }
  }
  return const Locale('en');
}
