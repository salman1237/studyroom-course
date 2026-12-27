import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/api/course_api.dart';
import '../../../core/auth/session.dart';
import '../../../core/db/app_database.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/rise.dart';
import '../../../core/widgets/status_chip.dart';
import '../../papers/data/catalog.dart';
import '../../papers/data/papers_repository.dart';
import '../../papers/domain/paper_rows.dart';
import '../../papers/presentation/paper_text.dart';
import '../../papers/presentation/papers_screen.dart' show papersListProvider;
import '../data/downloads_data.dart';
import '../domain/storage_size.dart';

/// Downloads (FR-3.5, F063; Redesign 2.0, F099): every paper stored on this phone with the storage it takes, Ready
/// offline, and Delete for each; how that storage splits between the target and other courses; the target's papers
/// not on this phone, each with Download. Opened from Profile. A deleted paper downloads again when it is opened
/// online; exams keep their own copy of the paper they ran (D-030), so results and reviews stay.
class DownloadsScreen extends ConsumerWidget {
  const DownloadsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppTopBar(title: l10n.downloadsTitle),
      body: SafeArea(
        child: switch (ref.watch(downloadsProvider)) {
          AsyncData(:final value) => _List(value),
          AsyncError() => _Problem(onRetry: () => ref.invalidate(downloadsProvider)),
          _ => Center(
            child: Semantics(label: l10n.downloadsLoading, child: const CircularProgressIndicator()),
          ),
        },
      ),
    );
  }
}

/// "124 KB" (Bangla digits and unit in Bangla).
String sizeText(BuildContext context, int bytes) {
  final l10n = context.l10n;
  final (:amount, :unit) = storageSize(bytes);
  final local = localDigits(amount, Localizations.localeOf(context).languageCode);
  return switch (unit) {
    StorageUnit.kb => l10n.downloadsSizeKb(local),
    StorageUnit.mb => l10n.downloadsSizeMb(local),
  };
}

/// "2025–26 admission test (Set 2)", or "Paper DU_A_2025-26" for a stored copy whose details can't be read.
String downloadName(BuildContext context, StoredDownload d) {
  final l10n = context.l10n;
  final bn = Localizations.localeOf(context).languageCode == 'bn';
  final year = bn ? (d.yearBn ?? d.yearEn) : (d.yearEn ?? d.yearBn);
  if (year == null) return l10n.downloadsUnknownPaper(d.noteCode);
  final name = l10n.homePaperName(year);
  final set = d.setLabel;
  return set == null ? name : l10n.homePaperWithSet(name, set);
}

/// "DU · Science Unit (Unit A / Ka) · English version": the parts the stored copy has.
String downloadDetails(BuildContext context, StoredDownload d) {
  final l10n = context.l10n;
  final bn = Localizations.localeOf(context).languageCode == 'bn';
  final unit = bn ? (d.unitBn ?? d.unitEn) : (d.unitEn ?? d.unitBn);
  return [
    ?d.university,
    ?unit,
    switch (d.language) {
      'bn' => l10n.targetVersionBn,
      'en' => l10n.targetVersionEn,
      _ => null,
    },
  ].nonNulls.join(' · ');
}

/// The storage card, the papers on this phone, then the target's papers not downloaded yet (signed in: the demo's
/// papers are in the app). The target's list is read as Past papers reads it; until it is read, or when it can't
/// be, the card shows no split and the second list is left out.
class _List extends ConsumerWidget {
  const _List(this.downloads);

