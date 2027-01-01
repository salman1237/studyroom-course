import 'package:material_ui/material_ui.dart';

import '../../app/theme/sheet.dart';
import '../../app/theme/tokens.dart';
import '../bubbles/bubble_field.dart';

/// An empty place or a failure (Redesign 3.0): a picture made of bubbles, one sentence, one thing to do. TalkBack reads
/// a failure out when it appears ([announce]).
class BubbleMessage extends StatelessWidget {
  const BubbleMessage({
    required this.picture,
    required this.title,
    this.body,
    this.action,
    this.announce = false,
    super.key,
  });

  final List<String> picture;
  final String title;
  final String? body;
  final Widget? action;
  final bool announce;

  @override
  Widget build(BuildContext context) {
    final sheet = SheetColors.read(context);
    final brand = BrandColors.of(context);
    final text = Theme.of(context).textTheme;
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.35;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 26, vertical: large ? AppSpacing.sm : AppSpacing.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: large ? 110 : 210, // large text: the words and the button need the room
            child: BubbleField(placeBubbles(picture, 17, 15), on: sheet.pen, second: brand.ink, ring: sheet.ring),
          ),
          SizedBox(height: large ? AppSpacing.md : 26),
          Semantics(
            liveRegion: announce,
            child: Column(
              children: [
                Text(title, textAlign: TextAlign.center, style: large ? text.titleMedium : text.titleLarge),
                if (body case final body?) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    body,
                    textAlign: TextAlign.center,
                    style: text.bodyLarge?.copyWith(color: brand.muted),
                  ),
                ],
              ],
            ),
          ),
          if (action case final action?) ...[const SizedBox(height: AppSpacing.lg), action],
        ],
      ),
    );
  }
}
