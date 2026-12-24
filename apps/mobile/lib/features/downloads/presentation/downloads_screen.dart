import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/db/app_database.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/pill_button.dart';
import '../data/downloads_data.dart';
import '../domain/storage_size.dart';

/// Downloads (FR-3.5, F063): every paper stored on this phone with the storage it takes, and Delete for each. Opened
/// from Settings → Storage. A deleted paper downloads again when it is opened online; exams keep their own copy of the
/// paper they ran (D-030), so results and reviews stay.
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

class _List extends StatelessWidget {
  const _List(this.downloads);

  final List<StoredDownload> downloads;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final total = downloads.fold<int>(0, (sum, d) => sum + d.bytes);
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.xl),
      children: [
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ExcludeSemantics(child: Icon(Icons.sd_storage_outlined, color: theme.colorScheme.primary)),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Text(
                      l10n.downloadsSummary(downloads.length, sizeText(context, total)),
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(l10n.downloadsNote, style: theme.textTheme.bodyMedium),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        if (downloads.isEmpty)
          Notice(message: l10n.downloadsEmpty)
        else
          for (final d in downloads)
            Padding(
              key: ValueKey(('download', d.noteCode)),
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: _Download(d),
            ),
      ],
    );
  }
}

class _Download extends ConsumerStatefulWidget {
  const _Download(this.download);

  final StoredDownload download;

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
          ExcludeSemantics(child: Icon(Icons.description_outlined, color: theme.colorScheme.primary)),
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
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    sizeText(context, d.bytes),
                    style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.primary),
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
