import 'package:flutter/semantics.dart' show AttributedString, LocaleStringAttribute;
import 'package:material_ui/material_ui.dart';

import '../../app/theme/motion.dart';
import '../../app/theme/tokens.dart';

/// One option of a [SegmentedChoice].
@immutable
class SegmentOption<T> {
  const SegmentOption({required this.value, required this.label, this.locale});

  final T value;
  final String label;

  /// The language [label] is written in, when it isn't the app's (a language's own name, written in that
  /// language): drawn and read out in that language.
  final Locale? locale;
}

/// Two to four choices on a grey track, the chosen one on a white raised segment (Redesign 2.0, F090): the app
/// language, the question language, a chart's period, a university's tabs. It works as a radio group: TalkBack
/// hears each option as checked or not, in a group where only one can be. Every segment is at least 48 dp tall,
/// and a label too long for its segment shrinks just enough to fit on one line, never split or clipped. When side by
/// side a label would have to shrink below its size at text scale 1.0 (long labels at a large text scale, F097), the
/// segments stand one under the other instead, each the full width. The segment's colour change takes no time under
/// Reduce Motion. It measures its width with a [LayoutBuilder], so it can't sit inside a parent that asks for
/// intrinsic sizes (an [IntrinsicWidth], an [AlertDialog]'s content): give it a fixed or full width there.
/// [compact]: smaller labels with less room around them, for four short tabs in a row (a university's page, F098).
class SegmentedChoice<T> extends StatelessWidget {
  const SegmentedChoice({
    required this.options,
    required this.selected,
    required this.onChanged,
    this.compact = false,
    super.key,
  }) : assert(options.length >= 2 && options.length <= 4, 'two to four options');

  final List<SegmentOption<T>> options;
  final T selected;
  final ValueChanged<T> onChanged;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final dark = theme.brightness == Brightness.dark;
    final track = dark ? brand.border : AppPalette.trackLight;
    final duration = AppMotion.of(context, AppDurations.short);
    final scaler = MediaQuery.textScalerOf(context);
    final style = _Segment.labelStyle(theme, compact: compact);
    final side = _Segment.sideOf(compact: compact);
    final direction = Directionality.of(context);
    final locale = Localizations.maybeLocaleOf(context);
    List<_Segment> segments() => [
      for (final option in options)
        _Segment(
          label: option.label,
          labelLocale: option.locale,
          selected: option.value == selected,
          duration: duration,
          compact: compact,
          onTap: () {
            if (option.value != selected) onChanged(option.value);
          },
        ),
    ];
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xs),
      decoration: BoxDecoration(color: track, borderRadius: BorderRadius.circular(AppRadius.md)),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final room = constraints.maxWidth / options.length - 2 * side;
          // side by side, FittedBox draws a label at room / width of its scaled size: at least its size at 1.0
          final fits = options.every(
            (o) => _width(o.label, style, scaler, direction, o.locale ?? locale) <= room * scaler.scale(1) + 0.5,
          );
          if (!fits) {
            return Column(
              key: const Key('segments-stacked'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: segments(),
            );
          }
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [for (final segment in segments()) Expanded(child: segment)],
            ),
          );
        },
      ),
    );
  }

  static double _width(String label, TextStyle style, TextScaler scaler, TextDirection direction, Locale? locale) {
    final painter = TextPainter(
      text: TextSpan(text: label, style: style, locale: locale),
      textDirection: direction,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }
}

class _Segment extends StatelessWidget {
  const _Segment({
    required this.label,
    required this.selected,
    required this.duration,
    required this.onTap,
    required this.compact,
    this.labelLocale,
  });

  final String label;
  final Locale? labelLocale;
  final bool selected;
  final Duration duration;
  final VoidCallback onTap;
  final bool compact;

  static double sideOf({required bool compact}) => compact ? AppSpacing.xs : AppSpacing.sm;

  static TextStyle labelStyle(ThemeData theme, {required bool compact}) =>
      (compact ? theme.textTheme.labelMedium! : theme.textTheme.labelLarge!).copyWith(fontWeight: FontWeight.w700);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final brand = BrandColors.of(context);
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      button: true,
      label: labelLocale == null ? label : null,
      attributedLabel: switch (labelLocale) {
        final locale? => AttributedString(
          label,
          attributes: [
            LocaleStringAttribute(
              range: TextRange(start: 0, end: label.length),
              locale: locale,
            ),
          ],
        ),
        null => null,
      },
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
                padding: EdgeInsets.symmetric(
                  horizontal: sideOf(compact: compact),
                  vertical: AppSpacing.xs,
                ),
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      locale: labelLocale,
                      maxLines: 1,
                      softWrap: false,
                      textAlign: TextAlign.center,
                      style: labelStyle(
                        theme,
                        compact: compact,
                      ).copyWith(color: selected ? scheme.primary : brand.muted),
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
