import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/icons.dart';
import '../../../app/theme/sheet.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/course_api.dart';
import '../../../core/bubbles/bubble_field.dart';
import '../../../core/bubbles/bubble_glyphs.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/subjects/subject_look.dart';
import '../../../core/widgets/bubble_message.dart';
import '../../../core/widgets/demo_badge.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/option_bubble.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/round_icon_button.dart';
import '../../../core/widgets/sheet_hero.dart';
import '../../papers/data/catalog.dart';
import '../../papers/data/papers_repository.dart';
import '../../universities/data/guide_repository.dart';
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
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              // From step 2 on, the one back button steps up (as system back does), never out of the picker; on the
              // first run's first step there is nowhere to go back to.
              Padding(
                padding: const EdgeInsets.fromLTRB(10, AppSpacing.xs, 20, AppSpacing.xs),
                child: SizedBox(
                  height: AppSizes.minTapTarget,
                  child: Row(
                    children: [
                      if (!_atFirstStep || GoRouter.of(context).canPop())
                        RoundIconButton(
                          icon: AppIcons.arrowBack,
                          tooltip: context.l10n.back,
                          ground: Colors.transparent,
                          onPressed: _atFirstStep ? () => context.pop() : _back,
                        ),
                      const Spacer(),
                      const GuestBadge(),
                      const SizedBox(width: AppSpacing.md),
                      _Steps(_atFirstStep ? 1 : (_unit == null ? 2 : 3)),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: switch (courses) {
                  AsyncData(:final value) => _picker(context, value),
                  AsyncError(:final error) => _failed(context, error),
                  _ => Center(
                    child: Semantics(label: l10n.targetLoading, child: const CircularProgressIndicator()),
                  ),
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _failed(BuildContext context, Object error) {
    final l10n = context.l10n;
    return Center(
      child: SingleChildScrollView(
        child: BubbleMessage(
          picture: error is CourseApiUnavailable ? BubblePictures.cloud : BubblePictures.cross,
          announce: true,
          title: error is CourseApiUnavailable ? l10n.targetLoadFailedOffline : l10n.targetLoadFailed,
          action: PillButton(
            label: l10n.tryAgain,
            expand: false,
            onPressed: () => ref.invalidate(targetCoursesProvider),
          ),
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
        child: BubbleMessage(picture: BubblePictures.university, title: l10n.targetNone),
      );
    }

    final university = targets.where((u) => u.code == _university).firstOrNull;
    final unit = university?.units.where((u) => u.code == _unit).firstOrNull;
    final guide = ref.watch(guideProvider).value?.guide;
    final String heading;
    final Widget choices;
    if (university == null) {
      heading = l10n.targetChooseUniversity;
      choices = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          for (final (i, u) in targets.indexed)
            _UniversityCover(
              code: u.code,
              name: guide?.byId(u.code)?.name.of(language),
              color: SheetPalette.cover(i * 3),
              papers: [for (final unit in u.units) ...unit.courses].fold(0, (sum, c) => sum + c.setCount),
              current: currentPlace?.$1.code == u.code,
              onTap: _saving ? null : () => setState(() => _university = u.code),
            ),
        ],
      );
    } else if (unit == null) {
      heading = l10n.targetChooseUnitOf(university.code);
      choices = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final u in university.units)
            _UnitRow(
              code: u.code,
              line: u.hasLanguageChoice
                  ? l10n.targetBothVersions
                  : l10n.targetChoiceSubtitle(
                      _version(context, u.courses.single),
                      l10n.targetPaperCount(u.courses.single.setCount),
                    ),
              current: currentPlace?.$2 == u,
              onTap: _saving
                  ? null
                  : u.hasLanguageChoice
                  ? () => setState(() => _unit = u.code)
                  : () => _choose(u.courses.single),
            ),
        ],
      );
    } else {
      heading = l10n.targetChooseVersion;
      final tiles = [
        for (final c in unit.courses)
          _VersionTile(
            look: c.language == 'bn' ? SubjectLook.bangla : SubjectLook.english,
            title: _version(context, c),
            line: l10n.targetPaperCount(c.setCount),
            current: c.id == current,
            onTap: _saving ? null : () => _choose(c),
          ),
      ];
      choices = MediaQuery.textScalerOf(context).scale(1) > 1.35
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 14, children: tiles)
          : IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 14,
                children: [for (final tile in tiles) Expanded(child: tile)],
              ),
            );
    }

    // One scrolling list (notice, heading, choices), so large text never squeezes the choices away.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          // Built whole (a short list): every choice can be scrolled to, at any text size.
          child: SingleChildScrollView(
            key: ValueKey(heading), // each step starts at its top
            padding: EdgeInsets.fromLTRB(20, 2, 20, MediaQuery.paddingOf(context).bottom + AppSpacing.xl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (catalog.offline) ...[Notice(message: l10n.targetOffline), const SizedBox(height: AppSpacing.md)],
                Semantics(header: true, child: Text(heading, style: Theme.of(context).textTheme.displaySmall)),
                const SizedBox(height: AppSpacing.lg),
                choices,
                // Only on first run: opened from Profile, the student is already changing it.
                if (!GoRouter.of(context).canPop()) ...[
                  const SizedBox(height: 20),
                  Text(
                    l10n.targetChangeLater,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: BrandColors.of(context).muted),
                  ),
                ],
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
}

