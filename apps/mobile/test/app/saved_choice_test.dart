// Language and theme from Settings (F044, D-042): applied at once, kept in the on-device database, read at launch.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/locale.dart';
import 'package:studyroom_course/core/db/app_database.dart';

import '../helpers/app_harness.dart';

void main() {
  late AppDatabase db;

  setUp(() => db = memoryDatabase());

  ProviderContainer container() {
    final c = ProviderContainer(overrides: [appDatabaseProvider.overrideWithValue(db)]);
    addTearDown(c.dispose);
    return c;
  }

  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 20));

  test('nothing saved: Bangla (D-095), and the light of the phone', () async {
    final c = container();
    c.read(appLocaleProvider);
    c.read(appThemeModeProvider);
    await settle();
    expect((c.read(appLocaleProvider), c.read(appThemeModeProvider)), (defaultLocale, null));
    expect(defaultLocale, const Locale('bn'));
  });

  test('a saved choice is read at launch', () async {
    await db.setPreference(Preference.language, 'en');
    await db.setPreference(Preference.theme, 'dark');
    final c = container();
    c.read(appLocaleProvider);
    c.read(appThemeModeProvider);
    await settle();
    expect(c.read(appLocaleProvider), const Locale('en'));
    expect(c.read(appThemeModeProvider), ThemeMode.dark);
  });

  test('set applies at once and saves; null forgets', () async {
    final c = container();
    await c.read(appLocaleProvider.notifier).set(const Locale('bn'));
    await c.read(appThemeModeProvider.notifier).set(ThemeMode.light);
    expect(c.read(appLocaleProvider), const Locale('bn'));
    expect(await db.preference(Preference.language), 'bn');
    expect(await db.preference(Preference.theme), 'light');
    await c.read(appLocaleProvider.notifier).set(null);
    await c.read(appThemeModeProvider.notifier).set(null);
    expect(c.read(appLocaleProvider), isNull);
    expect(await db.preference(Preference.language), isNull);
    expect(await db.preference(Preference.theme), isNull);
  });

  test('a choice made before the saved one is read wins', () async {
    await db.setPreference(Preference.language, 'bn');
    final c = container();
    c.read(appLocaleProvider); // starts reading
    await c.read(appLocaleProvider.notifier).set(const Locale('en'));
    await settle();
    expect(c.read(appLocaleProvider), const Locale('en'));
    expect(await db.preference(Preference.language), 'en');
  });

  test('an unknown saved value is the default', () async {
    await db.setPreference(Preference.language, 'fr');
    await db.setPreference(Preference.theme, 'sepia');
    final c = container();
    c.read(appLocaleProvider);
    c.read(appThemeModeProvider);
    await settle();
    expect((c.read(appLocaleProvider), c.read(appThemeModeProvider)), (defaultLocale, null));
    expect(defaultLocale, const Locale('bn'));
  });
}
