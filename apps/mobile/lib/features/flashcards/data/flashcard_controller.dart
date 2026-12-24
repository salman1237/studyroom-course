import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/session.dart';
import '../../../core/content/rules_asset.dart';
import '../../../core/db/exam_store.dart';
import '../../exam/domain/exam_paper.dart';
import '../../practice/data/drill_controller.dart';
import '../../practice/domain/drill.dart';
import '../domain/flash_deck.dart';

/// The flash card deck open now (FR-6.3, F054, Q-29), or null. Drawn like a subject drill (never answered first, then
/// last answered wrong, then right), so the cards a student hasn't met come first. Self-rated, so nothing is saved or
/// sent and the cards don't count for mistakes, progress or the drill order. Belongs to one session: a sign-out, the
/// demo, another student or a wipe of the phone's data drops it.
class FlashcardController extends Notifier<FlashDeck?> {
  @override
  FlashDeck? build() {
    ref.watch(sessionProvider.select((s) => (s.value is GuestSession, s.value is SignedOut)));
    // A wipe of the phone's data closes an open deck too, as it does a drill.
    final wiped = ref.watch(examStoreProvider).cleared.listen((_) => state = null);
    ref.onDispose(wiped.cancel);
    return null;
  }

  /// Draws a deck of at most [count] cards in [subject] from [papers] (the target's downloaded papers) and opens it.
  /// Throws [DrillEmpty] when there is no card to draw.
  Future<void> start({
    required String courseId,
    required String subject,
    required int count,
    required List<ExamPaper> papers,
  }) async {
    final demo = ref.read(sessionProvider).value is GuestSession;
    final rules = await ref.read(gradingRulesProvider.future);
    final history = lastOutcomes(await pastAttempts(ref.read(examStoreProvider), courseId, demo: demo), rules);
    final cards = drawDrill(
      papers: papers,
      subject: subject,
      count: count,
      history: history,
      random: ref.read(drillRandomProvider)(),
    );
    if (cards.isEmpty) throw const DrillEmpty();
    state = FlashDeck(subject: subject, cards: cards);
  }

  void flip() => state = state?.flip();

  void know() => state = state?.know();

  void again() => state = state?.again();

  /// Closes the deck (done, or the student left it).
  void clear() => state = null;
}

final flashcardControllerProvider = NotifierProvider<FlashcardController, FlashDeck?>(FlashcardController.new);
