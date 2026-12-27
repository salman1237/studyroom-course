import 'package:material_ui/material_ui.dart';

import '../../app/theme/tokens.dart';

/// A row in a card's list (Redesign 2.0, F099): an icon on a tinted square, a title, an optional line under it, and a
/// chevron when it opens something. With [onTap] TalkBack reads it as one button ("Downloaded papers, 2 papers ·
/// 226 KB on this phone"); without, as one line of words. At least 56 dp tall, so the whole row is the tap target.
class NavRow extends StatelessWidget {
  const NavRow({
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.iconColor,
    this.tint,
    this.trailing,
    this.titleColor,
    super.key,
  });

  final IconData icon;
  final String title;
  final String? subtitle;

  /// Null: a line of words, not a button (no chevron).
  final VoidCallback? onTap;

  /// The icon's colour and its square's fill; the primary colours by default.
  final Color? iconColor;
  final Color? tint;

  /// In place of the chevron (e.g. a progress spinner while it works), shown with or without [onTap].
  final Widget? trailing;

  /// The title's colour (the danger colour for a row that deletes); the text colour by default.
  final Color? titleColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final brand = BrandColors.of(context);
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSizes.minTapTarget + 8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md),
        child: Row(
          children: [
            ExcludeSemantics(
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: tint ?? scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Icon(icon, size: 22, color: iconColor ?? scheme.primary),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleSmall!.copyWith(fontWeight: FontWeight.w700, color: titleColor),
                  ),
                  if (subtitle case final subtitle?) ...[
                    const SizedBox(height: 2),
                    Text(subtitle, style: theme.textTheme.bodySmall!.copyWith(color: brand.muted)),
                  ],
                ],
              ),
            ),
            if (trailing case final trailing?) ...[
              const SizedBox(width: AppSpacing.sm),
              trailing,
            ] else if (onTap != null) ...[
              const SizedBox(width: AppSpacing.sm),
              ExcludeSemantics(child: Icon(Icons.chevron_right_rounded, color: brand.muted)),
            ],
          ],
        ),
      ),
    );
    return MergeSemantics(
      child: Semantics(
        button: onTap != null,
        child: onTap == null ? row : InkWell(onTap: onTap, child: row),
      ),
    );
  }
}
