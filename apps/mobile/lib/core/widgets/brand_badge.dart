import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

/// The Campus365 logo from the official brand kit (F073) on a white rounded tile, so its colours stay true on any
/// ground. Decoration only (the title says what it is).
class BrandBadge extends StatelessWidget {
  const BrandBadge({this.size = 64, this.round = false, super.key});

  static const logoAsset = 'assets/brand/campus365_icon.svg';

  final double size;

  /// A white disc in place of the rounded tile.
  final bool round;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(size * (round ? 0.5 : 0.3))),
      child: SvgPicture.asset(logoAsset),
    ),
  );
}
