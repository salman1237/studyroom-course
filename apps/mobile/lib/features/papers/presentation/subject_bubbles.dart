import 'package:material_ui/material_ui.dart';

import '../../../core/subjects/subject_look.dart';

/// Every question of a paper as one bubble in the colour of its subject, subject by subject. Decoration: the list
/// beside it names the subjects and their counts.
class SubjectBubbles extends StatelessWidget {
  const SubjectBubbles(this.counts, {this.across = 15, super.key});

  /// subject → how many questions, in the paper's order.
  final Map<String, int> counts;
  final int across;

  @override
  Widget build(BuildContext context) {
    final colors = [
      for (final MapEntry(key: subject, value: count) in counts.entries)
        for (var i = 0; i < count; i++) SubjectLook.of(subject).colors(context).fill,
    ];
    final rows = (colors.length / across).ceil();
    if (rows == 0) return const SizedBox.shrink();
    return ExcludeSemantics(
      child: AspectRatio(
        aspectRatio: across / rows,
        child: CustomPaint(painter: _Painter(colors, across)),
      ),
    );
  }
}

class _Painter extends CustomPainter {
  const _Painter(this.colors, this.across);

  final List<Color> colors;
  final int across;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / across;
    for (final (i, color) in colors.indexed) {
      final centre = Offset((i % across + 0.5) * cell, (i ~/ across + 0.5) * cell);
      canvas.drawCircle(centre, cell * 0.41, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_Painter old) =>
      old.colors.length != colors.length || old.across != across || old.colors != colors;
}
