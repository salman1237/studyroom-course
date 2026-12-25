import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/session.dart';
import '../../../core/db/exam_store.dart';
import '../../course_home/data/course_home_data.dart';
import '../domain/streak.dart';

/// The study streak of the session's student (the demo's own exams in demo mode; F059), read again after every
/// answer saved and every wipe. It listens before its first read, so an answer saved meanwhile counts; reads run one
/// after the other, and the taps made while one runs share a single read after it (Course home stays alive under an
/// exam). Unreadable: no streak (it is encouragement, never a mark).
final streakProvider = StreamProvider.autoDispose<Streak>((ref) {
  final store = ref.watch(examStoreProvider);
  final now = ref.watch(homeClockProvider);
  final demo = ref.watch(sessionProvider.select((s) => s.value is GuestSession));
  final out = StreamController<Streak>();
  var reading = Future<void>.value();
  var queued = false;
  void read() {
    if (queued) return; // the read already waiting will see this answer too
    queued = true;
    reading = reading.then((_) async {
      queued = false;
      Streak streak;
      try {
        streak = streakOf([for (final t in await store.answeredAt(demo: demo)) t.toLocal()], now().toLocal());
      } on Object {
        streak = Streak.none;
      }
      if (!out.isClosed) out.add(streak);
    });
  }

  final answered = store.answered.listen((_) => read());
  read();
  ref.onDispose(() {
    answered.cancel();
    out.close();
  });
  return out.stream;
}, retry: (_, _) => null);
