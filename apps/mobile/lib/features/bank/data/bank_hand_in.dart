import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/campus365_api.dart';
import '../../../core/api/course_api.dart';
import '../../../core/auth/session.dart';
import '../../exam/data/exam_controller.dart' show newAttemptId;
import '../../leaderboard/data/leaderboard_data.dart';
import '../../onboarding/data/target_controller.dart';
import '../../onboarding/domain/targets.dart' show bankTargetCode;
import '../../result/data/attempt_sync.dart' show retryDelay, syncClockProvider;
import '../domain/bank.dart';
import 'bank_repository.dart';

/// Where the last finished practice's hand-in is.
enum HandInState { sending, waiting, done, refused }

typedef HandIn = ({HandInState state, int xp});

/// Hands finished question-bank practices to course-service, which grades them and counts their XP (F129, F130). Each
/// has an id made here, so sending one again never counts twice, and its student: it is never sent for another. Without a
/// connection it is sent again while the app is open (kept in memory only); one that course-service refuses is dropped.
/// Only for XP and the record: what the student sees at the end of a practice never depends on it.
class BankHandIn extends Notifier<HandIn?> {
  final _queue = <({String payload, SignedIn student})>[];
  Timer? _timer;
  Future<void>? _running;
  int _tries = 0;

  @override
  HandIn? build() {
    ref.onDispose(() => _timer?.cancel());
    return null;
  }

  /// [run] has ended, started at [startedAt].
  void add(BankRun run, DateTime startedAt) {
    final student = ref.read(sessionProvider).value;
    if (student is! SignedIn || run.answers.isEmpty) return;
    final target = ref.read(targetProvider).value;
    final seconds = ref.read(syncClockProvider)().difference(startedAt).inSeconds;
    _queue.add((
      student: student,
      payload: jsonEncode({
        'practice_id': newAttemptId(),
        'course_id': bankTargetCode(target) == null ? target : null,
        'seconds': seconds.clamp(0, 86400),
        'answers': {for (final MapEntry(:key, :value) in run.answers.entries) run.questions[key].id: value},
      }),
    ));
    state = (state: HandInState.sending, xp: 0);
    retry();
  }

  /// Sends what waits now: a practice has ended, or the app came back.
  void retry() {
    if (_queue.isEmpty || _running != null) return;
    _timer?.cancel();
    _running = _send().whenComplete(() => _running = null);
  }

  /// Forgets what waits, once nothing is on its way: the student is deleting their data.
  Future<void> drop() async {
    _queue.clear();
    _timer?.cancel();
    await _running;
  }

  bool _isStill(SignedIn student) {
    final now = ref.read(sessionProvider).value;
    if (now is! SignedIn) return false;
    final (a, b) = (now.user?.uid, student.user?.uid);
    return a == null || b == null ? identical(now, student) : a == b; // opened offline: no name to compare
  }

  Future<void> _send() async {
    while (_queue.isNotEmpty) {
      final next = _queue.first;
      bool mine() => ref.mounted && _isStill(next.student);
      HandIn? now;
      if (mine()) {
        try {
          final xp = await ref.read(bankRepositoryProvider).handIn(next.payload, mine: mine);
          now = (state: HandInState.done, xp: xp);
        } on CourseApiUnavailable {
          now = (state: HandInState.waiting, xp: 0);
        } on Campus365Unavailable {
          now = (state: HandInState.waiting, xp: 0);
        } on Exception {
          now = (state: HandInState.refused, xp: 0);
        }
        if (!ref.mounted) return;
      }
      if (!mine()) now = null; // signed out meanwhile: dropped, and nothing is said to the next student
      if (now?.state == HandInState.waiting && _queue.contains(next)) {
        state = now;
        _timer = Timer(retryDelay(++_tries), retry);
        return;
      }
      _tries = 0;
      _queue.remove(next);
      if (_queue.isEmpty) state = now; // the last one is the one on the screen
      if (now != null && now.xp > 0) ref.invalidate(leaderboardProvider);
    }
  }
}

final bankHandInProvider = NotifierProvider<BankHandIn, HandIn?>(BankHandIn.new);
