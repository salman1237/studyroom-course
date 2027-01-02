import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/session.dart';
import '../../../core/db/preference_revision.dart';
import '../../../core/db/saved_papers_store.dart';

/// The note codes of the papers the student saved (F093). Read again whenever the session changes; empty while signed
/// out. An unreadable store reads as "nothing saved".
class SavedPapersController extends AsyncNotifier<Set<String>> {
  @override
  Future<Set<String>> build() async {
    ref.watch(preferenceRevisionProvider); // they may come back with the account (F134)
    final session = ref.watch(sessionProvider).value;
    if (session == null || session is SignedOut) return const {};
    try {
      return await ref.read(savedPapersStoreProvider).read();
    } on Object {
      return const {};
    }
  }

  /// Saves [noteCode] when it isn't saved, or takes it off the list when it is. The new list is stored first, then
  /// shown; a failed save throws and changes nothing.
  Future<void> toggle(String noteCode) async {
    final now = await future;
    final next = now.contains(noteCode) ? ({...now}..remove(noteCode)) : {...now, noteCode};
    await ref.read(savedPapersStoreProvider).write(next);
    state = AsyncData(next);
  }
}

final savedPapersProvider = AsyncNotifierProvider<SavedPapersController, Set<String>>(
  SavedPapersController.new,
  retry: (_, _) => null, // a failed read already maps to an empty set
);
