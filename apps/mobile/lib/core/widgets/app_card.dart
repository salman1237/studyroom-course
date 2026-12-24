import 'package:material_ui/material_ui.dart';

import '../../app/theme/tokens.dart';

/// A white (dark: navy) card with a hairline border and a soft shadow (D-045). With [onTap] the whole card is one
/// tap target with a ripple. [highlighted] draws a brand-coloured border (the current choice); say so in words or an
/// icon label too (Rule E5).
class AppCard extends StatelessWidget {
  const AppCard({
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(AppSpacing.lg),
    this.highlighted = false,
    super.key,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.card),
      side: highlighted
          ? BorderSide(color: Theme.of(context).colorScheme.primary, width: 1.5)
          : BorderSide(color: brand.border),
    );
    final content = Padding(padding: padding, child: child);
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(AppRadius.card), boxShadow: brand.cardShadow),
      child: Material(
        color: brand.card,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: onTap == null ? content : InkWell(onTap: onTap, child: content),
      ),
    );
  }
}
