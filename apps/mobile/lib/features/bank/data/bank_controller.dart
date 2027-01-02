import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/session.dart';
import '../../result/data/attempt_sync.dart' show syncClockProvider;
import '../domain/bank.dart';
import 'bank_hand_in.dart';
import 'bank_repository.dart';

/// No question fits the choices.
class BankEmpty implements Exception {
  const BankEmpty();
}

/// A new order for each practice (tests pass a fixed one).
final bankSeedProvider = Provider<String Function()>(
  (ref) =>
      () => '${Random().nextInt(1 << 32)}',
);

/// Runs a practice from the question bank: not a mark, not readiness, not a mistake to fix, not the streak (F112). When
/// it ends, what was answered is handed in for its XP (F130). It ends with the session.
class BankController extends Notifier<BankRun?> {
  /// The newest request for questions; an older one that answers later opens nothing.
  int _ticket = 0;

  /// When the practice shown was opened.
  DateTime _startedAt = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  BankRun? build() {
    _ticket++; // the session changed: what it asked for is dropped
    ref.watch(sessionProvider.select((s) => s.value is SignedIn));
    return null;
  }

  /// Opens a practice of what [choice] says: true when this one opened, false when it was dropped meanwhile (another
  /// start, [cancel], a sign-out). Throws [BankEmpty] when nothing fits, or the repository's error.
  Future<bool> start(BankChoice choice) => _open(choice, seed: ref.read(bankSeedProvider)(), page: 1);

  /// The next questions of the same kind: the next page of the same order, so none comes again before all have come;
  /// after the last one, a new order.
  Future<bool> more() {
    final run = state;
    if (run == null) throw const BankEmpty();
    return run.page * run.choice.count < run.total
        ? _open(run.choice, seed: run.seed, page: run.page + 1)
        : start(run.choice);
  }

  Future<bool> _open(BankChoice choice, {required String seed, required int page}) async {
    final ticket = ++_ticket;
    final found = await ref.read(bankRepositoryProvider).questions(choice, seed: seed, page: page);
    // The session is asked too: this notifier is rebuilt only when it is next read.
    if (ticket != _ticket || ref.read(sessionProvider).value is! SignedIn) return false;
    if (found.questions.isEmpty) throw const BankEmpty();
    _startedAt = ref.read(syncClockProvider)();
    state = BankRun(choice: choice, seed: seed, page: page, total: found.total, questions: found.questions);
    return true;
  }

  /// Drops a start that hasn't answered yet: the student has left.
  void cancel() => _ticket++;

  /// Answers the question shown with [choice], or skips it (null). Once only.
  void answer(String? choice) {
    final run = state;
    if (run == null || run.finished || run.currentDone) return;
    if (choice != null && !run.current.options.containsKey(choice)) {
      throw ArgumentError.value(choice, 'choice', 'not an option of ${run.current.id}');
    }
    state = run.copyWith(answers: {...run.answers, run.index: choice});
  }

  void next() {
    final run = state;
    if (run == null || run.finished || !run.currentDone) return;
    run.last ? _finish(run) : state = run.copyWith(index: run.index + 1);
  }

  /// Ends it early: what was answered is summed up; nothing answered leaves nothing to sum up.
  void end() {
    final run = state;
    if (run == null || run.finished) return;
    run.answers.isEmpty ? state = null : _finish(run);
  }

  void _finish(BankRun run) {
    state = run.copyWith(finished: true);
    unawaited(ref.read(bankHandInProvider.notifier).add(run, _startedAt));
  }

  void clear() {
    _ticket++;
    state = null;
  }
}

final bankControllerProvider = NotifierProvider<BankController, BankRun?>(BankController.new);
