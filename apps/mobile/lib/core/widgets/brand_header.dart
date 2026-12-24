import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/tokens.dart';
import '../l10n/l10n.dart';

/// The brand's gradient header, as on the Campus365 web's sign-in (D-045): the hero gradient running up under the
/// status bar (whose icons turn white), rounded at the bottom, with the course badge, "Campus365 · Study Room", the
/// title and a line under it. Every gradient stop keeps white text at 4.5:1 (NFR-A3).
class BrandHeader extends StatelessWidget {
  const BrandHeader({required this.title, this.subtitle, super.key});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    final text = Theme.of(context).textTheme.apply(bodyColor: Colors.white, displayColor: Colors.white);
    final insets = MediaQuery.paddingOf(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: brand.heroGradient,
          borderRadius: const BorderRadius.vertical(bottom: Radius.circular(36)),
          boxShadow: brand.glow,
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.xl + 4 + insets.left,
            insets.top + AppSpacing.xl,
            AppSpacing.xl + 4 + insets.right,
            AppSpacing.xl + 4,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const BrandBadge(),
              const SizedBox(height: AppSpacing.xl),
              Text(context.l10n.brandEyebrow, style: text.labelLarge!.copyWith(letterSpacing: 0.4)),
              const SizedBox(height: AppSpacing.sm),
              Semantics(header: true, child: Text(title, style: text.headlineMedium)),
              if (subtitle case final subtitle?) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(subtitle, style: text.bodyLarge),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The course's mark: an open book in a frosted rounded square. Decoration only (the title says what it is).
class BrandBadge extends StatelessWidget {
  const BrandBadge({this.size = 64, super.key});

  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(size * 0.3),
        border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
      ),
      child: Icon(Icons.auto_stories_rounded, color: Colors.white, size: size * 0.5),
    ),
  );
}
