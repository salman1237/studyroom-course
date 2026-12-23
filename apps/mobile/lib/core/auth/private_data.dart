import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../db/exam_store.dart';
import '../db/target_store.dart';
import 'token_store.dart';

/// Everything private to the signed-in student on this phone (Rule B6). Sign out wipes it all; downloaded public
/// bundles and course lists stay. Features that store private data (attempts queue, progress cache) add their wipe
/// here. Exams (F037): every exam, answer and result on the phone.
class PrivateData {
  const PrivateData(this._tokens, this._target, this._exams);

  final TokenStore _tokens;
  final TargetStore _target;
  final ExamStore _exams;

  /// Clears every part even when one fails, then throws the first failure.
  Future<void> wipe() async {
    Object? failure;
    for (final clear in [_tokens.clear, _target.clear, _exams.clear]) {
      try {
        await clear();
      } on Object catch (e) {
        failure ??= e;
      }
    }
    if (failure != null) throw failure;
  }

  /// A sign-in from the form starts without a target: a choice left from the demo (or from before an expired token)
  /// may not be this student's. Best effort: the target is a public course id, so a failed clear only means the old
  /// choice opens.
  Future<void> forgetTarget() async {
    try {
      await _target.clear();
    } on Object {
      // keep going: see above
    }
  }
}

final privateDataProvider = Provider<PrivateData>(
  (ref) => PrivateData(ref.watch(tokenStoreProvider), ref.watch(targetStoreProvider), ref.watch(examStoreProvider)),
);
