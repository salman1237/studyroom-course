// F093: bookmarked papers are stored on the phone as a drift preference, read again with each session, toggled with
// the store saved first, and wiped at sign-out (and at a sign-in from the form) with the student's other data.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/core/auth/private_data.dart';
import 'package:studyroom_course/core/auth/session.dart';
import 'package:studyroom_course/core/auth/token_store.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/core/db/exam_store.dart';
import 'package:studyroom_course/core/db/saved_papers_store.dart';
import 'package:studyroom_course/core/db/target_store.dart';
import 'package:studyroom_course/features/papers/data/saved_papers.dart';

import '../../../helpers/app_harness.dart';
import '../../../helpers/auth_fakes.dart';
import '../../../helpers/papers_fakes.dart';

class FixedSession extends SessionController {
  FixedSession(this._session);
  final Session _session;

  @override
  Future<Session> build() async => _session;

  void set(Session session) => state = AsyncData(session);
}

void main() {
  group('the store (a drift preference)', () {
    late AppDatabase db;
    late DbSavedPapersStore store;
    setUp(() {
      db = memoryDatabase();
      store = DbSavedPapersStore(db);
    });

    test('nothing saved reads as none; a write is read back; clear removes it', () async {
      expect(await store.read(), isEmpty);
      await store.write({'DU_A_2025-26', 'DU_A_2024-25'});
      expect(await store.read(), {'DU_A_2025-26', 'DU_A_2024-25'});
      expect(await db.preference(Preference.savedPapers), '["DU_A_2024-25","DU_A_2025-26"]', reason: 'sorted JSON');
      await store.clear();
      expect(await store.read(), isEmpty);
      expect(await db.preference(Preference.savedPapers), isNull);
    });

    test('writing none removes the preference', () async {
      await store.write({'A'});
      await store.write({});
      expect(await db.preference(Preference.savedPapers), isNull);
    });

    test('a stored value that is not a list of note codes reads as none, or keeps only the note codes', () async {
      for (final (text, expected) in [
        ('not json', <String>{}),
        ('{"a": 1}', <String>{}),
        ('"A"', <String>{}),
        ('["A", 2, null, "B"]', {'A', 'B'}),
      ]) {
        await db.setPreference(Preference.savedPapers, text);
        expect(await store.read(), expected, reason: text);
      }
    });

    test('other preferences are untouched', () async {
      await db.setPreference(Preference.targetCourseId, 'DU-A-bn');
      await store.write({'A'});
      await store.clear();
      expect(await db.preference(Preference.targetCourseId), 'DU-A-bn');
    });
  });

  group('the controller', () {
    late MemorySavedPapersStore store;
    setUp(() => store = MemorySavedPapersStore({'A'}));

    ProviderContainer container(Session session) {
      final c = ProviderContainer(
        overrides: [
          sessionProvider.overrideWith(() => FixedSession(session)),
          savedPapersStoreProvider.overrideWithValue(store),
          appDatabaseProvider.overrideWithValue(memoryDatabase()),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    test('signed in or in the demo: what is stored', () async {
      for (final session in [const SignedIn(user: testUser), const GuestSession()]) {
        final c = container(session);
        await c.read(sessionProvider.future);
        expect(await c.read(savedPapersProvider.future), {'A'}, reason: '$session');
      }
    });

    test('signed out: none, without reading the store', () async {
      final c = container(const SignedOut());
      await c.read(sessionProvider.future);
      expect(await c.read(savedPapersProvider.future), isEmpty);
      expect(store.reads, 0);
    });

    test('an unreadable store: none', () async {
      store.failRead = true;
      final c = container(const GuestSession());
      await c.read(sessionProvider.future);
      expect(await c.read(savedPapersProvider.future), isEmpty);
    });

    test('toggle adds, then removes, saving first', () async {
      final c = container(const GuestSession());
      await c.read(sessionProvider.future);
      await c.read(savedPapersProvider.future);
      await c.read(savedPapersProvider.notifier).toggle('B');
      expect(c.read(savedPapersProvider).value, {'A', 'B'});
      expect(store.saved, {'A', 'B'});
      await c.read(savedPapersProvider.notifier).toggle('A');
      expect(c.read(savedPapersProvider).value, {'B'});
      expect(store.saved, {'B'});
    });

    test('a failed save throws and changes nothing', () async {
      final c = container(const GuestSession());
      await c.read(sessionProvider.future);
      await c.read(savedPapersProvider.future);
      store.failWrite = true;
      await expectLater(c.read(savedPapersProvider.notifier).toggle('B'), throwsA(isA<StateError>()));
      expect(c.read(savedPapersProvider).value, {'A'});
      expect(store.saved, {'A'});
    });

    test('read again when the session changes: none once signed out', () async {
      final c = container(const SignedIn(user: testUser));
      await c.read(sessionProvider.future);
      expect(await c.read(savedPapersProvider.future), {'A'});
      (c.read(sessionProvider.notifier) as FixedSession).set(const SignedOut());
      expect(await c.read(savedPapersProvider.future), isEmpty);
    });
  });

  group('private data (Rule B6)', () {
    test('sign out wipes the bookmarks with the rest', () async {
      final db = memoryDatabase();
      final saved = DbSavedPapersStore(db);
      await saved.write({'DU_A_2025-26'});
      final tokens = MemoryTokenStore('test-token');
      final target = MemoryTargetStore('DU-A-bn');
      await PrivateData(tokens, target, ExamStore(db), MemoryTokenStore(), saved).wipe();
      expect(await saved.read(), isEmpty);
      expect((tokens.token, target.courseId), (null, null));
    });

    test('a sign-in from the form forgets the bookmarks left on the phone, as it forgets the target', () async {
      final db = memoryDatabase();
      final saved = DbSavedPapersStore(db);
      await saved.write({'DU_A_2025-26'});
      final target = MemoryTargetStore('DU-A-bn');
      await PrivateData(MemoryTokenStore(), target, ExamStore(db), MemoryTokenStore(), saved).forgetTarget();
      expect(await saved.read(), isEmpty);
      expect(target.courseId, isNull);
    });

    test('the app wires the bookmark store into the wipe', () async {
      final db = memoryDatabase();
      final c = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          tokenStoreProvider.overrideWithValue(MemoryTokenStore('test-token')),
          uidStoreProvider.overrideWithValue(MemoryTokenStore()),
          targetStoreProvider.overrideWithValue(MemoryTargetStore('DU-A-bn')),
        ],
      );
      addTearDown(c.dispose);
      await c.read(savedPapersStoreProvider).write({'A'});
      await c.read(privateDataProvider).wipe();
      expect(await c.read(savedPapersStoreProvider).read(), isEmpty);
    });
  });
}
