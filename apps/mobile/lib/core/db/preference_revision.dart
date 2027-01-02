import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_database.dart';

/// Goes up when a student's choices came back with their account (F134, [AppDatabase.preferencesRestored]): the target,
/// the saved papers and the settings are read again.
final preferenceRevisionProvider = NotifierProvider<PreferenceRevision, int>(PreferenceRevision.new);

class PreferenceRevision extends Notifier<int> {
  @override
  int build() {
    final restored = ref.watch(appDatabaseProvider).preferencesRestored.listen((_) => state++);
    ref.onDispose(restored.cancel);
    return 0;
  }
}
