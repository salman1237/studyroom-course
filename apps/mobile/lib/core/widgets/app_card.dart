import 'package:material_ui/material_ui.dart';

import '../../app/theme/sheet.dart';
import '../../app/theme/tokens.dart';

/// A quiet flat panel on the paper (Redesign 3.0: no border, no shadow). With [onTap] the whole card is one tap target
/// with a ripple. [highlighted] draws the pen's outline (the current choice); say so in words or an icon label too
/// (Rule E5).
class AppCard extends StatelessWidget {
  const AppCard({
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(18),
    this.highlighted = false,
    this.color,
    super.key,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final bool highlighted;

  /// Its ground in place of the panel's (a subject's soft colour, a paper's cover).
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final content = Padding(padding: padding, child: child);
    return Material(
      color: color ?? BrandColors.of(context).card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: highlighted ? BorderSide(color: SheetColors.read(context).pen, width: 2.5) : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: onTap == null ? content : InkWell(onTap: onTap, child: content),
    );
  }
}
