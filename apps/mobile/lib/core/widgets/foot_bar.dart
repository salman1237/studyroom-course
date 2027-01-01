import 'package:material_ui/material_ui.dart';

import '../../app/theme/tokens.dart';

/// The buttons that stay at the foot of a page, side by side while their words fit, else one under the other.
class FootBar extends StatelessWidget {
  const FootBar({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    final stacked = children.length > 1 && MediaQuery.textScalerOf(context).scale(1) > 1.35;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: brand.ground,
        border: Border(top: BorderSide(color: brand.border)),
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: AppSpacing.md),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, AppSpacing.md, 20, 0),
          child: stacked
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (i, child) in children.reversed.indexed) ...[
                      if (i > 0) const SizedBox(height: AppSpacing.sm),
                      child,
                    ],
                  ],
                )
              : Row(
                  children: [
                    for (final (i, child) in children.indexed) ...[
                      if (i > 0) const SizedBox(width: 10),
                      Expanded(child: child),
                    ],
                  ],
                ),
        ),
      ),
    );
  }
}
