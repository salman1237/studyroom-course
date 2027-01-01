import 'package:material_ui/material_ui.dart';

import '../../app/theme/sheet.dart';
import '../../app/theme/tokens.dart';

/// The student's sheet: the one loud ground of a page (Redesign 3.0), in the colour the student chose; at night a dark
/// sheet with that colour in its bubbles. Words and icons inside take [SheetColors.onHero].
class SheetHero extends StatelessWidget {
  const SheetHero({
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.xl - 4),
    this.borderRadius = const BorderRadius.all(Radius.circular(AppRadius.card)),
    this.color,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  /// Rounded all round as a card; a page's full-width hero has none.
  final BorderRadius borderRadius;

  /// A paper's cover colour ([SheetPalette.cover]) in place of the student's sheet; its words are the dark ink in
  /// either theme.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sheet = SheetColors.read(context);
    final ink = color == null ? sheet.onHero : SheetPalette.onSheet;
    return Theme(
      data: theme.copyWith(
        textTheme: theme.textTheme.apply(bodyColor: ink, displayColor: ink),
        iconTheme: theme.iconTheme.copyWith(color: ink),
        extensions: [
          ...theme.extensions.values.where((e) => e is! SheetColors),
          if (color case final cover?) sheet.onCover(cover) else sheet,
        ],
      ),
      child: Material(
        color: color ?? sheet.hero,
        borderRadius: borderRadius,
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: padding,
          child: DefaultTextStyle.merge(
            style: TextStyle(color: ink),
            child: IconTheme.merge(
              data: IconThemeData(color: ink),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}
