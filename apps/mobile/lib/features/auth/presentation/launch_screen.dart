import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/motion.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/brand_header.dart';
import '../../../core/widgets/rise.dart';

/// Shown for the moment the stored token is checked (FR-1.3): the brand gradient with the Campus365 logo and the title
/// (D-045). Redesign 2.0 (F091): the logo pops in with the spring and the words rise; under Reduce Motion everything is
/// in place on the first frame.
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
                    TweenAnimationBuilder<double>(
                      key: const ValueKey('launch-logo'),
                      tween: Tween(begin: 0.6, end: 1),
                      duration: AppMotion.of(context, AppDurations.lift),
                      curve: AppCurves.spring,
                      builder: (context, scale, child) => Transform.scale(scale: scale, child: child),
                      child: const BrandBadge(size: 96),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    Rise(
                      child: Text(l10n.appTitle, style: title, textAlign: TextAlign.center),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Rise(
                      delay: Rise.stagger,
                      child: Text(
                        l10n.brandEyebrow,
                        style: Theme.of(context).textTheme.bodyLarge!.copyWith(color: Colors.white),
                        textAlign: TextAlign.center,
                      ),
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
