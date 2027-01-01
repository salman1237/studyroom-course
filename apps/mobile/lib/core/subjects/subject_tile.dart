import 'package:material_ui/material_ui.dart';

import '../../app/theme/tokens.dart';
import '../bubbles/bubble_field.dart';
import 'subject_look.dart';

/// A subject on its own soft colour: its picture in bubbles, its name, and a line about it (Redesign 3.0).
class SubjectTile extends StatelessWidget {
  const SubjectTile({required this.subject, required this.name, required this.onTap, this.line, super.key});

  final String subject;
  final String name;
  final String? line;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final look = SubjectLook.of(subject);
    final colors = look.colors(context);
    final text = Theme.of(context).textTheme;
    final ink = BrandColors.of(context).ink;
    return MergeSemantics(
      child: Semantics(
        button: onTap != null,
        child: Material(
          color: colors.soft,
          borderRadius: BorderRadius.circular(AppRadius.card),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 200), // alone in its row: at large text, on a tablet
                    child: BubbleField(
                      placeBubbles(look.picture, 15, 12),
                      on: colors.fill,
                      second: ink,
                      ring: colors.fill.withValues(alpha: 0.26),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(name, style: text.titleMedium),
                  if (line case final line?) Text(line, style: text.bodyMedium),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
