import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/brand_header.dart';

/// Shown for the moment the stored token is checked (FR-1.3): the brand gradient with the course badge and title
/// (D-045). No animation beyond the spinner: it is on screen for a moment only.
class LaunchScreen extends StatelessWidget {
  const LaunchScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final brand = BrandColors.of(context);
    final title = Theme.of(context).textTheme.headlineSmall!.copyWith(color: Colors.white);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: DecoratedBox(
          decoration: BoxDecoration(gradient: brand.heroGradient),
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const BrandBadge(size: 88),
                    const SizedBox(height: AppSpacing.xl),
                    Text(l10n.appTitle, style: title, textAlign: TextAlign.center),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      l10n.brandEyebrow,
                      style: Theme.of(context).textTheme.bodyLarge!.copyWith(color: Colors.white),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    Semantics(
                      label: l10n.launchChecking,
                      child: const SizedBox.square(
                        dimension: 28,
                        child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
