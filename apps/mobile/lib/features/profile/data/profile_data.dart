import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/exam_store.dart';
import '../../result/data/attempt_sync.dart';

/// What hasn't reached course-service yet: handed-in mocks still queued, and whether handed-in drills are too (an
/// open drill isn't counted: nothing of it is waiting to be sent).
typedef Unsent = ({int mocks, bool practice});

/// Profile's "Sync and backup" (F099): read from the phone's queue, again whenever a sync changes it. Signed in only
/// (the demo sends nothing). Throws what the store throws: the row then says it couldn't check.
final unsentProvider = FutureProvider.autoDispose<Unsent>((ref) async {
  ref.watch(syncRevisionProvider);
  final store = ref.watch(examStoreProvider);
  return (
    mocks: await store.queuedCount(),
    practice: await store.queuedCount(modes: const ['drill']) > 0 || await store.practicesWaiting(),
  );
}, retry: (_, _) => null);
