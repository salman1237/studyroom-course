import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/course_api.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/rise.dart';
import '../../../app/theme/motion.dart';
import '../../papers/data/catalog.dart';
import '../../papers/data/papers_repository.dart';
import '../data/target_controller.dart';
import '../domain/targets.dart';

/// The courses to choose from: course-service, its stored copy offline, or the demo sets in a demo session.
final targetCoursesProvider = FutureProvider.autoDispose<Catalog<List<CourseSummary>>>(
  (ref) => ref.watch(papersRepositoryProvider).courses(),
  retry: (_, _) => null, // the student retries with the button
);

/// Choose a target (FR-2.1): university → unit → version (only when Bangla and English both exist). Shown on first
/// run by the router, and later from Settings (F044) to change it.
class TargetScreen extends ConsumerStatefulWidget {
  const TargetScreen({super.key});

  @override
  ConsumerState<TargetScreen> createState() => _TargetScreenState();
}

class _TargetScreenState extends ConsumerState<TargetScreen> {
  String? _university;
  String? _unit;
  bool _saving = false;

  bool get _atFirstStep => _university == null;

  void _back() => setState(() => _unit != null ? _unit = null : _university = null);

  Future<void> _choose(CourseSummary course) async {
    if (_saving) return;
    setState(() => _saving = true);
    // Taken before saving (defensive): the saved target refreshes the router, which may rebuild this page.
    final router = GoRouter.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final failed = context.l10n.targetSaveFailed;
    try {
      await ref.read(targetProvider.notifier).choose(course.id);
    } on Object {
      messenger.showSnackBar(SnackBar(content: Text(failed)));
      if (mounted) setState(() => _saving = false);
      return;
    }
    if (router.canPop()) {
      router.pop();
    } else {
      router.go(Routes.home);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final courses = ref.watch(targetCoursesProvider);
    return PopScope(
      canPop: _atFirstStep,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        // From step 2 on, the one back button steps up (as system back does), never out of the picker. Its tooltip is
        // the label BackButtonIcon itself announces.
        appBar: AppTopBar(
          title: l10n.targetTitle,
          leading: _atFirstStep
              ? null
              : IconButton(
                  icon: const BackButtonIcon(),
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  onPressed: _back,
                ),
        ),
        body: SafeArea(
          child: switch (courses) {
            AsyncData(:final value) => _picker(context, value),
            AsyncError(:final error) => _failed(context, error),
            _ => Center(
              child: Semantics(label: l10n.targetLoading, child: const CircularProgressIndicator()),
            ),
          },
        ),
      ),
    );
  }

