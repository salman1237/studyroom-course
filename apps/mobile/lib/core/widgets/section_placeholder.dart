import 'package:material_ui/material_ui.dart';

import '../../app/theme/tokens.dart';

/// A titled screen whose content is not built yet. Strings come from the caller (l10n).
class SectionPlaceholder extends StatelessWidget {
  const SectionPlaceholder({required this.title, required this.message, super.key});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Text(message, style: theme.textTheme.bodyLarge, textAlign: TextAlign.center),
          ),
        ),
      ),
    );
  }
}
