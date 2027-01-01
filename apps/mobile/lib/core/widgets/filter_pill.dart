import 'package:material_ui/material_ui.dart';

import '../../app/theme/tokens.dart';

/// A filter as a pill: the chosen one filled with the pen's ink, the others on the quiet panel colour. It is a [ChoiceChip], so TalkBack reads it as selected or not, and at least 48 dp tall.
class FilterPill extends StatelessWidget {
  const FilterPill({required this.label, required this.selected, required this.onSelected, this.icon, super.key});

  final String label;
  final bool selected;
  final VoidCallback onSelected;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final brand = BrandColors.of(context);
    return ChoiceChip(
      label: Text(label),
      avatar: icon == null ? null : Icon(icon, size: 18, color: selected ? scheme.onPrimary : brand.ink),
      selected: selected,
      onSelected: (_) => onSelected(),
      showCheckmark: false,
      shape: const StadiumBorder(),
      side: BorderSide.none,
      color: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? scheme.primary : brand.card,
      ),
      labelStyle: theme.textTheme.labelLarge?.copyWith(color: selected ? scheme.onPrimary : brand.ink),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.sm),
      materialTapTargetSize: MaterialTapTargetSize.padded,
    );
  }
}
