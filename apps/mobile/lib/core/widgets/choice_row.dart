import 'package:material_ui/material_ui.dart';

import '../../app/theme/motion.dart';
import '../../app/theme/sheet.dart';
import '../../app/theme/tokens.dart';

/// One of several choices as a row with a bubble, filled when it is the chosen one (Redesign 3.0). A radio button to
/// TalkBack; the whole row is the tap target.
class ChoiceRow extends StatelessWidget {
  const ChoiceRow({required this.label, required this.selected, required this.onTap, this.hint, super.key});

  final String label;
  final String? hint;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final sheet = SheetColors.read(context);
    return Semantics(
      container: true,
      inMutuallyExclusiveGroup: true,
      checked: selected,
      enabled: onTap != null,
      label: hint == null ? label : '$label, $hint',
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.card),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Row(
            children: [
              AnimatedContainer(
                duration: AppMotion.of(context, AppDurations.tap),
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? sheet.pen : sheet.pen.withValues(alpha: 0),
                  border: Border.all(color: selected ? sheet.pen : sheet.control, width: 1.9),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: text.titleMedium),
                      if (hint case final hint?)
                        Text(hint, style: text.bodyMedium?.copyWith(color: BrandColors.of(context).muted)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
