import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/campus365_api.dart';
import '../../../core/api/course_api.dart';
import '../../../core/auth/session.dart';
import '../../../core/auth/token_store.dart';
import '../../../core/db/exam_store.dart';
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
/// has an id made here, so sending one again never counts twice, and its student: it is never sent for another. It is kept
/// on the phone until course-service has it (F132): without a connection it goes later, also after the app was closed; one
/// that course-service refuses is dropped. Only for XP and the record: what the student sees at the end of a practice
/// never depends on it.
class BankHandIn extends Notifier<HandIn?> {
  Timer? _timer;
  Future<void>? _running;
  bool _again = false;
  int _holds = 0;
  int _tries = 0;

  ExamStore get _store => ref.read(examStoreProvider);

  @override
  HandIn? build() {
    ref.onDispose(() => _timer?.cancel());
    return null;
  }

  /// [run] has ended, started at [startedAt].
  Future<void> add(BankRun run, DateTime startedAt) async {
    final student = ref.read(sessionProvider).value;
    if (student is! SignedIn || run.answers.isEmpty) return;
    final target = ref.read(targetProvider).value;
    final seconds = ref.read(syncClockProvider)().difference(startedAt).inSeconds;
    final payload = jsonEncode({
      'practice_id': newAttemptId(),
      'course_id': bankTargetCode(target) == null ? target : null,
      'seconds': seconds.clamp(0, 86400),
      'answers': {for (final MapEntry(:key, :value) in run.answers.entries) run.questions[key].id: value},
    });
    state = (state: HandInState.sending, xp: 0);
    try {
      await _store.addPractice(payload, ownerUid: student.user?.uid ?? await _savedUid());
    } on Object {
      if (ref.mounted) state = (state: HandInState.refused, xp: 0); // the phone's storage failed: not kept
      return;
    }
    if (ref.mounted) retry();
  }

  /// Sends what waits now: a practice has ended, a student signed in, or the app came back.
  void retry() {
    if (_holds > 0) return;
    if (_running != null) {
      _again = true;
      return;
    }
    _timer?.cancel();
    _running = _drain().whenComplete(() => _running = null);
  }

  /// Runs [work] with nothing being handed in (the student is deleting their data): waits for what is on its way; what
  /// waits is kept, and goes after [work] unless it was deleted with the rest.
  Future<T> hold<T>(Future<T> Function() work) async {
    _holds++;
    _timer?.cancel();
    try {
      await _running;
      return await work();
    } finally {
      _holds--;
      if (_holds == 0 && ref.mounted) retry();
    }
  }

  Future<String?> _savedUid() async {
    try {
      return await ref.read(uidStoreProvider).read();
    } on Object {
      return null;
    }
  }

  Future<String?> _student() async {
    final now = ref.read(sessionProvider).value;
    return now is SignedIn ? now.user?.uid ?? await _savedUid() : null;
  }

  /// Whether [uid] is still the one signed in, asked just before the token is used.
  bool _still(String uid) {
    if (!ref.mounted) return false;
    final now = ref.read(sessionProvider).value;
    return now is SignedIn && (now.user == null || now.user!.uid == uid);
  }

  Future<void> _drain() async {
    do {
      _again = false;
      try {
        await _send();
      } on Object {
        // the store can't be read: the next trigger tries again
      }
    } while (_again && ref.mounted && _holds == 0);
  }

  Future<void> _send() async {
    while (ref.mounted && _holds == 0) {
      final uid = await _student();
      if (uid == null || !ref.mounted) return;
      final next = await _store.nextPractice(uid);
      if (next == null || !ref.mounted) return;
      HandIn now;
      try {
        final xp = await ref.read(bankRepositoryProvider).handIn(next.payload, mine: () => _still(uid));
        now = (state: HandInState.done, xp: xp);
      } on CourseApiUnauthorized {
        return; // kept: it goes once they sign in again
      } on CourseApiUnavailable {
        now = (state: HandInState.waiting, xp: 0);
      } on Campus365Unavailable {
        now = (state: HandInState.waiting, xp: 0);
      } on Exception {
        now = (state: HandInState.refused, xp: 0);
      }
      if (!ref.mounted) return;
      final mine = _still(uid);
      if (now.state == HandInState.waiting) {
        state = mine ? now : null;
        _timer = Timer(retryDelay(++_tries), retry);
        return;
      }
      _tries = 0;
      await _store.removePractice(next.id);
      if (!ref.mounted) return;
      state = mine ? now : null; // nothing of it is said to another student
      if (now.xp > 0) ref.invalidate(leaderboardProvider);
    }
  }
}

final bankHandInProvider = NotifierProvider<BankHandIn, HandIn?>(BankHandIn.new);
