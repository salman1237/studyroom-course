import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/app_database.dart';
import '../../../core/db/target_store.dart';

/// Whether this phone has seen the three-step introduction (F091): read once from the on-device preferences. A phone
/// that already has a target (it was set up before the introduction existed) counts as seen, and that is saved, so a
/// later sign-out doesn't show it. An unreadable store reads as seen, so a broken database never traps the student.
class OnboardingController extends AsyncNotifier<bool> {
  @override
  FutureOr<bool> build() async {
    final db = ref.read(appDatabaseProvider);
    try {
      if (await db.preference(Preference.onboardingSeen) != null) return true;
      if (await ref.read(targetStoreProvider).read() == null) return false;
      await db.setPreference(Preference.onboardingSeen, 'yes');
      return true;
    } on Object {
      return true;
    }
  }

  /// Finished or skipped: shown as seen at once, then saved. A failed save still lets the student on (they may see the
  /// introduction again next launch, nothing worse).
  Future<void> markSeen() async {
    state = const AsyncData(true);
    try {
      await ref.read(appDatabaseProvider).setPreference(Preference.onboardingSeen, 'yes');
    } on Object {
      return;
    }
  }
}

final onboardingProvider = AsyncNotifierProvider<OnboardingController, bool>(
  OnboardingController.new,
  retry: (_, _) => null, // a failed read already maps to seen
);
