import '../../practice/domain/drill.dart';

/// A deck of flash cards (FR-6.3, F054, Q-29): each card is a drillable question, its options on the front and the
/// correct answer with the explanation on the back. The student flips a card, then rates it: "Know it" takes it out
/// of the deck, "Again" puts it at the back. The deck is done when every card is known. Self-rated, so nothing here
/// is graded, saved or sent.
final class FlashDeck {
  FlashDeck({required this.subject, required List<DrillQuestion> cards})
    : cards = List.unmodifiable(cards),
      _queue = List.unmodifiable(List.generate(cards.length, (i) => i)),
      flipped = false,
      _missed = const {},
      step = 0;

  const FlashDeck._(this.subject, this.cards, this._queue, this.flipped, this._missed, this.step);

  /// The subject the cards were drawn from.
  final String subject;

  /// The cards as drawn.
  final List<DrillQuestion> cards;

  /// Indexes into [cards] not known yet; the first is the card shown.
  final List<int> _queue;

  /// Whether the card shown is turned to its answer.
  final bool flipped;

  /// Indexes of cards rated "Again" at least once.
  final Set<int> _missed;

  /// How many ratings so far: a new value for each card shown, also when an "Again" card comes back.
  final int step;

  bool get done => _queue.isEmpty;

  /// The card shown, or null when the deck is done.
  DrillQuestion? get current => done ? null : cards[_queue.first];

  /// Cards known so far.
  int get known => cards.length - _queue.length;

  /// Cards known without ever being rated "Again".
  int get knownFirstTime => known - _missed.where((i) => !_queue.contains(i)).length;

  /// Cards rated "Again" at least once.
  int get seenAgain => _missed.length;

  /// Turns the card shown to its answer.
  FlashDeck flip() => done || flipped ? this : FlashDeck._(subject, cards, _queue, true, _missed, step);

  /// "Know it": the card shown leaves the deck. Only once its answer was seen.
  FlashDeck know() {
    if (done || !flipped) return this;
    return FlashDeck._(subject, cards, List.unmodifiable(_queue.skip(1)), false, _missed, step + 1);
  }

  /// "Again": the card shown goes to the back of the deck. Only once its answer was seen.
  FlashDeck again() {
    if (done || !flipped) return this;
    final card = _queue.first;
    return FlashDeck._(
      subject,
      cards,
      List.unmodifiable([..._queue.skip(1), card]),
      false,
      Set.unmodifiable({..._missed, card}),
      step + 1,
    );
  }
}
