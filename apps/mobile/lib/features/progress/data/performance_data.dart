import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/course_api.dart';
import '../../../core/api/course_call.dart';
import '../../../core/auth/session.dart';
import '../../bank/data/bank_hand_in.dart';
import '../../result/data/attempt_sync.dart';
import '../domain/performance.dart';

/// The student's performance as course-service has it (F133), asked again when a mock, drill or bank practice reached it.
/// Null when there is none to show: the demo, signed out. Throws what the call throws (offline): the page then leaves it out,
/// as its other numbers come from the phone.
final performanceProvider = FutureProvider.autoDispose<Performance?>((ref) async {
  ref.watch(syncRevisionProvider);
  ref.watch(bankHandInProvider.select((h) => h?.state == HandInState.done));
  final session = await ref.watch(sessionProvider.future);
  if (session is! SignedIn) return null;
  final api = ref.read(courseApiProvider);
  return courseCall(ref.read(sessionProvider.notifier), 'performance', (token) => api.performance(token: token));
}, retry: (_, _) => null);
