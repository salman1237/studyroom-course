import 'package:material_ui/material_ui.dart';

import '../../../app/app_info.dart';
import '../../../app/theme/motion.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/brand_header.dart' show BrandBadge;
import '../../../core/widgets/nav_row.dart';

/// About (Redesign 2.0, F099), opened from Profile: the Campus365 logo, the app's name, its version and maker, what it
/// is for; where the questions come from; the disclaimer (not affiliated with any university; readiness is an
/// estimate); the open-source licences, the bundled fonts' OFL among them. The logo settles in with a 300 ms spring,
/// shown at once under Reduce Motion. No link to a page the app doesn't have (no privacy policy URL yet, F066).
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final version = l10n.settingsVersion(localDigits(appVersion, language), localDigits('$appBuild', language));
    Widget section(String title, String body, {Key? key}) => AppCard(
      key: key,
      child: Semantics(
        container: true, // its own node: a card's words never join the licences button below
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              container: true,
              header: true,
              child: Text(
                title,
                style: theme.textTheme.titleSmall!.copyWith(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(body, style: theme.textTheme.bodyMedium),
          ],
        ),
      ),
    );
    return Scaffold(
      appBar: AppTopBar(title: l10n.settingsAbout),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.xl),
          children: [
            const Center(child: _Logo()),
            const SizedBox(height: AppSpacing.lg),
            Semantics(
              header: true,
              child: Text(
                l10n.appTitle,
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall!.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              l10n.aboutBy(version),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium!.copyWith(color: brand.muted),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(l10n.aboutTagline, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
            const SizedBox(height: AppSpacing.xl),
            section(l10n.settingsSourcesTitle, l10n.settingsSources, key: const Key('about-sources')),
            const SizedBox(height: AppSpacing.md),
            section(l10n.settingsDisclaimerTitle, l10n.settingsDisclaimer, key: const Key('about-disclaimer')),
            const SizedBox(height: AppSpacing.md),
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
              child: NavRow(
                icon: Icons.article_outlined,
                title: l10n.settingsLicences,
                onTap: () =>
                    showLicensePage(context: context, applicationName: l10n.appTitle, applicationVersion: version),
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            Text(
              l10n.aboutMadeFor,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall!.copyWith(color: brand.muted, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

/// The Campus365 logo, scaled in from 70 % with the brand's spring (300 ms; at once under Reduce Motion).
class _Logo extends StatelessWidget {
  const _Logo();

  @override
  Widget build(BuildContext context) {
    final duration = AppMotion.of(context, AppDurations.medium);
    return TweenAnimationBuilder<double>(
      key: const Key('about-logo'),
      tween: Tween(begin: duration == Duration.zero ? 1 : 0.7, end: 1),
      duration: duration,
      curve: AppCurves.spring,
      builder: (context, scale, child) => Opacity(
        opacity: ((scale - 0.7) / 0.3).clamp(0, 1),
        child: Transform.scale(scale: scale, child: child),
      ),
      child: const BrandBadge(size: 88),
    );
  }
}
