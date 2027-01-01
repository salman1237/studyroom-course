import 'package:material_ui/material_ui.dart';

import '../../app/theme/tokens.dart';

/// An icon on a soft circle beside a short heading and a line about it: a rule, a fact.
class IconLine extends StatelessWidget {
  const IconLine({required this.icon, required this.title, this.body, this.color, this.ground, super.key});

  final IconData icon;
  final String title;
  final String? body;

  /// The icon's colour and its circle's; the pen's by default.
  final Color? color;
  final Color? ground;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          children: [
            ExcludeSemantics(
              child: Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(shape: BoxShape.circle, color: ground ?? scheme.primaryContainer),
                child: Icon(icon, size: 22, color: color ?? scheme.onPrimaryContainer),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleMedium),
                  if (body case final body?)
                    Text(body, style: theme.textTheme.bodyMedium?.copyWith(color: BrandColors.of(context).muted)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
