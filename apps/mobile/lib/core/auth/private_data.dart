import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../db/exam_store.dart';
import '../db/saved_papers_store.dart';
import '../db/target_store.dart';
import 'token_store.dart';

/// Everything private to the signed-in student on this phone (Rule B6). Sign out wipes it all; downloaded public
/// bundles and course lists stay. Features that store private data (attempts queue, progress cache) add their wipe
/// here. Exams (F037): every exam, answer, result and queued send on the phone; the saved uid (F039); the saved
/// papers (F093).
class PrivateData {
  const PrivateData(this._tokens, this._target, this._exams, this._uids, this._saved);

  final TokenStore _tokens;
  final TargetStore _target;
  final ExamStore _exams;
  final TokenStore _uids;
  final SavedPapersStore _saved;

  /// Clears every part even when one fails, then throws the first failure.
  Future<void> wipe() async {
    Object? failure;
    for (final clear in [_tokens.clear, _target.clear, _exams.clear, _uids.clear, _saved.clear]) {
      try {
        await clear();
      } on Object catch (e) {
        failure ??= e;
      }
    }
    if (failure != null) throw failure;
  }

  /// A sign-in from the form by [uid] (D-037): exams of anyone else (an expired session's student, or an owner not
  /// known) leave the phone, so they are never sent with this student's token nor counted as theirs; then the uid is
  /// saved. The same student signing in again (the saved uid) first claims the exams started before their uid was
  /// known, so an expired token never costs them their own unsent mocks. Throws when a step fails (the sign-in fails
  /// then).
  Future<void> signedInAs(String uid) async {
    String? saved;
    try {
      saved = await _uids.read();
    } on Object {
      saved = null; // not known: ownerless exams can't be shown to be theirs
    }
    if (saved == uid) await _exams.claimUnowned(uid);
    await _exams.keepOnlyOwner(uid);
    await _uids.write(uid);
  }

  /// A launch check that reached Campus365 with the stored token: the uid is saved and exams started before it was
  /// known are claimed. Best effort: an exam without a known owner is just not sent yet.
  Future<void> confirmedAs(String uid) async {
    try {
      await _uids.write(uid);
      await _exams.claimUnowned(uid);
    } on Object {
      // see above
    }
  }

  /// A sign-in from the form starts without a target or saved papers: a choice left from the demo (or from before an
  /// expired token) may not be this student's. Best effort: the target is a public course id and saved papers are
  /// note codes, so a failed clear only means the old choice opens.
  Future<void> forgetTarget() async {
    for (final clear in [_target.clear, _saved.clear]) {
      try {
        await clear();
      } on Object {
        // keep going: see above
      }
    }
  }
}

final privateDataProvider = Provider<PrivateData>(
  (ref) => PrivateData(
    ref.watch(tokenStoreProvider),
    ref.watch(targetStoreProvider),
    ref.watch(examStoreProvider),
    ref.watch(uidStoreProvider),
    ref.watch(savedPapersStoreProvider),
  ),
);
