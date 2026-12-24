import 'package:material_ui/material_ui.dart';

import '../../app/theme/tokens.dart';

/// A filter as a pill (D-045): the chosen one filled with the primary colour, the others on the card colour with a
/// thin border. It is a [ChoiceChip], so TalkBack reads it as selected or not, and at least 48 dp tall.
class FilterPill extends StatelessWidget {
  const FilterPill({required this.label, required this.selected, required this.onSelected, super.key});

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final brand = BrandColors.of(context);
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onSelected(),
      showCheckmark: false,
      shape: const StadiumBorder(),
      side: BorderSide(color: selected ? scheme.primary : brand.border),
      color: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? scheme.primary : brand.card,
      ),
      labelStyle: theme.textTheme.labelLarge?.copyWith(
        fontWeight: FontWeight.w700,
        color: selected ? scheme.onPrimary : brand.muted,
      ),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
      materialTapTargetSize: MaterialTapTargetSize.padded,
    );
  }
}
