import 'package:material_ui/material_ui.dart';

import '../../app/theme/motion.dart';
import '../../app/theme/tokens.dart';

/// A thin gradient bar over a grey track (D-045). It fills from empty once when shown (none under Reduce Motion);
/// decoration only: say the number in words beside it.
class FillBar extends StatelessWidget {
  const FillBar({required this.value, super.key});

  /// 0..1.
  final double value;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.clamp(0, 1)),
      duration: AppMotion.of(context, AppDurations.fill),
      curve: AppCurves.enter,
      builder: (context, fill, _) => FillBarTrack(value: fill),
    ),
  );
}

/// The bar drawn at [value] (no animation).
class FillBarTrack extends StatelessWidget {
  const FillBarTrack({required this.value, super.key});

  final double value;

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: SizedBox(
        height: 8,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: brand.border),
            FractionallySizedBox(
              alignment: AlignmentDirectional.centerStart,
              widthFactor: value.clamp(0, 1),
              child: DecoratedBox(decoration: BoxDecoration(gradient: brand.accentGradient)),
            ),
          ],
        ),
      ),
    );
  }
}
