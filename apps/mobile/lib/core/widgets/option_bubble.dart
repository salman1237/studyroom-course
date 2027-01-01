import 'package:material_ui/material_ui.dart';

import '../../app/theme/motion.dart';
import '../../app/theme/sheet.dart';
import '../../app/theme/tokens.dart';

/// A printed bubble with its letter or number: empty, or filled in with the pen (or [fill]) from its middle, at once
/// under Reduce Motion (Redesign 3.0). It grows with the text, so the letter always fits. Decoration: the row it
/// stands in says the letter and its state.
class OptionBubble extends StatelessWidget {
  const OptionBubble({
    required this.label,
    this.filled = false,
    this.fill,
    this.onFill,
    this.outline,
    this.ink,
    this.size = 46,
    this.fontSize = 20,
    super.key,
  });

  final String label;
  final bool filled;

  /// The ink it is filled with and the letter on it; the pen's by default.
  final Color? fill;
  final Color? onFill;

  /// The printed ring, and the letter of an empty bubble.
  final Color? outline;
  final Color? ink;
  final double size;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final sheet = SheetColors.read(context);
    final brand = BrandColors.of(context);
    final grow = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0);
    final side = size * grow;
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: side,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (!filled)
              DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: outline ?? sheet.control, width: 1.9),
                ),
                child: const SizedBox.expand(),
              ),
            AnimatedScale(
              scale: filled ? 1 : 0,
              duration: AppMotion.of(context, AppDurations.short),
              curve: AppCurves.enter,
              child: DecoratedBox(
                decoration: BoxDecoration(shape: BoxShape.circle, color: fill ?? sheet.pen),
                child: const SizedBox.expand(),
              ),
            ),
            Text(
              label,
              textScaler: TextScaler.linear(grow), // as the bubble grows
              maxLines: 1,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontSize: fontSize,
                height: 1.1,
                fontWeight: FontWeight.w700,
                color: filled ? onFill ?? sheet.onPen : ink ?? brand.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
