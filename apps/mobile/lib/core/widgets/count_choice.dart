import 'package:material_ui/material_ui.dart';

import '../../app/theme/tokens.dart';
import '../l10n/digits.dart';
import 'option_bubble.dart';

/// "How many": each number in a large bubble, the chosen one filled with the pen (Redesign 3.0). Radio buttons to
/// TalkBack.
class CountChoice extends StatelessWidget {
  const CountChoice({required this.counts, required this.selected, required this.onSelected, super.key});

  final List<int> counts;
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final language = Localizations.localeOf(context).languageCode;
    return Wrap(
      spacing: 14,
      runSpacing: AppSpacing.sm,
      children: [
        for (final n in counts)
          Semantics(
            key: ValueKey('count-$n'),
            container: true,
            inMutuallyExclusiveGroup: true,
            checked: n == selected,
            label: localDigits('$n', language),
            onTap: () => onSelected(n),
            excludeSemantics: true,
            child: InkResponse(
              onTap: () => onSelected(n),
              child: OptionBubble(label: localDigits('$n', language), filled: n == selected, size: 64, fontSize: 24),
            ),
          ),
      ],
    );
  }
}
