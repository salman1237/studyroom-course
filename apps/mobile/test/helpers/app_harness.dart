import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyroom_course/app/app.dart';
import 'package:studyroom_course/app/locale.dart';
import 'package:studyroom_course/core/api/campus365_api.dart';
import 'package:studyroom_course/core/auth/private_data.dart';
import 'package:studyroom_course/core/auth/token_store.dart';
import 'package:studyroom_course/core/config/app_config.dart';

import 'auth_fakes.dart';

class FixedLocale extends AppLocale {
  FixedLocale(this._locale);
  final Locale _locale;

  @override
  Locale? build() => _locale;
}

const testConfig = AppConfig(courseApiBase: 'http://course.test', c365ApiBase: 'https://c365.test', demoMode: true);

/// The whole app (router, session, theme) with fake Campus365 and token storage. A stored `test-token` (the
/// default) signs in at launch; `token: null` starts at the sign-in screen.
Future<void> pumpApp(
  WidgetTester tester, {
  Locale? locale = const Locale('en'),
  double textScale = 1,
  String? token = 'test-token',
  FakeCampus365Api? api,
  MemoryTokenStore? tokens,
  AppConfig config = testConfig,
  SpyPrivateData? privateData,
}) async {
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        if (locale != null) appLocaleProvider.overrideWith(() => FixedLocale(locale)),
        campus365ApiProvider.overrideWithValue(api ?? FakeCampus365Api()),
        tokenStoreProvider.overrideWithValue(tokens ?? MemoryTokenStore(token)),
        appConfigProvider.overrideWithValue(config),
        if (privateData != null) privateDataProvider.overrideWithValue(privateData),
      ],
      child: const App(),
    ),
  );
  await tester.pumpAndSettle();
}

/// Like [pumpApp] but stops after the first frame, for screens shown while something is pending.
Future<void> pumpAppNoSettle(
  WidgetTester tester, {
  required FakeCampus365Api api,
  required MemoryTokenStore tokens,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appLocaleProvider.overrideWith(() => FixedLocale(const Locale('en'))),
        campus365ApiProvider.overrideWithValue(api),
        tokenStoreProvider.overrideWithValue(tokens),
        appConfigProvider.overrideWithValue(testConfig),
      ],
      child: const App(),
    ),
  );
  await tester.pump();
}
