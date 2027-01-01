import 'package:material_ui/material_ui.dart';

import '../../app/theme/tokens.dart';

/// One big number with its name under it. TalkBack hears "90, questions".
class Figure extends StatelessWidget {
  const Figure({required this.value, required this.label, this.color, super.key});

  final String value;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Semantics(
      container: true,
      label: '$value, $label',
      excludeSemantics: true,
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value, maxLines: 1, softWrap: false, style: text.headlineMedium?.copyWith(color: color)),
          ),
          Text(label, textAlign: TextAlign.center, style: text.bodySmall),
        ],
      ),
    );
  }
}

/// Up to four [Figure]s side by side, two across with large text.
class FigureRow extends StatelessWidget {
  const FigureRow(this.figures, {super.key});

  final List<Widget> figures;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final large = MediaQuery.textScalerOf(context).scale(1) > 1.35;
      final columns = large && figures.length > 2 ? 2 : figures.length;
      final width = (constraints.maxWidth - AppSpacing.sm * (columns - 1)) / columns;
      return Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.md,
        children: [for (final figure in figures) SizedBox(width: width, child: figure)],
      );
    },
  );
}