  final List<StoredDownload> downloads;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final target = ref.watch(papersListProvider).value;
    final total = downloads.fold<int>(0, (sum, d) => sum + d.bytes);
    final storedCodes = {for (final d in downloads) d.noteCode};
    final targetCodes = target == null ? null : {for (final row in target.rows) row.set.noteCode};
    final rankedCodes = {
      for (final row in target?.rows ?? const <PaperRow>[])
        if (row.set.ranked) row.set.noteCode,
    };
    // Signed in only: the demo's papers are in the app, and the demo downloads nothing. A ranked-only paper can't be
    // taken from a stored copy (F050): it is never offered for download.
    final signedIn = ref.watch(sessionProvider).value is SignedIn;
    final missing = [
      if (signedIn)
        for (final row in target?.rows ?? const <PaperRow>[])
          if (!row.set.ranked && row.storedRelease == null && !storedCodes.contains(row.set.noteCode)) row.set,
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.xl),
      children: [
        Rise(
          child: AppCard(
            key: const Key('downloads-storage'),
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ExcludeSemantics(child: Icon(Icons.sd_storage_outlined, color: theme.colorScheme.primary)),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          l10n.downloadsSaved,
                          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  l10n.downloadsSummary(downloads.length, sizeText(context, total)),
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
                if (targetCodes != null && total > 0) ...[
                  const SizedBox(height: AppSpacing.md),
                  _StorageSplit(
                    target: downloads.where((d) => targetCodes.contains(d.noteCode)).fold(0, (s, d) => s + d.bytes),
                    total: total,
                  ),
                ],
                const SizedBox(height: AppSpacing.md),
                Text(l10n.downloadsNote, style: theme.textTheme.bodyMedium),
              ],
            ),
          ),
        ),
        _Heading(l10n.downloadsOnPhone),
        if (downloads.isEmpty)
          Notice(message: l10n.downloadsEmpty)
        else
          for (final d in downloads)
            Padding(
              key: ValueKey(('download', d.noteCode)),
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: _Download(d, ranked: d.answersWithheld || rankedCodes.contains(d.noteCode)),
            ),
        if (missing.isNotEmpty) ...[
          _Heading(l10n.downloadsMissing),
          for (final set in missing)
            Padding(
              key: ValueKey(('missing', set.noteCode)),
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: _Missing(set),
            ),
        ],
      ],
    );
  }
}

/// A section's heading, read alone as a heading.
class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.xs, AppSpacing.xl, AppSpacing.xs, AppSpacing.sm),
      child: Semantics(
        container: true,
        header: true,
        child: Text(
          text,
          style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary, fontWeight: FontWeight.w800),
        ),
      ),
    );
  }
}

/// How the stored papers split between the target's course and other courses: a bar (drawn only, 2 dp apart) and,
/// for each part there is, its colour, name and size in words, so the colour never carries it alone.
class _StorageSplit extends StatelessWidget {
  const _StorageSplit({required this.target, required this.total});

