import 'package:material_ui/material_ui.dart';

import '../../app/theme/tokens.dart';
import '../l10n/l10n.dart';

/// The one note under every question, paper and result (D-095, the client's wording): where the questions come
/// from, that AI can make mistakes, and to check with a book.
class PracticeNote extends StatelessWidget {
  const PracticeNote({this.color, super.key});

  /// The text's colour where the ground isn't the page's own (a hero, a card's coloured side).
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(
    context.l10n.practiceNote,
    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: color ?? BrandColors.of(context).muted),
  );
}
