import 'package:material_ui/material_ui.dart';

import '../../app/theme/sheet.dart';
import '../../app/theme/tokens.dart';

/// Where a run of questions stands, as a row of small bubbles: each filled in its colour once done, a thick ring at
/// [current], a thin one for the rest; long runs take more rows. Decoration: the page says "Question 3 of 10".
class StepBubbles extends StatelessWidget {
  const StepBubbles({required this.colors, required this.current, super.key});

  /// One for each step; null when it isn't done.
  final List<Color?> colors;

  /// The step the student is on; null when none is.
  final int? current;

  static const _row = 15;

  @override
  Widget build(BuildContext context) {
    final ring = SheetColors.read(context).ring;
    final ink = BrandColors.of(context).ink;
    final columns = colors.length > _row ? _row : colors.length;
    return ExcludeSemantics(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final gap = columns > 10 ? 4.0 : 5.0;
          final side = ((constraints.maxWidth - gap * (columns - 1)) / columns).clamp(4.0, 22.0);
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final (i, color) in colors.indexed)
                Container(
                  width: side,
                  height: side,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color,
                    border: color != null
                        ? null
                        : Border.all(color: i == current ? ink : ring, width: i == current ? 2.5 : 1.6),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
