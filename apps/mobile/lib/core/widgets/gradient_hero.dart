import 'package:material_ui/material_ui.dart';

import '../../app/theme/tokens.dart';

/// The brand's hero card (D-045): the indigo -> violet -> fuchsia gradient with two soft circles, as on the
/// Campus365 web. Text and icons inside are white; every gradient stop keeps white text at 4.5:1 or more (NFR-A3),
/// also under a circle: each lightens the gradient by at most [circleAlphas] white (3% still gives 4.5:1 on `AppPalette.fuchsiaDeep`).
class GradientHero extends StatelessWidget {
  const GradientHero({
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.xl - 4),
    this.borderRadius = const BorderRadius.all(Radius.circular(AppRadius.lg)),
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  /// Rounded all round as a card; the result's full-width hero rounds only its foot.
  final BorderRadius borderRadius;

  /// The two decorative circles' white, kept faint so text over them still meets 4.5:1.
  static const circleAlphas = (0.03, 0.02);

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    final theme = Theme.of(context);
    final onHero = theme.copyWith(
      textTheme: theme.textTheme.apply(bodyColor: Colors.white, displayColor: Colors.white),
      iconTheme: theme.iconTheme.copyWith(color: Colors.white),
    );
    return DecoratedBox(
      decoration: BoxDecoration(gradient: brand.heroGradient, borderRadius: borderRadius, boxShadow: brand.glow),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: Stack(
          children: [
            Positioned(top: -40, right: -30, child: _Circle(size: 150, alpha: circleAlphas.$1)),
            Positioned(bottom: -50, right: 60, child: _Circle(size: 110, alpha: circleAlphas.$2)),
            Padding(
              padding: padding,
              child: Theme(
                data: onHero,
                child: DefaultTextStyle.merge(
                  style: const TextStyle(color: Colors.white),
                  child: IconTheme.merge(
                    data: const IconThemeData(color: Colors.white),
                    child: child,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Circle extends StatelessWidget {
  const _Circle({required this.size, required this.alpha});

  final double size;
  final double alpha;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white.withValues(alpha: alpha),
      ),
    ),
  );
}
