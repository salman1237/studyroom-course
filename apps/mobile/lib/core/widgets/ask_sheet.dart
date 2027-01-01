import 'package:material_ui/material_ui.dart';

import '../../app/theme/tokens.dart';
import 'pill_button.dart';

/// The content of a bottom sheet that asks one thing (Redesign 3.0): a picture, a question, a line about it, and the
/// answers as buttons one under another. At large text the words scroll and the buttons stay in view.
class AskSheet extends StatelessWidget {
  const AskSheet({
    required this.title,
    required this.body,
    required this.buttons,
    this.top,
    this.centred = false,
    super.key,
  });

  final Widget? top;
  final String title;
  final String body;
  final List<Widget> buttons;
  final bool centred;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final align = centred ? TextAlign.center : TextAlign.start;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (top case final top?) ...[Center(child: top), const SizedBox(height: 14)],
                    Semantics(
                      header: true,
                      child: Text(title, textAlign: align, style: text.headlineMedium),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      body,
                      textAlign: align,
                      style: text.bodyLarge?.copyWith(color: BrandColors.of(context).muted),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            for (final (i, button) in buttons.indexed) ...[if (i > 0) const SizedBox(height: 10), button],
          ],
        ),
      ),
    );
  }
}

/// Asks before something that can't be taken back, in a bottom sheet over the tabs: true only for [yes].
Future<bool> askBefore(
  BuildContext context, {
  required String title,
  required String body,
  required String yes,
  required String no,
}) async =>
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true, // large text: the buttons stay reachable
      useRootNavigator: true,
      builder: (context) => AskSheet(
        title: title,
        body: body,
        buttons: [
          PillButton(
            key: const ValueKey('ask-yes'),
            label: yes,
            tone: PillTone.danger,
            onPressed: () => Navigator.of(context).pop(true),
          ),
          PillButton(
            key: const ValueKey('ask-no'),
            label: no,
            tone: PillTone.secondary,
            onPressed: () => Navigator.of(context).pop(false),
          ),
        ],
      ),
    ) ??
    false;