  final int target;
  final int total;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final other = total - target;
    final parts = [
      if (target > 0) (target, scheme.primary, l10n.downloadsShareTarget(sizeText(context, target))),
      if (other > 0) (other, scheme.tertiary, l10n.downloadsShareOther(sizeText(context, other))),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: ClipRRect(
            key: const Key('downloads-bar'),
            borderRadius: BorderRadius.circular(AppRadius.pill),
            child: SizedBox(
              height: 10,
              child: Row(
                children: [
                  for (final (i, (bytes, color, _)) in parts.indexed) ...[
                    if (i > 0) const SizedBox(width: 2),
                    // at least a sliver, so a small part is still seen beside its words
                    Expanded(
                      flex: (bytes * 1000 ~/ total).clamp(20, 1000),
                      child: ColoredBox(color: color),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.lg,
          runSpacing: AppSpacing.xs,
          children: [
            for (final (_, color, words) in parts)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ExcludeSemantics(
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Flexible(child: Text(words, style: Theme.of(context).textTheme.bodySmall)),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

/// One of the target's papers not on this phone: Download fetches it as opening it online would (stored for
/// offline use), then it moves to the list above. One at a time per row; the outcome in a snack bar.
class _Missing extends ConsumerStatefulWidget {
  const _Missing(this.set);

  final SetSummary set;

  @override
  ConsumerState<_Missing> createState() => _MissingState();
}

class _MissingState extends ConsumerState<_Missing> {
  bool _busy = false;

  Future<void> _download(String name) async {
    if (_busy) return;
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    String message;
    try {
      await ref.read(papersRepositoryProvider).bundle(widget.set.noteCode);
      message = l10n.downloadsGot(name);
    } on CourseApiUnauthorized {
      message = l10n.downloadsGetSignIn; // the session has ended: nothing was downloaded
    } on CourseApiNotFound {
      message = l10n.startNotFound; // no longer in the course
    } on Object {
      message = l10n.downloadsGetFailed; // offline, or the server couldn't answer
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final name = paperName(context, widget.set);
    return AppCard(
      padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.md, AppSpacing.xs, AppSpacing.md),
      child: Row(
        children: [
          ExcludeSemantics(
            child: _Square(icon: Icons.cloud_download_outlined, color: brand.muted),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    _busy ? l10n.downloadsGetting : l10n.downloadsNotOnPhone,
                    style: theme.textTheme.bodySmall?.copyWith(color: brand.muted),
                  ),
                ],
              ),
            ),
          ),
          SizedBox.square(
            dimension: AppSizes.minTapTarget,
            child: _busy
                ? Center(
                    child: SizedBox.square(
                      dimension: 24,
                      child: CircularProgressIndicator(strokeWidth: 2.5, semanticsLabel: l10n.downloadsGetting),
                    ),
                  )
                : IconButton(
                    constraints: const BoxConstraints(minWidth: 48, minHeight: 48), // the tap target itself (≥ 48 dp)
                    tooltip: l10n.downloadsGet(name),
                    color: theme.colorScheme.primary,
                    onPressed: () => _download(name),
                    icon: const Icon(Icons.download_rounded),
                  ),
          ),
        ],
      ),
    );
  }
}

/// A row's icon on a tinted square.
class _Square extends StatelessWidget {
  const _Square({required this.icon, required this.color, this.tint});

  final IconData icon;
  final Color color;
  final Color? tint;

  @override
  Widget build(BuildContext context) => Container(
    width: 40,
    height: 40,
    decoration: BoxDecoration(
      color: tint ?? Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(AppRadius.sm),
    ),
    child: Icon(icon, size: 22, color: color),
  );
}

class _Download extends ConsumerStatefulWidget {
  const _Download(this.download, {required this.ranked});

  final StoredDownload download;

  /// A ranked-only paper (its copy has no answers, or the target lists it so): it never starts from this copy.
  final bool ranked;

  @override
  ConsumerState<_Download> createState() => _DownloadState();
}

class _DownloadState extends ConsumerState<_Download> {
  bool _busy = false;

  Future<void> _delete(String name) async {
    if (_busy || !await _confirm(name) || !mounted) return;
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    String message;
    try {
      await ref.read(deleteDownloadProvider)(widget.download.noteCode);
      message = l10n.downloadsDeleted(name);
    } on Object {
      message = l10n.downloadsDeleteFailed;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<bool> _confirm(String name) async {
    final l10n = context.l10n;
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(l10n.downloadsDeleteTitle),
        content: Text(l10n.downloadsDeleteBody(name)),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(l10n.cancel)),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: Text(l10n.downloadsDeleteConfirm)),
        ],
      ),
    );
    return yes ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final d = widget.download;
    final name = downloadName(context, d);
    final details = downloadDetails(context, d);
    return AppCard(
      padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.md, AppSpacing.xs, AppSpacing.md),
      child: Row(
        children: [
          ExcludeSemantics(
            child: d.readable && !widget.ranked
                ? _Square(
                    icon: Icons.offline_pin_rounded,
                    color: theme.colorScheme.primary,
                    tint: theme.colorScheme.primaryContainer,
                  )
                : _Square(icon: Icons.description_outlined, color: BrandColors.of(context).muted),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                  if (details.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Text(details, style: theme.textTheme.bodySmall),
                  ],
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      // "Ready offline" only for a copy that opens offline; a damaged or ranked one says what it is
                      if (!d.readable)
                        StatusChip(
                          label: l10n.downloadsDamaged,
                          icon: Icons.error_outline_rounded,
                          tone: ChipTone.warning,
                        )
                      else if (widget.ranked)
                        StatusChip(label: l10n.downloadsRankedOnline, icon: Icons.wifi_rounded)
                      else
                        StatusChip(label: l10n.downloadsReady, icon: Icons.offline_pin_rounded, tone: ChipTone.brand),
                      Text(
                        sizeText(context, d.bytes),
                        style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.primary),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48), // the tap target itself (Rule C: ≥ 48 dp)
            tooltip: l10n.downloadsDelete(name),
            onPressed: _busy ? null : () => _delete(name),
            icon: const Icon(Icons.delete_outline_rounded),
          ),
        ],
      ),
    );
  }
}

class _Problem extends StatelessWidget {
  const _Problem({required this.onRetry});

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
            Notice(message: l10n.downloadsError, isError: true),
            const SizedBox(height: AppSpacing.lg),
            PillButton(icon: Icons.refresh_rounded, label: l10n.tryAgain, onPressed: onRetry),
          ],
        ),
      ),
    );
  }
}
