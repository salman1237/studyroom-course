import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/session.dart';
import '../../../core/db/preference_revision.dart';
import '../../../core/db/target_store.dart';
import '../domain/targets.dart';

/// The chosen course id, or null when none is chosen (then the router opens the target picker). Read again whenever
/// the session changes; null while signed out. An unreadable store reads as "not chosen": the student picks again.
class TargetController extends AsyncNotifier<String?> {
  @override
  Future<String?> build() async {
    ref.watch(preferenceRevisionProvider); // it may come back with the account (F134)
    final session = ref.watch(sessionProvider).value;
    if (session == null || session is SignedOut) return null;
    try {
      final stored = await ref.read(targetStoreProvider).read();
      // Kept from an expired session: the demo has no question bank, so there it is no target (F114).
      return session is GuestSession && bankTargetCode(stored) != null ? null : stored;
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

/// The bank's university or admission test the student chose (F114); null when the target is a course or none.
final bankTargetProvider = Provider<String?>((ref) => bankTargetCode(ref.watch(targetProvider).value));

/// The course id of the chosen target, for what loads a course. Throws [NoCourseForTarget] for one of the bank's, so
/// course-service is never asked for it.
String? courseIdOf(String? target) => bankTargetCode(target) == null ? target : throw const NoCourseForTarget();
