// F134: a student's choices live with their account: they come back at the next sign-in, here or on another phone, and a
// change is sent; never another student's, and never in the way of signing in or out.
import 'dart:async';

import 'package:material_ui/material_ui.dart' show Locale, ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/app/locale.dart';
import 'package:studyroom_course/app/theme/sheet.dart';
import 'package:studyroom_course/core/api/campus365_api.dart';
import 'package:studyroom_course/core/api/course_api.dart';
import 'package:studyroom_course/core/auth/account_preferences.dart';
import 'package:studyroom_course/core/auth/session.dart';
import 'package:studyroom_course/core/auth/token_store.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/features/onboarding/data/target_controller.dart';
import 'package:studyroom_course/features/papers/data/saved_papers.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/auth_fakes.dart';
import '../../helpers/sync_fakes.dart';

void main() {
  late FakeCampus365Api c365;
  late FakeCourseApi api;
  late AppDatabase db;
  late MemoryTokenStore tokens;

  setUp(() {
    c365 = FakeCampus365Api();
    api = FakeCourseApi();
    db = memoryDatabase();
    tokens = MemoryTokenStore();
  });

  /// A phone with [database]; the same one again is the app opened again.
  Future<ProviderContainer> phone([AppDatabase? database]) async {
    final container = ProviderContainer(
      overrides: [
        campus365ApiProvider.overrideWithValue(c365),
        courseApiProvider.overrideWithValue(api),
        tokenStoreProvider.overrideWithValue(tokens),
        uidStoreProvider.overrideWithValue(MemoryTokenStore()),
        appDatabaseProvider.overrideWithValue(database ?? db),
      ],
    );
    addTearDown(container.dispose);
    await container.read(sessionProvider.future);
    return container;
  }

  Future<void> signIn(ProviderContainer phone) =>
      phone.read(sessionProvider.notifier).signIn(email: testEmail, password: testPassword);

  /// Past the pause after a change.
  Future<void> wait(WidgetTester tester) => tester.pump(const Duration(seconds: 2));

  testWidgets('signed out and in again: the target, saved papers and settings are as they were', (tester) async {
    final app = await phone();
    await signIn(app);
    await app.read(targetProvider.future);
    await app.read(targetProvider.notifier).choose('JU-D-bn');
    await app.read(savedPapersProvider.notifier).toggle('JU_D_2021-22_S2');
    await app.read(appLocaleProvider.notifier).set(const Locale('en'));
    await app.read(sessionProvider.notifier).signOut();
    expect(api.keptChoices!['targetCourseId'], 'JU-D-bn', reason: 'sent before the phone was cleared');
    expect(await db.preference(Preference.targetCourseId), isNull);
    expect(await db.preference(Preference.savedPapers), isNull);

    await signIn(app);
    expect(await app.read(targetProvider.future), 'JU-D-bn');
    expect(await app.read(savedPapersProvider.future), {'JU_D_2021-22_S2'});
    await wait(tester);
  });

  testWidgets('on another phone: the same, and its language and colour change at once', (tester) async {
    api.keptChoices = {
      'targetCourseId': 'JU-D-bn',
      'language': 'en',
      'sheetColor': SheetColor.values.last.name,
      'reminderFrequency': 'off',
      'somethingNew': 'x', // from a later version of the app: left alone
    };
    final app = await phone();
    app
      ..listen(appLocaleProvider, (_, _) {})
      ..listen(appSheetColorProvider, (_, _) {});
    await signIn(app);
    await tester.pump();
    expect(app.read(appLocaleProvider), const Locale('en'));
    expect(app.read(appSheetColorProvider), SheetColor.values.last);
    expect(await app.read(targetProvider.future), 'JU-D-bn');
    expect(await db.preference(Preference.reminderFrequency), 'off');
    await wait(tester);
    expect(api.changedChoices, isEmpty, reason: 'nothing changed');
  });

  testWidgets('a change is sent once, a moment later, all of them together', (tester) async {
    final app = await phone();
    await signIn(app);
    await app.read(targetProvider.future);
    await app.read(targetProvider.notifier).choose('DU-A-bn');
    await app.read(appLocaleProvider.notifier).set(const Locale('en'));
    expect(api.changedChoices, isEmpty);
    await wait(tester);
    expect(api.changedChoices, [
      {'targetCourseId': 'DU-A-bn', 'language': 'en'},
    ]);
  });

  testWidgets('without a connection it is kept, and sent when the app opens again', (tester) async {
    final app = await phone();
    await signIn(app);
    await app.read(targetProvider.future);
    api.onChoices = () async => throw const CourseApiUnavailable('preferences');
    await app.read(targetProvider.notifier).choose('DU-B-bn');
    await wait(tester);
    app.dispose();
    api.onChoices = () async {};
    final again = await phone();
    await again.read(accountPreferencesProvider).start();
    expect(api.keptChoices, {'targetCourseId': 'DU-B-bn'});
  });

  testWidgets("a slow server never stops a sign-in; a choice made meanwhile wins, saved papers are put together", (
    tester,
  ) async {
    api.keptChoices = {'targetCourseId': 'JU-D-bn', 'theme': 'dark', 'savedPapers': '["P1","P2"]'};
    final never = Completer<void>();
    api.onChoices = () => never.future;
    final app = await phone();
    final signingIn = signIn(app);
    await tester.pump();
    await tester.pump(AccountPreferences.patience + const Duration(seconds: 1));
    await signingIn;
    expect(app.read(sessionProvider).value, isA<SignedIn>());
    await app.read(targetProvider.future);
    await app.read(targetProvider.notifier).choose('DU-A-bn'); // chosen meanwhile
    await app.read(savedPapersProvider.notifier).toggle('P9');
    await wait(tester);
    expect(api.changedChoices, isEmpty, reason: "the account's were never seen");
    api.onChoices = () async {};
    await app.read(accountPreferencesProvider).start();
    await wait(tester);
    expect(await app.read(targetProvider.future), 'DU-A-bn');
    expect(await db.preference(Preference.theme), 'dark');
    expect(await app.read(savedPapersProvider.future), {'P1', 'P2', 'P9'});
    expect(api.keptChoices, {'targetCourseId': 'DU-A-bn', 'theme': 'dark', 'savedPapers': '["P1","P2","P9"]'});
  });

  group('two students on one phone', () {
    const another = Campus365User(uid: 'another-uid', username: 'another');

    /// The first student sets everything and signs out; then the other signs in with [theirs] kept.
    Future<ProviderContainer> afterAnother(
      WidgetTester tester,
      Map<String, String>? theirs, {
      bool fails = false,
    }) async {
      final app = await phone();
      await signIn(app);
      await app.read(targetProvider.future);
      await app.read(targetProvider.notifier).choose('JU-D-bn');
      await app.read(appLocaleProvider.notifier).set(const Locale('en'));
      await app.read(appThemeModeProvider.notifier).set(ThemeMode.dark);
      await app.read(sessionProvider.notifier).signOut();
      expect(api.keptChoices, {'targetCourseId': 'JU-D-bn', 'language': 'en', 'theme': 'dark'});
      api
        ..keptChoices = theirs
        ..changedChoices.clear();
      c365.meByToken['test-token'] = () async => another;
      if (fails) api.onChoices = () async => throw const CourseApiUnavailable('preferences');
      await signIn(app);
      return app;
    }

    testWidgets("the first one's settings never reach the other's account", (tester) async {
      for (final fails in [false, true]) {
        api.onChoices = () async {};
        c365.meByToken['test-token'] = () async => testUser;
        final app = await afterAnother(tester, {'language': 'bn', 'reminderFrequency': 'daily'}, fails: fails);
        api.onChoices = () async {};
        await app.read(accountPreferencesProvider).start();
        await wait(tester);
        expect(api.changedChoices, isEmpty);
        expect(api.keptChoices, {'language': 'bn', 'reminderFrequency': 'daily'});
        expect(await db.preference(Preference.language), 'bn');
        expect(await db.preference(Preference.theme), isNull, reason: 'the other follows the phone');
        expect(await app.read(targetProvider.future), isNull);
        await app.read(sessionProvider.notifier).signOut();
        api.keptChoices = null;
        app.dispose();
      }
    });

    testWidgets('a new account leaves the phone as it is, and keeps only what it changes', (tester) async {
      final app = await afterAnother(tester, null);
      expect(await db.preference(Preference.theme), 'dark');
      await app.read(targetProvider.future);
      await app.read(targetProvider.notifier).choose('DU-A-bn');
      await wait(tester);
      expect(api.keptChoices, {'targetCourseId': 'DU-A-bn'});
    });
  });

  testWidgets('back to the default is kept too, and reaches another phone', (tester) async {
    api.keptChoices = {'theme': 'dark', 'language': 'en'};
    final app = await phone();
    await signIn(app);
    await app.read(appThemeModeProvider.notifier).set(null); // like the phone
    await wait(tester);
    expect(api.changedChoices, [
      {'theme': null},
    ]);
    final other = memoryDatabase();
    await other.setPreference(Preference.theme, 'dark');
    tokens = MemoryTokenStore();
    final second = await phone(other);
    await signIn(second);
    expect(await other.preference(Preference.theme), isNull);
    expect(await other.preference(Preference.language), 'en');
  });

  testWidgets('changed offline, then the session expired: it is still theirs when they sign in again', (tester) async {
    api.keptChoices = {'targetCourseId': 'JU-D-bn', 'savedPapers': '["P1"]'};
    final app = await phone();
    await signIn(app);
    await app.read(targetProvider.future);
    api.onChoices = () async => throw const CourseApiUnavailable('preferences');
    await app.read(targetProvider.notifier).choose('DU-B-bn');
    await wait(tester);
    await app.read(sessionProvider.notifier).expire();
    api.onChoices = () async {};
    await signIn(app);
    expect(await app.read(targetProvider.future), 'DU-B-bn');
    await wait(tester);
    expect(api.keptChoices, {'targetCourseId': 'DU-B-bn', 'savedPapers': '["P1"]'});
  });

  testWidgets('one request at a time: a slow older one never lands last', (tester) async {
    final app = await phone();
    await signIn(app);
    await app.read(targetProvider.future);
    final slow = Completer<void>();
    api.onChoices = () => slow.future;
    await app.read(targetProvider.notifier).choose('DU-A-bn');
    await wait(tester);
    await app.read(targetProvider.notifier).choose('DU-B-bn');
    await wait(tester);
    expect(api.changedChoices, isEmpty);
    slow.complete();
    await wait(tester);
    expect(api.changedChoices.last, {'targetCourseId': 'DU-B-bn'});
    expect(api.keptChoices, {'targetCourseId': 'DU-B-bn'});
  });

  testWidgets('an account being deleted sends nothing at its sign-out', (tester) async {
    final app = await phone();
    await signIn(app);
    await app.read(targetProvider.future);
    await app.read(targetProvider.notifier).choose('DU-A-bn');
    await app.read(accountPreferencesProvider).forget();
    await app.read(sessionProvider.notifier).signOut();
    await wait(tester);
    expect(api.changedChoices, isEmpty);
  });

  testWidgets('the app updated while signed in: the target and saved papers go up, a shared setting does not', (
    tester,
  ) async {
    tokens.token = 'test-token';
    await db.setPreference(Preference.targetCourseId, 'JU-D-bn');
    await db.setPreference(Preference.language, 'en');
    final app = await phone();
    await app.read(accountPreferencesProvider).start();
    expect(api.keptChoices, {'targetCourseId': 'JU-D-bn'});
    await wait(tester);
  });

  testWidgets('signed out, nothing is asked or sent; no uid is kept in the plain preferences', (tester) async {
    final app = await phone();
    api.onChoices = () async => fail('asked');
    await app.read(accountPreferencesProvider).start();
    await app.read(appLocaleProvider.notifier).set(const Locale('en'));
    await wait(tester);
    api.onChoices = () async {};
    await signIn(app);
    expect(await db.preference(Preference.choicesKept), isNot(contains(testUid)));
    await wait(tester);
    expect(api.changedChoices, isEmpty);
  });
}
