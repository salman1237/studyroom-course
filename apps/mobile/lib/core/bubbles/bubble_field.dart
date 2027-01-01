import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app/theme/motion.dart';
import '../../app/theme/sheet.dart';
import '../../app/theme/tokens.dart';
import 'bubble_glyphs.dart';

/// The pattern of one character; null if it has none.
List<String>? _glyph(String character) {
  final digit = character.runes.first - _banglaZero;
  if (digit >= 0 && digit <= 9) return banglaDigitGlyphs[digit];
  return bubbleGlyphs[character] ?? bubbleGlyphs[character.toUpperCase()];
}

const _banglaZero = 0x09E6;

/// [text] in the middle of an empty field of bubbles, at least [width] wide and [height] high (10 rows are the letters
/// themselves). A character without a pattern is left out. [gap] bubbles stand between two characters.
List<String> writeBubbles(String text, {int width = 0, int height = 12, int? gap}) {
  final glyphs = [for (final c in text.characters) ?_glyph(c)];
  final space = gap ?? (glyphs.length > 2 ? 1 : 2);
  final words = glyphs.fold<int>(0, (sum, g) => sum + g.first.length) + space * math.max<int>(0, glyphs.length - 1);
  final across = math.max(width, words + 2);
  final rows = [for (var j = 0; j < height; j++) List.filled(across, '.')];
  final top = (height - 10) ~/ 2;
  var x = (across - words) ~/ 2;
  for (final glyph in glyphs) {
    for (final (j, row) in glyph.indexed) {
      for (var i = 0; i < row.length; i++) {
        if (row[i] != '.') rows[top + j][x + i] = row[i];
      }
    }
    x += glyph.first.length + space;
  }
  return [for (final row in rows) row.join()];
}

/// [picture] in the middle of an empty field of [width] x [height] bubbles.
List<String> placeBubbles(List<String> picture, int width, int height) {
  final rows = [for (var j = 0; j < height; j++) List.filled(width, '.')];
  final left = (width - picture.first.length) ~/ 2;
  final top = (height - picture.length) ~/ 2;
  for (final (j, row) in picture.indexed) {
    for (var i = 0; i < row.length; i++) {
      final (y, x) = (top + j, left + i);
      if (row[i] != '.' && y >= 0 && y < height && x >= 0 && x < width) rows[y][x] = row[i];
    }
  }
  return [for (final row in rows) row.join()];
}

/// A field of OMR bubbles as wide as its parent (Redesign 3.0): numbers, names and pictures. Decoration for screen
/// readers: the words beside it, or [semanticLabel], say what it shows. The bubbles fill in one after another once when
/// shown and when [rows] change ([animate]; at once under Reduce Motion).
class BubbleField extends StatelessWidget {
  const BubbleField(
    this.rows, {
    this.on,
    this.second,
    this.ring,
    this.margin = 0,
    this.marks = false,
    this.rings = true,
    this.animate = false,
    this.pen,
    this.semanticLabel,
    super.key,
  });

  final List<String> rows;

  /// The filled bubbles, those of the second colour, the printed rings; by default the sheet's.
  final Color? on;
  final Color? second;
  final Color? ring;

  /// Empty room at each side, in bubbles.
  final double margin;

  /// The black marks at the edge of the paper that the scanner reads.
  final bool marks;
  final bool rings;
  final bool animate;

  /// The bubble (column, row) the ballpoint pen stands on; null: no pen.
  final (int, int)? pen;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final sheet = SheetColors.read(context);
    final filled = on ?? sheet.heroDot;
    final across = rows.first.length + 2 * margin;
    Widget paint(double progress) => CustomPaint(
      painter: BubblePainter(
        rows,
        on: filled,
        second: second ?? filled,
        ring: rings ? (ring ?? sheet.heroRing) : null,
        margin: margin,
        marks: marks,
        progress: progress,
        pen: pen,
        penColor: sheet.pen,
        penShade: sheet.penDeep,
      ),
      child: const SizedBox.expand(),
    );
    final field = RepaintBoundary(
      child: AspectRatio(
        aspectRatio: across / rows.length,
        child: animate
            ? TweenAnimationBuilder<double>(
                key: ValueKey(rows.join()),
                tween: Tween(begin: 0, end: 1),
                duration: AppMotion.of(context, AppDurations.fill),
                builder: (context, progress, _) => paint(progress),
              )
            : paint(1),
      ),
    );
    return Semantics(
      container: semanticLabel != null, // read on its own, not pooled with the words beside it
      label: semanticLabel,
      image: semanticLabel != null,
      excludeSemantics: true,
      child: field,
    );
  }
}

