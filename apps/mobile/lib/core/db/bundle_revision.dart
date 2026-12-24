import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_database.dart';

/// Goes up whenever a bundle is stored, replaced or deleted on this phone ([AppDatabase.bundlesChanged]): Practice
/// draws again (F041) and Past papers shows again which sets are downloaded (FR-3.2, F063).
final bundleRevisionProvider = NotifierProvider<BundleRevision, int>(BundleRevision.new);

class BundleRevision extends Notifier<int> {
  @override
  int build() {
    final changed = ref.watch(appDatabaseProvider).bundlesChanged.listen((_) => state++);
    ref.onDispose(changed.cancel);
    return 0;
  }
}
