import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/db/app_database.dart';
import '../core/db/preference_revision.dart';
import 'theme/sheet.dart';

/// A choice from Settings kept on the phone (a drift preference, Data_Model §2) and applied at once, without a restart
/// (FR-9.1). `null` is the default. The saved value is read once at launch; a choice made before it arrives wins.
abstract class SavedChoice<T extends Object> extends Notifier<T?> {
  SavedChoice(this._key);

  final Preference _key;
  bool _chosen = false;

  T? parse(String saved);
  String format(T value);

  @override
  T? build() {
    ref.listen(preferenceRevisionProvider, (_, _) {
      _chosen = false; // the account's choice came back (F134)
      unawaited(_load());
    });
    unawaited(_load());
    return null;
  }

  Future<void> _load() async {
    final String? saved;
    try {
      saved = await ref.read(appDatabaseProvider).preference(_key);
    } on Object {
      return; // unreadable: the default
    }
    if (_chosen || !ref.mounted || saved == null) return;
    state = parse(saved);
  }

  /// Applies [value] now and saves it; throws if it can't be saved (it still applies until the app closes).
  Future<void> set(T? value) async {
    _chosen = true;
    state = value;
    final db = ref.read(appDatabaseProvider);
    if (value == null) {
      await db.clearPreference(_key);
    } else {
      await db.setPreference(_key, format(value));
    }
  }
}

/// The app's language until the student chooses one: Bangla, whatever the phone's language (D-095).
const defaultLocale = Locale('bn');

/// The app language chosen in Settings; [defaultLocale] until one is chosen.
class AppLocale extends SavedChoice<Locale> {
  AppLocale() : super(Preference.language);

  @override
  Locale? build() {
    super.build(); // starts reading the saved one
    return defaultLocale;
  }

  @override
  Locale? parse(String saved) => switch (saved) {
    'en' => const Locale('en'),
    _ => defaultLocale,
  };

  @override
  String format(Locale value) => value.languageCode;
}

final appLocaleProvider = NotifierProvider<AppLocale, Locale?>(AppLocale.new);

/// Light or dark chosen in Settings; `null` follows the phone.
class AppThemeMode extends SavedChoice<ThemeMode> {
  AppThemeMode() : super(Preference.theme);

  @override
  ThemeMode? parse(String saved) => switch (saved) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => null,
  };

  @override
  String format(ThemeMode value) => switch (value) {
    ThemeMode.light => 'light',
    ThemeMode.dark => 'dark',
    ThemeMode.system => 'system',
  };
}

final appThemeModeProvider = NotifierProvider<AppThemeMode, ThemeMode?>(AppThemeMode.new);

/// The colour of the sheet chosen in Settings (F109); `null` is pencil yellow.
class AppSheetColor extends SavedChoice<SheetColor> {
  AppSheetColor() : super(Preference.sheetColor);

  @override
  SheetColor? parse(String saved) => SheetColor.byName(saved);

  @override
  String format(SheetColor value) => value.name;
}

final appSheetColorProvider = NotifierProvider<AppSheetColor, SheetColor?>(AppSheetColor.new);
