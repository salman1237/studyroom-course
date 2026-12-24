import 'package:material_ui/material_ui.dart';

import '../../app/theme/motion.dart';
import '../../app/theme/tokens.dart';

enum PillTone {
  /// The screen's main action: the brand gradient with white text.
  primary,

  /// A second action: the card colour with a border and brand-coloured text.
  secondary,
}

/// The web's pill button (D-045): at least 52 dp tall, it presses in a little (150 ms) and shows a spinner while
/// [loading]. Disabled when [onPressed] is null or while loading.
class PillButton extends StatefulWidget {
  const PillButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.tone = PillTone.primary,
    this.loading = false,
    this.expand = true,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final PillTone tone;
  final bool loading;

  /// Fill the available width (the default) or hug the label.
  final bool expand;

  @override
  State<PillButton> createState() => _PillButtonState();
}

class _PillButtonState extends State<PillButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final enabled = widget.onPressed != null && !widget.loading;
    final primary = widget.tone == PillTone.primary;
    // Loading keeps the button's look (busy, not disabled); only a missing callback greys it out.
    final looksEnabled = widget.onPressed != null;
    final foreground = !looksEnabled
        ? scheme.onSurface.withValues(alpha: 0.5)
        : primary
        ? Colors.white
        : scheme.primary;
    final decoration = BoxDecoration(
      gradient: primary && looksEnabled ? brand.heroGradient : null,
      color: primary ? (looksEnabled ? null : scheme.surfaceContainerHighest) : brand.card,
      borderRadius: BorderRadius.circular(AppRadius.pill),
      border: primary ? null : Border.all(color: brand.border),
      boxShadow: primary && looksEnabled ? brand.glow : null,
    );
    final textStyle = Theme.of(context).textTheme.labelLarge!.copyWith(fontSize: 15, color: foreground);
    final leading = widget.loading
        ? SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2.4, color: foreground))
        : widget.icon == null
        ? null
        : Icon(widget.icon, size: 20, color: foreground);
    return Semantics(
      button: true,
      enabled: enabled,
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1,
        duration: AppMotion.of(context, AppDurations.tap),
        curve: AppCurves.standard,
        child: DecoratedBox(
          decoration: decoration,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: enabled ? widget.onPressed : null,
              onHighlightChanged: (value) => setState(() => _pressed = value),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: AppSizes.buttonHeight, minWidth: AppSizes.minTapTarget),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl, vertical: AppSpacing.md),
                  child: Row(
                    mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (leading != null) ...[leading, const SizedBox(width: AppSpacing.sm)],
                      Flexible(
                        child: Text(widget.label, style: textStyle, textAlign: TextAlign.center),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