  Widget _failed(BuildContext context, Object error) {
    final l10n = context.l10n;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Notice(
              message: error is CourseApiUnavailable ? l10n.targetLoadFailedOffline : l10n.targetLoadFailed,
              isError: true,
            ),
            const SizedBox(height: AppSpacing.lg),
            PillButton(
              icon: Icons.refresh_rounded,
              label: l10n.tryAgain,
              onPressed: () => ref.invalidate(targetCoursesProvider),
            ),
          ],
        ),
      ),
    );
  }

  Widget _picker(BuildContext context, Catalog<List<CourseSummary>> catalog) {
    final l10n = context.l10n;
    final language = Localizations.localeOf(context).languageCode;
    final targets = groupTargets(catalog.value);
    final current = ref.watch(targetProvider).value;
    final currentPlace = findTarget(targets, current);

    if (targets.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Text(l10n.targetNone, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
        ),
      );
    }

    final university = targets.where((u) => u.code == _university).firstOrNull;
    final unit = university?.units.where((u) => u.code == _unit).firstOrNull;
    final String heading;
    final List<Widget> tiles;
    if (university == null) {
      heading = l10n.targetChooseUniversity;
      tiles = [
        for (final u in targets)
          _tile(
            icon: Icons.account_balance_rounded,
            title: u.code,
            current: currentPlace?.$1.code == u.code,
            onTap: () => setState(() => _university = u.code),
          ),
      ];
    } else if (unit == null) {
      heading = l10n.targetChooseUnit;
      tiles = [
        for (final u in university.units)
          _tile(
            icon: Icons.layers_rounded,
            title: l10n.targetUnit(u.code),
            subtitle: u.hasLanguageChoice
                ? l10n.targetBothVersions
                : l10n.targetChoiceSubtitle(
                    _version(context, u.courses.single),
                    l10n.targetPaperCount(u.courses.single.setCount),
                  ),
            current: currentPlace?.$2 == u,
            onTap: u.hasLanguageChoice ? () => setState(() => _unit = u.code) : () => _choose(u.courses.single),
          ),
      ];
    } else {
      heading = l10n.targetChooseVersion;
      tiles = [
        for (final c in unit.courses)
          _tile(
            icon: Icons.translate_rounded,
            title: _version(context, c),
            subtitle: l10n.targetChoiceSubtitle(c.title.of(language), l10n.targetPaperCount(c.setCount)),
            current: c.id == current,
            onTap: () => _choose(c),
          ),
      ];
    }

    // One scrolling list (notice, heading, choices), so large text never squeezes the choices away.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          // Built whole (a short list): every choice can be scrolled to, at any text size.
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (catalog.offline) ...[Notice(message: l10n.targetOffline), const SizedBox(height: AppSpacing.md)],
                _StepBar(step: university == null ? 0 : (unit == null ? 1 : 2)),
                const SizedBox(height: AppSpacing.lg),
                Rise(
                  key: ValueKey(heading),
                  child: Semantics(
                    header: true,
                    child: Text(heading, style: Theme.of(context).textTheme.headlineSmall),
                  ),
                ),
                // Only on first run: opened from Settings, the student is already there.
                if (!GoRouter.of(context).canPop()) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Rise(
                    key: ValueKey('$heading-hint'),
                    delay: Rise.stagger,
                    child: Text(
                      l10n.targetChangeLater,
                      style: Theme.of(context).textTheme.bodyMedium!
                          .copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.lg),
                for (final (i, tile) in tiles.indexed)
                  Rise(key: ValueKey('$heading-$i'), delay: Rise.stagger * (i + 1), child: tile),
              ],
            ),
          ),
        ),
        if (_saving) const LinearProgressIndicator(),
      ],
    );
  }

  String _version(BuildContext context, CourseSummary course) =>
      course.language == 'bn' ? context.l10n.targetVersionBn : context.l10n.targetVersionEn;

  Widget _tile({
    required IconData icon,
    required String title,
    String? subtitle,
    required bool current,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: AppCard(
        padding: EdgeInsets.zero,
        highlighted: current,
        child: ListTile(
          minTileHeight: AppSizes.minTapTarget + AppSpacing.xl,
          contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.xs),
          leading: ExcludeSemantics(
            child: AnimatedContainer(
              duration: AppMotion.of(context, AppDurations.short),
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: current ? null : scheme.primaryContainer,
                gradient: current ? BrandColors.of(context).accentGradient : null,
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: Icon(icon, color: current ? Colors.white : scheme.onPrimaryContainer),
            ),
          ),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: subtitle == null ? null : Text(subtitle),
          // Redesign 2.0 (F091): the current choice wears a filled tick, the others say where they lead.
          trailing: current
              ? Icon(Icons.check_circle, size: 28, color: scheme.primary, semanticLabel: context.l10n.targetCurrent)
              : const Icon(Icons.chevron_right_rounded),
          enabled: !_saving,
          onTap: onTap,
        ),
      ),
    );
  }
}

/// How far along the picker is (university, unit, version): decoration only, the heading says where you are.
class _StepBar extends StatelessWidget {
  const _StepBar({required this.step});

  final int step;

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    final duration = AppMotion.of(context, AppDurations.medium);
    return ExcludeSemantics(
      child: Row(
        children: [
          for (var i = 0; i < 3; i++) ...[
            if (i > 0) const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: AnimatedContainer(
                duration: duration,
                curve: AppCurves.standard,
                height: 6,
                decoration: BoxDecoration(
                  gradient: i <= step ? brand.accentGradient : null,
                  color: i <= step ? null : Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