/// Draws [rows]; [progress] 0..1 is how far the filling in has come.
class BubblePainter extends CustomPainter {
  const BubblePainter(
    this.rows, {
    required this.on,
    required this.second,
    required this.ring,
    this.margin = 0,
    this.marks = false,
    this.progress = 1,
    this.pen,
    this.penColor = PenColors.body,
    this.penShade = PenColors.shade,
  });

  final List<String> rows;
  final Color on;
  final Color second;

  /// Null: only the filled bubbles.
  final Color? ring;
  final double margin;
  final bool marks;
  final double progress;
  final (int, int)? pen;
  final Color penColor;
  final Color penShade;

  /// When a bubble starts to fill, 0..1: scattered, but the same each time.
  static double _turn(int i, int j) {
    final x = math.sin((i * 31 + j * 17) * 127.1 + 311.7) * 43758.5453;
    return x - x.floorToDouble();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.height / rows.length;
    final left = margin * cell;
    final onPaint = Paint()..color = on;
    final secondPaint = Paint()..color = second;
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = cell * 0.095
      ..color = ring ?? Colors.transparent;
    for (final (j, row) in rows.indexed) {
      final y = (j + 0.5) * cell;
      for (var i = 0; i < row.length; i++) {
        final centre = Offset(left + (i + 0.5) * cell, y);
        final mark = row[i];
        var grown = 1.0;
        if (mark != '.' && progress < 1) grown = ((progress - _turn(i, j) * 0.6) / 0.4).clamp(0, 1);
        if (ring != null && (mark == '.' || grown < 1)) canvas.drawCircle(centre, cell * 0.36, ringPaint);
        if (mark != '.' && grown > 0) {
          canvas.drawCircle(centre, cell * 0.43 * grown, mark == 'o' ? secondPaint : onPaint);
        }
      }
      if (marks) canvas.drawRect(Rect.fromLTWH(0, j * cell + cell * 0.27, cell * 0.52, cell * 0.46), onPaint);
    }
    if (pen case (final column, final row)) {
      canvas
        ..save()
        ..translate(left + (column + 0.5) * cell, (row + 0.5) * cell)
        ..rotate(62 * math.pi / 180)
        ..scale(cell / 10 * 0.5);
      paintPen(canvas, penColor, penShade);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(BubblePainter old) =>
      old.progress != progress ||
      old.on != on ||
      old.second != second ||
      old.ring != ring ||
      old.pen != pen ||
      old.margin != margin ||
      old.marks != marks ||
      !_same(old.rows, rows);

  static bool _same(List<String> a, List<String> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// The ballpoint pen, 285 units long, its tip at the origin and its body above it.
void paintPen(Canvas canvas, Color color, Color shade) {
  void shape(List<Offset> points, Color fill) =>
      canvas.drawPath(Path()..addPolygon(points, true), Paint()..color = fill);
  shape(const [Offset(-2.2, 1), Offset(2.2, 1), Offset(6.2, -17), Offset(-6.2, -17)], PenColors.tip);
  shape(const [Offset(0, 1), Offset(2.2, 1), Offset(6.2, -17), Offset(0, -17)], PenColors.tipShade);
  shape(const [Offset(-6.5, -17), Offset(6.5, -17), Offset(13.5, -49), Offset(-13.5, -49)], color);
  shape(const [Offset(1.5, -17), Offset(6.5, -17), Offset(13.5, -49), Offset(4, -49)], shade);
  void bar(double l, double t, double r, double b, Color fill) =>
      canvas.drawRect(Rect.fromLTRB(l, t, r, b), Paint()..color = fill);
  bar(-13.5, -199, 13.5, -49, PenColors.barrel);
  bar(5.5, -199, 13.5, -49, PenColors.barrelShade);
  bar(-4.5, -199, 2.5, -49, color);
  void cap(double l, double t, double r, double b, Color fill, {double left = 0, double right = 0}) => canvas.drawRRect(
    RRect.fromLTRBAndCorners(l, t, r, b, topLeft: Radius.circular(left), topRight: Radius.circular(right)),
    Paint()..color = fill,
  );
  cap(-13.5, -285, 13.5, -199, color, left: 12, right: 12);
  cap(4.5, -284, 13.5, -199, shade, right: 11);
  cap(18, -272, 24.5, -198, shade, right: 5);
  bar(13.5, -272, 18, -258, shade);
}
