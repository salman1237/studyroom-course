import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_info.dart';
import '../../../app/routes.dart';
import '../../../app/theme/icons.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/brand_badge.dart';
import '../../../core/widgets/nav_row.dart';
import '../../../core/widgets/page_top.dart';

/// About (Redesign 3.0, F109), opened from Profile: the Campus365 logo, the app's name, its version and maker, what it
/// is for; where the questions come from; the disclaimer (not affiliated with any university; readiness is an
/// estimate); the open-source licences, the bundled fonts' OFL among them. No link to a page the app doesn't have (no
/// privacy policy URL yet, F066).
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final muted = BrandColors.of(context).muted;
    final language = Localizations.localeOf(context).languageCode;
    final version = l10n.settingsVersion(localDigits(appVersion, language), localDigits('$appBuild', language));
    Widget section(String title, String body, {Key? key}) => Semantics(
      key: key,
      container: true, // its own node: its words never join the licences button below
      child: Padding(
        padding: const EdgeInsets.only(top: 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(container: true, header: true, child: Text(title, style: text.titleLarge)),
            const SizedBox(height: 6),
            Text(body, style: text.bodyLarge?.copyWith(color: muted)),
          ],
        ),
      ),
    );
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            PageTop(
              title: l10n.settingsAbout,
              onBack: () => context.canPop() ? context.pop() : context.go(Routes.profile),
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(20, AppSpacing.sm, 20, MediaQuery.paddingOf(context).bottom + 24),
                children: [
                  Row(
                    children: [
                      const BrandBadge(key: Key('about-logo'), size: 76, round: true),
                      const SizedBox(width: AppSpacing.lg),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Semantics(header: true, child: Text(l10n.appTitle, style: text.headlineMedium)),
                            Text(l10n.aboutBy(version), style: text.bodyMedium?.copyWith(color: muted)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Text(l10n.aboutTagline, style: text.bodyLarge?.copyWith(fontSize: 18)),
                  section(l10n.settingsSourcesTitle, l10n.settingsSources, key: const Key('about-sources')),
                  section(l10n.settingsDisclaimerTitle, l10n.settingsDisclaimer, key: const Key('about-disclaimer')),
                  const SizedBox(height: 20),
                  NavRow(
                    icon: AppIcons.papers,
                    title: l10n.settingsLicences,
                    onTap: () =>
                        showLicensePage(context: context, applicationName: l10n.appTitle, applicationVersion: version),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    l10n.aboutMadeFor,
                    textAlign: TextAlign.center,
                    style: text.bodySmall?.copyWith(color: muted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
