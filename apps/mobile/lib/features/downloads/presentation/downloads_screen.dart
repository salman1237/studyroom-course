import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/icons.dart';
import '../../../app/theme/sheet.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/course_api.dart';
import '../../../core/auth/session.dart';
import '../../../core/bubbles/bubble_field.dart';
import '../../../core/bubbles/bubble_glyphs.dart';
import '../../../core/db/app_database.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/subjects/subject_look.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/ask_sheet.dart';
import '../../../core/widgets/bubble_message.dart';
import '../../../core/widgets/page_top.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/status_chip.dart';
import '../../papers/data/catalog.dart';
import '../../papers/data/papers_repository.dart';
import '../../papers/domain/paper_rows.dart';
import '../../papers/presentation/paper_cover.dart';
import '../../papers/presentation/paper_text.dart';
import '../../papers/presentation/papers_screen.dart' show PapersList, papersListProvider;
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
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            PageTop(
              title: l10n.downloadsTitle,
              onBack: () => context.canPop() ? context.pop() : context.go(Routes.profile),
            ),
            Expanded(
              child: switch (ref.watch(downloadsProvider)) {
                AsyncData(:final value) => _List(value),
                AsyncError() => _Problem(onRetry: () => ref.invalidate(downloadsProvider)),
                _ => Center(
                  child: Semantics(label: l10n.downloadsLoading, child: const CircularProgressIndicator()),
                ),
              },
            ),
          ],
        ),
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
    final text = Theme.of(context).textTheme;
    final brand = BrandColors.of(context);
    return ListView(
      padding: EdgeInsets.fromLTRB(20, AppSpacing.xs, 20, MediaQuery.paddingOf(context).bottom + AppSpacing.xl),
      children: [
        AppCard(
          key: const Key('downloads-storage'),
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(
                  l10n.downloadsSummary(downloads.length, sizeText(context, total)),
                  style: text.headlineSmall,
                ),
              ),
              Text(l10n.downloadsNote, style: text.bodyMedium?.copyWith(color: brand.muted)),
              if (targetCodes != null && total > 0) ...[
                const SizedBox(height: AppSpacing.md),
                _StorageSplit(
                  target: downloads.where((d) => targetCodes.contains(d.noteCode)).fold(0, (s, d) => s + d.bytes),
                  total: total,
                ),
              ],
            ],
          ),
        ),
        _Heading(l10n.downloadsOnPhone),
        if (downloads.isEmpty)
          Text(l10n.downloadsEmpty, style: text.bodyLarge?.copyWith(color: brand.muted))
        else
          for (final (i, d) in downloads.indexed) ...[
            if (i > 0) const Divider(height: 1),
            _Download(
              d,
              key: ValueKey(('download', d.noteCode)),
              cover: _cover(target, d.noteCode, i),
              ranked: d.answersWithheld || rankedCodes.contains(d.noteCode),
            ),
          ],
        if (missing.isNotEmpty) ...[
          _Heading(l10n.downloadsMissing),
          for (final (i, set) in missing.indexed) ...[
            if (i > 0) const Divider(height: 1),
            _Missing(set, key: ValueKey(('missing', set.noteCode)), cover: _cover(target, set.noteCode, i)),
          ],
        ],
      ],
    );
  }

  /// The paper's cover colour as on Past papers, or by its place here when the target doesn't list it.
  static Color _cover(PapersList? target, String noteCode, int index) {
    final at = target?.rows.indexWhere((row) => row.set.noteCode == noteCode) ?? -1;
    return SheetPalette.cover(at < 0 ? index : at);
  }
}

/// A paper's cover, small: its year in bubbles on its colour. Decoration: the paper's name stands beside it.
class _MiniCover extends StatelessWidget {
  const _MiniCover(this.year, this.color, {this.faded = false});

