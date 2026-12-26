import 'package:material_ui/material_ui.dart';

import '../../app/theme/motion.dart';
import '../../app/theme/tokens.dart';

/// One option of a [SegmentedChoice].
@immutable
class SegmentOption<T> {
  const SegmentOption({required this.value, required this.label});

  final T value;
  final String label;
}

/// Two to four choices on a grey track, the chosen one on a white raised segment (Redesign 2.0, F090): the app
/// language, the question language, a chart's period, a university's tabs. It works as a radio group: TalkBack
/// hears each option as checked or not, in a group where only one can be. Every segment is at least 48 dp tall,
/// and a label too long for its segment shrinks just enough to fit on one line, never split or clipped. The segment's colour change takes no time under
/// Reduce Motion. As with [StatTile], a caller with four long options gives them more room at a large text scale,
/// so shrinking never makes a label smaller than at 1.0.
class SegmentedChoice<T> extends StatelessWidget {
  const SegmentedChoice({required this.options, required this.selected, required this.onChanged, super.key})
    : assert(options.length >= 2 && options.length <= 4, 'two to four options');

  final List<SegmentOption<T>> options;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final dark = theme.brightness == Brightness.dark;
    final track = dark ? brand.border : AppPalette.trackLight;
    final duration = AppMotion.of(context, AppDurations.short);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xs),
      decoration: BoxDecoration(color: track, borderRadius: BorderRadius.circular(AppRadius.md)),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final option in options)
              Expanded(
                child: _Segment(
                  label: option.label,
                  selected: option.value == selected,
                  duration: duration,
                  onTap: () {
                    if (option.value != selected) onChanged(option.value);
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({required this.label, required this.selected, required this.duration, required this.onTap});

  final String label;
  final bool selected;
  final Duration duration;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final brand = BrandColors.of(context);
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      button: true,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: duration,
        curve: AppCurves.standard,
        decoration: BoxDecoration(
          color: selected ? brand.card : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          boxShadow: selected && theme.brightness == Brightness.light ? brand.cardShadow : const [],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: AppSizes.minTapTarget),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      softWrap: false,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelLarge!.copyWith(
                        fontWeight: FontWeight.w700,
                        color: selected ? scheme.primary : brand.muted,
                      ),
                    ),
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
