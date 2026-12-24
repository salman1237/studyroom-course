import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/filter_pill.dart';
import '../../../core/widgets/gradient_hero.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/rise.dart';
import '../../exam/data/exam_screens_data.dart';
import '../data/drill_controller.dart';
import '../data/practice_data.dart';
import '../domain/drill.dart';

/// Practice (FR-6.1): a subject drill from the target's downloaded papers, the never-answered questions first, with
/// the answer and the explanation after each one. [subject] preselects a subject (e.g. from Progress, FR-7.3).
class PracticeScreen extends ConsumerWidget {
  const PracticeScreen({this.subject, super.key});

  final String? subject;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final setup = ref.watch(practiceSetupProvider);
    return Scaffold(
      appBar: AppTopBar(title: l10n.practiceTitle),
      body: SafeArea(
        child: switch (setup) {
          AsyncData(:final value) => _Setup(setup: value, subject: subject),
          AsyncError() => _Failed(onRetry: () => ref.invalidate(practiceSetupProvider)),
          _ => Center(
            child: Semantics(label: l10n.practiceLoading, child: const CircularProgressIndicator()),
          ),
        },
      ),
    );
  }
}

class _Setup extends ConsumerStatefulWidget {
  const _Setup({required this.setup, required this.subject});

  final PracticeSetup setup;
  final String? subject;

  @override
  ConsumerState<_Setup> createState() => _SetupState();
}

class _SetupState extends ConsumerState<_Setup> {
  late String? _subject = _initial();
  int _count = drillCounts.first;
  bool _starting = false;
  bool _failed = false;

  String? _initial() {
    final subjects = widget.setup.subjects;
    if (subjects.containsKey(widget.subject)) return widget.subject;
    return subjects.keys.firstOrNull;
  }

  @override
  void didUpdateWidget(_Setup old) {
    super.didUpdateWidget(old);
    if (old.subject != widget.subject || !widget.setup.subjects.containsKey(_subject)) _subject = _initial();
  }

  Future<void> _start() async {
    final subject = _subject;
    if (subject == null || _starting) return;
    setState(() {
      _starting = true;
      _failed = false;
    });
    try {
      await ref
          .read(drillControllerProvider.notifier)
          .start(
            courseId: widget.setup.courseId,
            subject: subject,
            count: _count,
            papers: widget.setup.papers,
            texts: widget.setup.texts,
          );
      if (mounted) await context.push(Routes.drill);
    } on Object {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final names = ref.watch(subjectNamesProvider).value;
    final subjects = widget.setup.subjects;
    final available = subjects[_subject] ?? 0;
    TextStyle? heading() => theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700);
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        Rise(
          child: GradientHero(
            // Built inside the hero, so the words take its white text theme.
            child: Builder(
              builder: (context) {
                final onHero = Theme.of(context).textTheme;
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(
                              l10n.practiceDrillHeading,
                              style: onHero.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Text(l10n.practiceDrillIntro, style: onHero.bodyMedium),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    ExcludeSemantics(child: Icon(Icons.bolt_rounded, size: MediaQuery.textScalerOf(context).scale(36))),
                  ],
                );
              },
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        if (subjects.isEmpty) ...[
          Notice(message: l10n.practiceNoPapers),
          const SizedBox(height: AppSpacing.md),
          PillButton(
            label: l10n.practiceGoToPapers,
            icon: Icons.description_outlined,
            tone: PillTone.secondary,
            onPressed: () => context.go(Routes.papers),
          ),
        ] else ...[
          Rise(
            delay: Rise.stagger,
            child: AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(header: true, child: Text(l10n.practiceSubjectLabel, style: heading())),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.xs,
                    children: [
                      for (final MapEntry(key: s, value: n) in subjects.entries)
                        FilterPill(
                          label: l10n.practiceSubjectChip(subjectName(names, s, language), localDigits('$n', language)),
                          selected: _subject == s,
                          onSelected: () => setState(() => _subject = s),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Semantics(header: true, child: Text(l10n.practiceCountLabel, style: heading())),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.xs,
                    children: [
                      for (final n in drillCounts)
                        FilterPill(
                          label: l10n.practiceCountChip(localDigits('$n', language)),
                          selected: _count == n,
                          onSelected: () => setState(() => _count = n),
                        ),
                    ],
                  ),
                  if (available < _count) ...[
                    const SizedBox(height: AppSpacing.md),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ExcludeSemantics(
                          child: Icon(
                            Icons.info_outline,
                            color: brand.muted,
                            size: MediaQuery.textScalerOf(context).scale(18),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Expanded(
                          child: Text(
                            l10n.practiceOnlyAvailable(available),
                            style: theme.textTheme.bodyMedium?.copyWith(color: brand.muted),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          PillButton(label: l10n.practiceStart, icon: Icons.play_arrow_rounded, loading: _starting, onPressed: _start),
          if (_failed) ...[
            const SizedBox(height: AppSpacing.md),
            Notice(message: l10n.practiceStartFailed, isError: true),
          ],
        ],
      ],
    );
  }
}

class _Failed extends StatelessWidget {
  const _Failed({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.practiceLoadFailed, textAlign: TextAlign.center),
            const SizedBox(height: AppSpacing.md),
            PillButton(label: l10n.tryAgain, onPressed: onRetry),
          ],
        ),
      ),
    );
  }
}