  final String year;
  final Color color;
  final bool faded;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Opacity(
      opacity: faded ? 0.55 : 1,
      child: Container(
        width: 56,
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(17)),
        child: BubbleField(
          writeBubbles(coverYear(year, Localizations.localeOf(context).languageCode), width: 19),
          on: SheetPalette.onSheet,
          rings: false,
        ),
      ),
    ),
  );
}

/// A section's heading, read alone as a heading.
class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 28, bottom: AppSpacing.xs),
      child: Semantics(container: true, header: true, child: Text(text, style: Theme.of(context).textTheme.titleLarge)),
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
      if (other > 0)
        (other, SubjectLook.chemistry.colors(context).fill, l10n.downloadsShareOther(sizeText(context, other))),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: SizedBox(
            key: const Key('downloads-bar'),
            height: 18,
            child: CustomPaint(painter: _SplitPainter([for (final (bytes, color, _) in parts) (bytes / total, color)])),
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

/// The parts as a row of bubbles in their colours, each at least one bubble.
class _SplitPainter extends CustomPainter {
  const _SplitPainter(this.parts);

  /// Share of the whole (0..1) and colour, in order; together 1.
  final List<(double, Color)> parts;

  @override
  void paint(Canvas canvas, Size size) {
    final count = (size.width / (size.height + 4)).floor().clamp(1, 100);
    final step = count == 1 ? 0.0 : (size.width - size.height) / (count - 1);
    // The second part starts where the first one's share ends, but never at the very start or past the end.
    final first = parts.length < 2 ? count : (parts.first.$1 * count).round().clamp(1, count - 1);
    for (var i = 0; i < count; i++) {
      canvas.drawCircle(
        Offset(size.height / 2 + i * step, size.height / 2),
        size.height / 2,
        Paint()..color = (i < first ? parts.first : parts.last).$2,
      );
    }
  }

  @override
  bool shouldRepaint(_SplitPainter old) => true;
}

/// One of the target's papers not on this phone: Download fetches it as opening it online would (stored for
/// offline use), then it moves to the list above. One at a time per row; the outcome in a snack bar.
class _Missing extends ConsumerStatefulWidget {
  const _Missing(this.set, {required this.cover, super.key});

  final SetSummary set;
  final Color cover;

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
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
      child: Row(
        children: [
          _MiniCover(widget.set.academicYear, widget.cover, faded: true),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: theme.textTheme.titleMedium),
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
                    icon: const Icon(AppIcons.download),
                  ),
          ),
        ],
      ),
    );
  }
}

class _Download extends ConsumerStatefulWidget {
  const _Download(this.download, {required this.cover, required this.ranked, super.key});

  final StoredDownload download;
  final Color cover;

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

  Future<bool> _confirm(String name) {
    final l10n = context.l10n;
    return askBefore(
      context,
      title: l10n.downloadsDeleteTitle,
      body: l10n.downloadsDeleteBody(name),
      yes: l10n.downloadsDeleteConfirm,
      no: l10n.downloadsKeep,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final d = widget.download;
    final name = downloadName(context, d);
    final details = downloadDetails(context, d);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
      child: Row(
        children: [
          _MiniCover(d.yearEn ?? d.yearBn ?? '', widget.cover, faded: !d.readable),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: theme.textTheme.titleMedium),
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
                        StatusChip(label: l10n.downloadsDamaged, icon: AppIcons.error, tone: ChipTone.warning)
                      else if (widget.ranked)
                        StatusChip(label: l10n.downloadsRankedOnline, icon: AppIcons.wifi)
                      else
                        StatusChip(label: l10n.downloadsReady, icon: AppIcons.downloaded, tone: ChipTone.brand),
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
            icon: const Icon(AppIcons.delete),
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
        child: BubbleMessage(
          picture: BubblePictures.cross,
          announce: true,
          title: l10n.downloadsError,
          action: PillButton(label: l10n.tryAgain, expand: false, onPressed: onRetry),
        ),
      ),
    );
  }
}
