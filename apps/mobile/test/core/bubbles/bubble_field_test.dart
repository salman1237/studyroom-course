import 'package:flutter_test/flutter_test.dart';
import 'package:studyroom_course/core/bubbles/bubble_field.dart';
import 'package:studyroom_course/core/bubbles/bubble_glyphs.dart';

void main() {
  test('every pattern is 10 rows high with rows of one length', () {
    for (final glyph in [...bubbleGlyphs.values, ...banglaDigitGlyphs]) {
      expect(glyph, hasLength(10));
      expect(glyph.map((row) => row.length).toSet(), hasLength(1));
    }
    expect(banglaDigitGlyphs, hasLength(10));
  });

  test('each Bangla digit is written with its own pattern', () {
    for (var n = 0; n < 10; n++) {
      final written = writeBubbles(String.fromCharCode(0x09E6 + n), height: 10);
      expect([for (final row in written) row.substring(1, row.length - 1)], banglaDigitGlyphs[n]);
    }
  });

  test('the Bangla digits are all as wide, so two years stand as tall beside each other', () {
    expect({for (final glyph in banglaDigitGlyphs) glyph.first.length}, {8});
  });

  test('a mark below zero keeps its minus, whichever dash it is written with', () {
    final plain = writeBubbles('5.25');
    for (final minus in ['-', '\u2212']) {
      final written = writeBubbles('${minus}5.25');
      expect(written, isNot(plain), reason: minus);
      expect(written.first.length, greaterThan(plain.first.length));
    }
    expect(writeBubbles('\u22125'), writeBubbles('-5'));
  });

  test('every Latin capital and digit can be written, so no short name loses a letter (BOU is not BU)', () {
    for (final c in 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789?%:.'.split('')) {
      expect(writeBubbles(c).any((row) => row.contains('#')), isTrue, reason: c);
    }
    expect(writeBubbles('BOU', width: 40), isNot(writeBubbles('BU', width: 40)));
  });

  test('a character without a pattern is left out and the field keeps its size', () {
    final field = writeBubbles('7~', width: 30, height: 14);
    expect(field, hasLength(14));
    expect(field.first, hasLength(30));
    expect(field, writeBubbles('7', width: 30, height: 14));
  });
}
