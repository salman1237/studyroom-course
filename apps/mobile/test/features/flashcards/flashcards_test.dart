// F054: a deck of flash cards (FR-6.3, Q-29): flip, then "Know it" takes a card out, "Again" puts it at the back.
import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/features/exam/domain/exam_paper.dart';
import 'package:studyroom_course/features/flashcards/domain/flash_deck.dart';
import 'package:studyroom_course/features/practice/domain/drill.dart';

import '../../helpers/exam_fakes.dart';

void main() {
  // paperText(): q1 A, q2 B (physics); q3 C, q4 D held (chemistry); q5 bonus without a key (math).
  final paper = ExamPaper.parse(paperText(noteCode: 'P1'));
  DrillQuestion card(String id) => DrillQuestion(paper: paper, question: paper.questions.firstWhere((q) => q.id == id));
  FlashDeck deck() => FlashDeck(subject: 'physics', cards: [card('q1'), card('q2'), card('q3')]);
  String? shown(FlashDeck d) => d.current?.question.id;

  test('a card is rated only after its answer was seen', () {
    final d = deck();
    expect(d.flipped, isFalse);
    expect(identical(d.know(), d), isTrue);
    expect(identical(d.again(), d), isTrue);
    final flipped = d.flip();
    expect(flipped.flipped, isTrue);
    expect(shown(flipped), 'q1');
    expect(identical(flipped.flip(), flipped), isTrue);
  });

  test('"Know it" takes the card out; the next one shows its front', () {
    final d = deck().flip().know();
    expect(shown(d), 'q2');
    expect(d.flipped, isFalse);
    expect(d.known, 1);
    expect(d.step, 1);
  });

  test('"Again" puts the card at the back; the deck is done when every card is known', () {
    var d = deck().flip().again(); // q1 to the back
    expect(shown(d), 'q2');
    expect(d.known, 0);
    expect(d.step, 1);
    d = d.flip().know(); // q2
    d = d.flip().again(); // q3 to the back
    expect(shown(d), 'q1');
    d = d.flip().know(); // q1
    expect(shown(d), 'q3');
    expect(d.done, isFalse);
    d = d.flip().again(); // q3 again: still the only one
    expect(shown(d), 'q3');
    d = d.flip().know();
    expect(d.done, isTrue);
    expect(d.current, isNull);
    expect(d.known, 3);
    expect(d.knownFirstTime, 1, reason: 'only q2 was known the first time');
    expect(d.seenAgain, 2);
    expect(d.step, 6);
    expect(identical(d.flip(), d), isTrue);
  });

  test('while the deck is open, "known first time" counts only cards already known', () {
    final d = deck().flip().again().flip().know(); // q1 missed, still in the deck; q2 known
    expect(d.knownFirstTime, 1);
    expect(d.seenAgain, 1);
  });

  test('the cards are kept as drawn and cannot be changed', () {
    final d = deck();
    expect([for (final c in d.cards) c.question.id], ['q1', 'q2', 'q3']);
    expect(() => d.cards.add(card('q1')), throwsUnsupportedError);
  });
}
