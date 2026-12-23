import 'package:material_ui/material_ui.dart';

import '../../app/theme/tokens.dart';
import 'app_top_bar.dart';

/// A titled screen whose content is not built yet. Strings come from the caller (l10n).
class SectionPlaceholder extends StatelessWidget {
  const SectionPlaceholder({required this.title, required this.message, this.actions = const [], super.key});

  final String title;
  final String message;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppTopBar(title: title, actions: actions),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Text(message, style: theme.textTheme.bodyLarge, textAlign: TextAlign.center),
          ),
        ),
      ),
    );
  }
}
