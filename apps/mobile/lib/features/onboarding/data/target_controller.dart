import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/session.dart';
import '../../../core/db/target_store.dart';

/// The chosen course id, or null when none is chosen (then the router opens the target picker). Read again whenever
/// the session changes; null while signed out. An unreadable store reads as "not chosen": the student picks again.
class TargetController extends AsyncNotifier<String?> {
  @override
  Future<String?> build() async {
    final session = ref.watch(sessionProvider).value;
    if (session == null || session is SignedOut) return null;
    try {
      return await ref.read(targetStoreProvider).read();
    } on Object {
      return null;
    }
  }

  /// Saves [courseId] first, then shows it; a failed save throws and changes nothing.
  Future<void> choose(String courseId) async {
    await ref.read(targetStoreProvider).write(courseId);
    state = AsyncData(courseId);
  }
}

final targetProvider = AsyncNotifierProvider<TargetController, String?>(
  TargetController.new,
  retry: (_, _) => null, // a failed read already maps to null
);
