import 'package:material_ui/material_ui.dart';

import '../../app/theme/motion.dart';
import '../../app/theme/sheet.dart';
import '../../app/theme/tokens.dart';

/// How much of something is done, as a row of bubbles filled in one after another (Redesign 3.0). It fills once when
/// shown (at once under Reduce Motion); decoration only: say the number in words beside it.
class FillBar extends StatelessWidget {
  const FillBar({required this.value, this.color, super.key});

  /// 0..1.
  final double value;

  /// The filled bubbles; the pen's by default.
  final Color? color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.clamp(0, 1)),
      duration: AppMotion.of(context, AppDurations.fill),
      curve: AppCurves.enter,
      builder: (context, fill, _) => FillBarTrack(value: fill, color: color),
    ),
  );
}

/// The row drawn at [value] (no animation).
class FillBarTrack extends StatelessWidget {
  const FillBarTrack({required this.value, this.color, super.key});

  final double value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final sheet = SheetColors.read(context);
    return SizedBox(
      height: 12,
      width: double.infinity,
      child: CustomPaint(
        painter: FillBarPainter(value.clamp(0, 1), on: color ?? sheet.pen, ring: sheet.ring),
      ),
    );
  }
}

/// As many bubbles as fit the width; a started one is filled in part, so any value above 0 shows.
class FillBarPainter extends CustomPainter {
  const FillBarPainter(this.value, {required this.on, required this.ring});

  final double value;
  final Color on;
  final Color ring;

  @override
  void paint(Canvas canvas, Size size) {
    final count = (size.width / (size.height + 3)).floor().clamp(1, 100);
    final step = count == 1 ? 0.0 : (size.width - size.height) / (count - 1);
    final radius = size.height / 2;
    final fill = Paint()..color = on;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = ring;
    for (var i = 0; i < count; i++) {
      final centre = Offset(radius + i * step, radius);
      final share = (value * count - i).clamp(0.0, 1.0);
      if (share < 1) canvas.drawCircle(centre, radius - 0.7, line);
      if (share > 0) canvas.drawCircle(centre, radius * (0.4 + 0.6 * share), fill);
    }
  }

  @override
  bool shouldRepaint(FillBarPainter old) => old.value != value || old.on != on || old.ring != ring;
}