/// "Current", in the ink on a cover or a subject's colour: which choice is the student's target now.
class _Current extends StatelessWidget {
  const _Current();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const ShapeDecoration(color: SheetPalette.onSheet, shape: StadiumBorder()),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: 5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(AppIcons.check, size: 16, color: Colors.white),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              context.l10n.targetCurrent,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(color: Colors.white),
            ),
          ),
        ],
      ),
    ),
  );
}

/// A university as a cover: its code in bubbles, its name (once the guide is on the phone) and how many papers.
class _UniversityCover extends StatelessWidget {
  const _UniversityCover({
    required this.code,
    required this.name,
    required this.color,
    required this.papers,
    required this.current,
    required this.onTap,
  });

  final String code;
  final String? name;
  final Color color;
  final int papers;
  final bool current;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      button: true,
      selected: current,
      child: SheetHero(
        key: ValueKey('target-$code'),
        color: color,
        borderRadius: BorderRadius.circular(32),
        padding: EdgeInsets.zero,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                BubbleField(writeBubbles(code, width: 24), margin: 1, marks: true),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                  child: Builder(
                    builder: (context) => Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: AppSpacing.md,
                      runSpacing: AppSpacing.xs,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(name ?? code, style: Theme.of(context).textTheme.headlineSmall),
                            Text(
                              context.l10n.targetPaperCount(papers),
                              style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
                            ),
                          ],
                        ),
                        if (current) const _Current(),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// A unit as a row with its letter in a large bubble, filled when it is the student's own.
class _UnitRow extends StatelessWidget {
  const _UnitRow({required this.code, required this.line, required this.current, required this.onTap});

  final String code;
  final String line;
  final bool current;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final brand = BrandColors.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: brand.border)),
      ),
      child: MergeSemantics(
        child: Semantics(
          button: true,
          selected: current,
          child: InkWell(
            key: ValueKey('target-unit-$code'),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
              child: Row(
                children: [
                  OptionBubble(
                    label: code,
                    filled: current,
                    size: 64,
                    fontSize: switch (code.length) {
                      1 => 27,
                      2 => 22,
                      _ => 19,
                    },
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l10n.targetUnit(code), style: text.titleLarge),
                        Text(line, style: text.bodyMedium?.copyWith(color: brand.muted)),
                        if (current) Text(l10n.targetCurrent, style: text.labelMedium),
                      ],
                    ),
                  ),
                  Icon(AppIcons.chevronRight, color: brand.muted),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Bangla or English version, each in its subject's colour and picture.
class _VersionTile extends StatelessWidget {
  const _VersionTile({
    required this.look,
    required this.title,
    required this.line,
    required this.current,
    required this.onTap,
  });

  final SubjectLook look;
  final String title;
  final String line;
  final bool current;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = look.colors(context);
    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: current,
        child: Material(
          color: colors.soft,
          borderRadius: BorderRadius.circular(32),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  BubbleField(
                    placeBubbles(look.picture, 14, 16),
                    on: colors.fill,
                    second: BrandColors.of(context).ink,
                    ring: colors.fill.withValues(alpha: 0.26),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(title, style: text.headlineSmall),
                  Text(line, style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w500)),
                  if (current) ...[const SizedBox(height: AppSpacing.sm), const _Current()],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// How far along the picker is (university, unit, version), as three small bubbles.
class _Steps extends StatelessWidget {
  const _Steps(this.step);

  final int step;

  @override
  Widget build(BuildContext context) {
    final sheet = SheetColors.read(context);
    return Semantics(
      label: context.l10n.targetStep(step),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 7,
        children: [
          for (var i = 1; i <= 3; i++)
            Container(
              width: 13,
              height: 13,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i <= step ? sheet.pen : null,
                border: i <= step ? null : Border.all(color: sheet.control, width: 1.7),
              ),
            ),
        ],
      ),
    );
  }
}
