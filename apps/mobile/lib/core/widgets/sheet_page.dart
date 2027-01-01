import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/sheet.dart';
import '../../app/theme/tokens.dart';

/// A page whose head is the sheet: the strip behind the status bar keeps the sheet's colour, also when the page has
/// scrolled, so words never run under the bar's icons, and the icons are dark or light as that colour needs.
class SheetPage extends StatelessWidget {
  const SheetPage({required this.child, this.color, super.key});

  /// A paper's cover colour in place of the student's sheet.
  final Color? color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final sheet = SheetColors.read(context);
    final ground = color ?? sheet.hero;
    final darkGround = ground.computeLuminance() < 0.3;
    final theme = Theme.of(context);
    final style = (darkGround ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
      systemNavigationBarColor: BrandColors.of(context).ground,
      systemNavigationBarIconBrightness: theme.brightness == Brightness.dark ? Brightness.light : Brightness.dark,
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: style,
      child: Column(
        children: [
          ColoredBox(
            key: const ValueKey('sheet-status-strip'),
            color: ground,
            child: SizedBox(height: MediaQuery.paddingOf(context).top, width: double.infinity),
          ),
          Expanded(
            child: MediaQuery.removePadding(context: context, removeTop: true, child: child),
          ),
        ],
      ),
    );
  }
}
