// F032: which repository the app uses: the shipped demo sets in a demo session, course-service otherwise.
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/core/auth/session.dart';
import 'package:studyroom_course/core/auth/token_store.dart';
import 'package:studyroom_course/core/db/app_database.dart';
import 'package:studyroom_course/features/papers/data/papers_repository.dart';

import '../../../helpers/auth_fakes.dart';

class FixedSession extends SessionController {
  FixedSession(this._session);
  final Session _session;

  @override
  Future<Session> build() async => _session;
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true; // one in-memory database per container
  Future<PapersRepository> repositoryFor(Session session) async {
    final db = AppDatabase(NativeDatabase.memory());
    final container = ProviderContainer(
      overrides: [
        sessionProvider.overrideWith(() => FixedSession(session)),
        appDatabaseProvider.overrideWithValue(db),
        tokenStoreProvider.overrideWithValue(MemoryTokenStore('test-token')),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await db.close();
    });
    await container.read(sessionProvider.future);
    return container.read(papersRepositoryProvider);
  }

  test('demo session → the shipped demo sets', () async {
    expect(await repositoryFor(const GuestSession()), isA<DemoPapersRepository>());
  });

  test('signed in (online or offline at launch) → course-service with the on-device store', () async {
    expect(await repositoryFor(const SignedIn(user: testUser)), isA<RemotePapersRepository>());
    expect(await repositoryFor(const SignedIn(user: null)), isA<RemotePapersRepository>());
  });
}
