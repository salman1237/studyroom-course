import 'package:material_ui/material_ui.dart';

import '../../app/theme/tokens.dart';

/// A setting that is on or off, with a line saying what it does (Redesign 2.0, F090). The whole row is the tap
/// target, and TalkBack reads it as one switch: its title, its hint, and whether it is on. Turning it changes
/// nothing by itself: the caller decides in [onChanged].
class SwitchRow extends StatelessWidget {
  const SwitchRow({required this.title, required this.value, required this.onChanged, this.hint, super.key});

  final String title;
  final String? hint;
  final bool value;

  /// Null greys the row out (the setting can't be changed now).
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final enabled = onChanged != null;
    // One node for TalkBack: the title, the hint, on or off; the switch inside is only what is drawn.
    return Semantics(
      container: true,
      toggled: value,
      enabled: enabled,
      label: title,
      hint: hint,
      onTap: enabled ? () => onChanged!(!value) : null,
      excludeSemantics: true,
      child: InkWell(
        onTap: enabled ? () => onChanged!(!value) : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSizes.minTapTarget + 8),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(title, style: theme.textTheme.titleSmall!.copyWith(fontWeight: FontWeight.w700)),
                      if (hint case final hint?) ...[
                        const SizedBox(height: 2),
                        Text(hint, style: theme.textTheme.bodySmall!.copyWith(color: brand.muted)),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Switch(value: value, onChanged: onChanged),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
