import 'package:material_ui/material_ui.dart';

import '../../app/theme/tokens.dart';
import '../bubbles/bubble_field.dart';
import 'subject_look.dart';

/// A subject's picture, small, on its soft colour. Decoration: its name stands beside it.
class SubjectBadge extends StatelessWidget {
  const SubjectBadge(this.subject, {this.size = 46, super.key});

  final String subject;
  final double size;

  @override
  Widget build(BuildContext context) {
    final look = SubjectLook.of(subject);
    final colors = look.colors(context);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: colors.soft, borderRadius: BorderRadius.circular(size / 3)),
      child: SizedBox(
        width: size * 0.62,
        child: BubbleField(look.picture, on: colors.fill, second: BrandColors.of(context).ink, rings: false),
      ),
    );
  }
}
