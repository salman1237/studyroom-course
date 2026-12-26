import 'package:material_ui/material_ui.dart';

import '../../app/theme/tokens.dart';

/// One number with its name under it, beside a tinted icon (Redesign 2.0, F090): the home screen's streak / answered
/// / saved tiles, the result's right / wrong / blank / time. TalkBack reads it as one line, "6 days, Streak". The
/// value and the label each stay on one line and shrink to fit at a large text size, never split or clipped. The icon is decoration: the label says what
/// the number is, and colour never carries the meaning alone. Shrinking to fit must not make the words smaller than
/// at text scale 1.0: a caller laying tiles side by side gives each one more room at a large text scale (stacks or
/// wraps them), as the home and result screens do.
class StatTile extends StatelessWidget {
  const StatTile({
    required this.icon,
    required this.value,
    required this.label,
    this.tint,
    this.iconColor,
    this.onTap,
    super.key,
  });

  final IconData icon;
  final String value;
  final String label;

  /// The icon square's fill; the primary container colour by default.
  final Color? tint;

  /// The icon's colour; the primary colour by default.
  final Color? iconColor;
  final VoidCallback? onTap;

  static TextStyle _valueStyle(ThemeData theme) => theme.textTheme.titleLarge!.copyWith(fontWeight: FontWeight.w800);

  static TextStyle _labelStyle(ThemeData theme, BrandColors brand) =>
      theme.textTheme.bodySmall!.copyWith(color: brand.muted);

  /// The width a tile needs to show [value] and [label] whole at this text size (nothing shrunk): callers lay tiles
  /// out by it (F092: as many side by side as fit).
  static double widthFor(BuildContext context, String value, String label) {
    final theme = Theme.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    double width(String text, TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: direction,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final w = painter.width;
      painter.dispose();
      return w;
    }

    final words = [width(value, _valueStyle(theme)), width(label, _labelStyle(theme, BrandColors.of(context)))];
    return words.reduce((a, b) => a > b ? a : b) + 2 * AppSpacing.md + 2; // padding and the 1 dp border each side
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final brand = BrandColors.of(context);
    final body = Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: tint ?? scheme.primaryContainer,
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: Icon(icon, size: 18, color: iconColor ?? scheme.primary),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          // One line each: a number split over two lines can be misread ("1,28" / "4"), so a value or label too
          // wide for the tile at a large text size shrinks just enough to fit whole.
          _OneLine(value, style: _valueStyle(theme)),
          const SizedBox(height: 2),
          _OneLine(label, style: _labelStyle(theme, brand)),
        ],
      ),
    );
    return Semantics(
      container: true,
      button: onTap != null,
      label: '$value, $label',
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: brand.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: BorderSide(color: brand.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: onTap == null ? body : InkWell(onTap: onTap, child: body),
      ),
    );
  }
}

class _OneLine extends StatelessWidget {
  const _OneLine(this.text, {required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: AlignmentDirectional.centerStart,
    child: Text(text, style: style, maxLines: 1, softWrap: false),
  );
}
