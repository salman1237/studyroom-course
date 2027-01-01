import 'package:material_ui/material_ui.dart';

/// A whole wall of printed rings with some bubbles filled in many colours (Redesign 3.0). Decoration. [fill] gives a
/// bubble's colour by its column and row: a colour, [Colors.transparent] for a ring, null for nothing there.
class BubbleWall extends StatelessWidget {
  const BubbleWall({required this.columns, required this.rows, required this.fill, required this.ring, super.key});

  final int columns;
  final int rows;
  final Color? Function(int column, int row) fill;
  final Color ring;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: AspectRatio(
      aspectRatio: columns / rows,
      child: CustomPaint(painter: _WallPainter(this)),
    ),
  );
}

class _WallPainter extends CustomPainter {
  const _WallPainter(this.wall);

  final BubbleWall wall;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / wall.columns;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = cell * 0.09
      ..color = wall.ring;
    for (var row = 0; row < wall.rows; row++) {
      for (var column = 0; column < wall.columns; column++) {
        final color = wall.fill(column, row);
        if (color == null) continue;
        final centre = Offset((column + 0.5) * cell, (row + 0.5) * cell);
        color == Colors.transparent
            ? canvas.drawCircle(centre, cell * 0.36, line)
            : canvas.drawCircle(centre, cell * 0.43, Paint()..color = color);
      }
    }
  }

  @override
  bool shouldRepaint(_WallPainter old) => old.wall.ring != wall.ring;
}
