import 'package:material_ui/material_ui.dart';

import '../../app/theme/tokens.dart';

/// A round button with only an icon, on the quiet ground; its [tooltip] is what TalkBack says.
class RoundIconButton extends StatelessWidget {
  const RoundIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.selected = false,
    this.ground,
    super.key,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  /// Filled with the pen's ink; say what is on in the [tooltip] too.
  final bool selected;

  /// In place of the quiet ground (on a cover).
  final Color? ground;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: tooltip,
      isSelected: selected,
      onPressed: onPressed,
      icon: Icon(icon, size: 22),
      style: IconButton.styleFrom(
        minimumSize: const Size.square(AppSizes.minTapTarget),
        backgroundColor: selected ? scheme.primary : ground ?? BrandColors.of(context).card,
        foregroundColor: selected ? scheme.onPrimary : IconTheme.of(context).color ?? scheme.onSurface,
        shape: const CircleBorder(),
      ),
    );
  }
}
