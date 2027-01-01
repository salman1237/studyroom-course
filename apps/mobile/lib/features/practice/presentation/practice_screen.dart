import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../bank/presentation/bank_target_screens.dart';
import '../../onboarding/data/target_controller.dart';
import '../../../app/routes.dart';
import '../../../app/theme/sheet.dart';
import '../../../app/theme/tokens.dart';
import '../../../app/theme/icons.dart';
import '../../../core/auth/session.dart';
import '../../../core/widgets/nav_row.dart';
import '../../../core/bubbles/bubble_field.dart';
import '../../../core/bubbles/bubble_glyphs.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/subjects/subject_look.dart';
import '../../../core/subjects/subject_tile.dart';
import '../../../core/widgets/ask_sheet.dart';
import '../../../core/widgets/bubble_message.dart';
import '../../../core/widgets/count_choice.dart';
import '../../../core/widgets/filter_pill.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/sheet_hero.dart';
import '../../../core/widgets/tab_title.dart';
import '../../course_home/domain/home.dart' show SubjectTally;
import '../../exam/data/exam_screens_data.dart';
import '../../flashcards/data/flashcard_controller.dart';
import '../../mistakes/data/mistakes_data.dart';
import '../../mistakes/domain/mistakes.dart';
import '../../progress/data/progress_data.dart';
import '../../progress/domain/progress.dart' show weakSubjects;
import '../data/drill_controller.dart';
import '../data/practice_data.dart';
import '../domain/drill.dart';

/// Questions in a quick quiz (F096).
const quickQuizCount = 10;

/// Practice (FR-6.1, F096; Redesign 3.0, F109): a quick quiz across every subject, "Fix mistakes", flash cards, and the
/// subjects as tiles, the weakest first; a subject opens a sheet with the number of questions. All from the target's
/// downloaded papers, the never-answered questions first, with the answer and the explanation after each one.
/// [subject] opens that subject's sheet (e.g. from Progress, FR-7.3).
class PracticeScreen extends ConsumerWidget {
  const PracticeScreen({this.subject, super.key});

  final String? subject;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(bankTargetProvider) case final code?) return BankPractice(code); // F114
    final l10n = context.l10n;
    final setup = ref.watch(practiceSetupProvider);
    return Scaffold(
      body: switch (setup) {
        AsyncData(:final value) => SafeArea(
          bottom: false,
          child: _Setup(setup: value, subject: subject),
        ),
        AsyncError() => TabFrame(
          title: l10n.practiceTitle,
          child: _Failed(onRetry: () => ref.invalidate(practiceSetupProvider)),
        ),
        _ => TabFrame(
          title: l10n.practiceTitle,
          child: Center(
            child: Semantics(label: l10n.practiceLoading, child: const CircularProgressIndicator()),
          ),
        ),
      },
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

/// One drill starts at a time from Practice: a quick tap on two starts must not open two. Refused while a start is in
/// flight, and while a drill or a deck is open: the screen pushed for it takes a moment to cover Practice, and taps
/// still reach Practice meanwhile. The flag is held only while a start is in flight, and both controllers drop an open
/// drill or deck on any session change, so a drill route removed without a pop (a sign-out redirect) can never leave
/// the buttons stuck.
final _drillStartingProvider = NotifierProvider<_DrillStarting, bool>(_DrillStarting.new);

class _DrillStarting extends Notifier<bool> {
  @override
  bool build() => false;

  /// Takes the guard; false when a start is already running or a drill or deck is open.
  bool take() {
    final drill = ref.read(drillControllerProvider);
    final deck = ref.read(flashcardControllerProvider);
    if (state || (drill != null && !drill.finished) || (deck != null && !deck.done)) return false;
    state = true;
    return true;
  }

  void release() => state = false;
}

/// What is starting (one at a time).
enum _Start { quick, drill, flash, mistakes }

class _SetupState extends ConsumerState<_Setup> {
  int _count = drillCounts.first;

  /// The start in flight.
  _Start? _busy;

  /// A sheet is open: nothing else starts meanwhile (a quick second tap would start a drill under it).
  bool _picking = false;
  bool _failed = false;
  bool _mistakesEmpty = false;

  @override
  void initState() {
    super.initState();
    _openAsked();
  }

  @override
  void didUpdateWidget(_Setup old) {
    super.didUpdateWidget(old);
    if (old.subject != widget.subject) _openAsked();
  }

  /// Opens the sheet of the subject the route names, and takes it off the route, so naming it again opens it again.
  void _openAsked() {
    final subject = widget.subject;
    if (subject == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.go(Routes.practice);
      if (widget.setup.subjects.containsKey(subject)) unawaited(_pickSubject(subject));
    });
  }

  /// A bottom sheet's answer; null when it was closed, or when something else is starting.
  Future<T?> _ask<T>(WidgetBuilder builder) async {
    if (_busy != null || _picking) return null;
    _picking = true;
    try {
      return await showModalBottomSheet<T>(
        context: context,
        isScrollControlled: true,
        useRootNavigator: true, // over the tabs
        builder: builder,
      );
    } finally {
      _picking = false;
    }
  }

  Future<void> _pickSubject(String subject) async {
    final count = await _ask<int>(
      (context) => _DrillPicker(subject: subject, available: widget.setup.subjects[subject] ?? 0, count: _count),
    );
    if (count == null || !mounted) return;
    setState(() => _count = count);
    await _drill(_Start.drill, subject: subject, count: count);
  }

  /// Opens a drill or a deck with [open], then its screen at [route]; one at a time ([_drillStartingProvider]).
  Future<void> _run(_Start which, Future<void> Function() open, String route) async {
    if (_busy != null || _picking) return;
    final guard = ref.read(_drillStartingProvider.notifier);
    if (!guard.take()) return;
    setState(() {
      _busy = which;
      _failed = false;
      _mistakesEmpty = false;
    });
    try {
      await open();
      guard.release();
      if (mounted) await context.push(route);
    } on DrillEmpty {
      if (!mounted) return;
      if (which == _Start.mistakes) {
        // The count was stale (e.g. a set was removed): say there is nothing to fix and count again.
        ref.invalidate(mistakesToFixProvider);
        setState(() => _mistakesEmpty = true);
      } else {
        setState(() => _failed = true);
      }
    } on Object {
      if (mounted) setState(() => _failed = true);
    } finally {
      guard.release();
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _drill(_Start which, {required String? subject, required int count}) => _run(
    which,
    () => ref
        .read(drillControllerProvider.notifier)
        .start(
          courseId: widget.setup.courseId,
          subject: subject,
          count: count,
          papers: widget.setup.papers,
          texts: widget.setup.texts,
        ),
    Routes.drill,
  );

  Future<void> _mistakes(int waiting) async {
    final start = await _ask<bool>((context) => _MistakesAsk(waiting));
    if (start != true || !mounted) return;
    await _run(
      _Start.mistakes,
      () => ref
          .read(drillControllerProvider.notifier)
          .startMistakes(courseId: widget.setup.courseId, papers: widget.setup.papers, texts: widget.setup.texts),
      Routes.drill,
    );
  }

  /// Flash cards (FR-6.3, F054): the subject and the number of cards are chosen in a sheet first.
  Future<void> _flash() async {
    final choice = await _ask<({String subject, int count})>(
      (context) => _FlashPicker(subjects: widget.setup.subjects, count: _count),
    );
    if (choice == null || !mounted) return;
    await _run(
      _Start.flash,
      () => ref
          .read(flashcardControllerProvider.notifier)
          .start(
            courseId: widget.setup.courseId,
            subject: choice.subject,
            count: choice.count,
            papers: widget.setup.papers,
          ),
      Routes.flashcards,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final sheet = SheetColors.read(context);
    final language = Localizations.localeOf(context).languageCode;
    final names = ref.watch(subjectNamesProvider).value;
    final subjects = widget.setup.subjects;
    final title = TabTitle(l10n.practiceTitle);
    if (subjects.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, AppSpacing.sm, 20, AppSpacing.xl),
        children: [
          title,
          BubbleMessage(
            picture: BubblePictures.bolt,
            title: l10n.practiceNoPapers,
            action: PillButton(
              label: l10n.practiceGoToPapers,
              expand: false,
              onPressed: () => context.go(Routes.papers),
            ),
          ),
          const _BankRow(),
        ],
      );
    }
    // Unknown (loading, or the store can't be read) shows no count and can't be started, never a wrong "nothing to
    // fix".
    final mistakes = ref.watch(mistakesToFixProvider).value;
    // The subjects this phone can drill: the weakest with enough answers first (FR-7.3's rule), then as in the papers.
    final tallies = ref.watch(progressProvider).value?.progress.activity.subjects ?? const <SubjectTally>[];
    final weak = [
      for (final s in weakSubjects(tallies))
        if (subjects.containsKey(s.subject)) s.subject,
    ];
    final ordered = [
      ...weak,
      for (final s in subjects.keys)
        if (!weak.contains(s)) s,
    ];
    final percents = {for (final s in tallies) s.subject: ?s.wholePercent?.format(0)};
    final bangla = SubjectLook.bangla.colors(context);
    final maths = SubjectLook.maths.colors(context);
    final ink = BrandColors.of(context).ink;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, AppSpacing.sm, 20, AppSpacing.xl),
      children: [
        title,
        const SizedBox(height: AppSpacing.md),
        _WideTile(
          key: const ValueKey('hub-quick'),
          title: l10n.practiceQuickTitle,
          // At most what this phone can drill (a quick quiz never has more).
          line: l10n.practiceQuickSubtitle(
            localDigits('${math.min(quickQuizCount, subjects.values.fold(0, (a, b) => a + b))}', language),
          ),
          loading: _busy == _Start.quick,
          onTap: () => _drill(_Start.quick, subject: null, count: quickQuizCount),
        ),
        const SizedBox(height: AppSpacing.md),
        _Pairs([
          _TallTile(
            key: const ValueKey('hub-mistakes'),
            ground: bangla.soft,
            picture: BubblePictures.cross,
            on: bangla.fill,
            second: ink,
            title: l10n.mistakesTitle,
            line: switch (mistakes) {
              null => null,
              0 => l10n.mistakesNone,
              final n => l10n.mistakesCount(n),
            },
            loading: _busy == _Start.mistakes,
            onTap: switch (mistakes) {
              final n? when n > 0 => () => _mistakes(n),
              _ => null,
            },
          ),
          _TallTile(
            key: const ValueKey('hub-flash'),
            ground: maths.soft,
            picture: BubblePictures.cards,
            on: maths.fill,
            second: maths.fill,
            title: l10n.flashStart,
            line: l10n.practiceFlashSubtitle,
            loading: _busy == _Start.flash,
            onTap: _flash,
          ),
        ]),
        const _BankRow(),
        if (_mistakesEmpty && mistakes != 0) ...[
          const SizedBox(height: AppSpacing.md),
          Notice(message: l10n.mistakesNone),
        ],
        if (_failed) ...[
          const SizedBox(height: AppSpacing.md),
          Notice(message: l10n.practiceStartFailed, isError: true),
        ],
        const SizedBox(height: 28),
        Semantics(header: true, child: Text(l10n.practiceDrillHeading, style: text.titleLarge)),
        if (weak.isNotEmpty)
          Text(l10n.practiceWeakFirst, style: text.bodyMedium?.copyWith(color: BrandColors.of(context).muted)),
        const SizedBox(height: AppSpacing.md),
        _Pairs([
          for (final s in ordered)
            SubjectTile(
              key: ValueKey('practice-subject-$s'),
              subject: s,
              name: subjectName(names, s, language),
              line: switch (percents[s]) {
                final percent? => l10n.homeSubjectRight(localDigits(percent, language)),
                null => l10n.practiceSubjectCount(subjects[s]!),
              },
              onTap: () => _pickSubject(s),
            ),
        ], most: 4),
        if (_busy == _Start.drill)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.lg),
            child: Center(child: CircularProgressIndicator(color: sheet.pen)),
          ),
      ],
    );
  }
}

/// The way to the question bank (F112), for a signed-in student: the demo has no account to read it with.
class _BankRow extends ConsumerWidget {
  const _BankRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(sessionProvider).value is! SignedIn) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: NavRow(
        key: const ValueKey('hub-bank'),
        icon: AppIcons.book,
        title: context.l10n.bankTitle,
        subtitle: context.l10n.bankTile,
        onTap: () => context.push(Routes.bank),
      ),
    );
  }
}

/// Tiles two side by side on a phone, up to [most] on a wider screen, each row as tall as its tallest; one under
/// another with large text.
class _Pairs extends StatelessWidget {
  const _Pairs(this.tiles, {this.most = 2});

  final List<Widget> tiles;
  final int most;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const gap = AppSpacing.md;
      final large = MediaQuery.textScalerOf(context).scale(1) > 1.35;
      final columns = large ? 1 : (constraints.maxWidth / 190).floor().clamp(2, most);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < tiles.length; i += columns) ...[
            if (i > 0) const SizedBox(height: gap),
            if (columns == 1)
              tiles[i]
            else
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: gap,
                  children: [
                    for (var c = i; c < i + columns; c++)
                      Expanded(child: c < tiles.length ? tiles[c] : const SizedBox.shrink()),
                  ],
                ),
              ),
          ],
        ],
      );
    },
  );
}

/// The quick quiz across the page, on the student's sheet.
class _WideTile extends StatelessWidget {
  const _WideTile({required this.title, required this.line, required this.loading, required this.onTap, super.key});

  final String title;
  final String line;
  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    label: '$title, $line',
    onTap: loading ? null : onTap,
    excludeSemantics: true,
    child: SheetHero(
      padding: EdgeInsets.zero,
      borderRadius: BorderRadius.circular(28),
      child: Builder(
        builder: (context) {
          final text = Theme.of(context).textTheme;
          return InkWell(
            onTap: loading ? null : onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 18, 16),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: text.headlineSmall),
                        Text(line, style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w500)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  SizedBox(
                    width: 104,
                    child: loading
                        ? Center(child: CircularProgressIndicator(color: SheetColors.read(context).onHero))
                        : BubbleField(placeBubbles(BubblePictures.bolt, 13, 13)),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ),
  );
}

/// One way to practise on its own soft colour: a picture in bubbles, its name and a line. Not tappable without [onTap]
/// (nothing to fix, or not known yet); its words say why.
class _TallTile extends StatelessWidget {
  const _TallTile({
    required this.ground,
    required this.picture,
    required this.on,
    required this.second,
    required this.title,
    required this.line,
    required this.loading,
    required this.onTap,
    super.key,
  });

  final Color ground;
  final List<String> picture;
  final Color on;
  final Color second;
  final String title;
  final String? line;
  final bool loading;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Semantics(
      container: true,
      button: true,
      enabled: onTap != null,
      label: [title, ?line].join(', '),
      onTap: loading ? null : onTap,
      excludeSemantics: true,
      child: Material(
        color: ground,
        borderRadius: BorderRadius.circular(28),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: loading ? null : onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox.square(
                  dimension: 84,
                  child: loading
                      ? Center(child: CircularProgressIndicator(color: on))
                      : BubbleField(
                          placeBubbles(picture, 12, 12),
                          on: on,
                          second: second,
                          ring: on.withValues(alpha: 0.26),
                        ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(title, style: text.titleLarge),
                if (line case final line?) Text(line, style: text.bodyMedium),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A subject's sheet: how much of it was answered right so far, how many questions, and Start. Returns the number.
class _DrillPicker extends ConsumerStatefulWidget {
  const _DrillPicker({required this.subject, required this.available, required this.count});

  final String subject;
  final int available;
  final int count;

  @override
  ConsumerState<_DrillPicker> createState() => _DrillPickerState();
}

class _DrillPickerState extends ConsumerState<_DrillPicker> {
  late int _count = widget.count;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final brand = BrandColors.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final look = SubjectLook.of(widget.subject);
    final colors = look.colors(context);
    final percent = ref
        .watch(progressProvider)
        .value
        ?.progress
        .activity
        .subjects
        .where((s) => s.subject == widget.subject)
        .firstOrNull
        ?.wholePercent
        ?.format(0);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 92,
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(color: colors.soft, borderRadius: BorderRadius.circular(24)),
                  child: BubbleField(
                    placeBubbles(look.picture, 12, 12),
                    on: colors.fill,
                    second: brand.ink,
                    ring: colors.fill.withValues(alpha: 0.26),
                  ),
                ),
                const SizedBox(width: AppSpacing.lg),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          subjectName(ref.watch(subjectNamesProvider).value, widget.subject, language),
                          style: text.headlineMedium,
                        ),
                      ),
                      Text(
                        percent == null
                            ? l10n.practiceSubjectCount(widget.available)
                            : l10n.practiceRightSoFar(localDigits(percent, language)),
                        style: text.bodyLarge?.copyWith(color: brand.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(l10n.practiceCountLabel, style: text.titleLarge),
            const SizedBox(height: AppSpacing.md),
            CountChoice(counts: drillCounts, selected: _count, onSelected: (n) => setState(() => _count = n)),
            const SizedBox(height: AppSpacing.md),
            Text(
              widget.available < _count ? l10n.practiceOnlyAvailable(widget.available) : l10n.practiceDrillIntro,
              style: text.bodyMedium?.copyWith(color: brand.muted),
            ),
            const SizedBox(height: 18),
            PillButton(label: l10n.practiceStart, onPressed: () => Navigator.of(context).pop(_count)),
          ],
        ),
      ),
    );
  }
}

/// "Fix mistakes": how many wait, how it goes, and Start.
class _MistakesAsk extends StatelessWidget {
  const _MistakesAsk(this.waiting);

  final int waiting;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final language = Localizations.localeOf(context).languageCode;
    return AskSheet(
      top: SizedBox(
        width: 236,
        child: BubbleField(
          writeBubbles(localDigits('$waiting', language), width: 20),
          on: SubjectLook.bangla.colors(context).fill,
          ring: SheetColors.read(context).ring,
          semanticLabel: localDigits('$waiting', language),
        ),
      ),
      title: l10n.mistakesWaiting(waiting),
      body: l10n.mistakesHow(mistakesPerSession),
      centred: true,
      buttons: [
        PillButton(
          key: const ValueKey('mistakes-start'),
          label: l10n.mistakesStart,
          onPressed: () => Navigator.of(context).pop(true),
        ),
      ],
    );
  }
}

/// Flash cards' choice (F096): a subject and a number of cards; returns them, or nothing when closed.
class _FlashPicker extends ConsumerStatefulWidget {
  const _FlashPicker({required this.subjects, required this.count});

  final Map<String, int> subjects;
  final int count;

  @override
  ConsumerState<_FlashPicker> createState() => _FlashPickerState();
}

class _FlashPickerState extends ConsumerState<_FlashPicker> {
  late String _subject = widget.subjects.keys.first;
  late int _count = widget.count;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final muted = BrandColors.of(context).muted;
    final language = Localizations.localeOf(context).languageCode;
    final names = ref.watch(subjectNamesProvider).value;
    final available = widget.subjects[_subject] ?? 0;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(header: true, child: Text(l10n.flashSubjectLabel, style: text.headlineMedium)),
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.sm,
              children: [
                for (final s in widget.subjects.keys)
                  FilterPill(
                    label: subjectName(names, s, language),
                    selected: _subject == s,
                    onSelected: () => setState(() => _subject = s),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            Text(l10n.flashCountLabel, style: text.titleLarge),
            const SizedBox(height: AppSpacing.md),
            CountChoice(counts: drillCounts, selected: _count, onSelected: (n) => setState(() => _count = n)),
            const SizedBox(height: AppSpacing.md),
            Text(
              available < _count ? l10n.practiceOnlyAvailable(available) : l10n.flashNotSaved,
              style: text.bodyMedium?.copyWith(color: muted),
            ),
            const SizedBox(height: 18),
            PillButton(
              label: l10n.flashBegin,
              onPressed: () => Navigator.of(context).pop((subject: _subject, count: _count)),
            ),
          ],
        ),
      ),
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
        child: BubbleMessage(
          picture: BubblePictures.cross,
          announce: true,
          title: l10n.practiceLoadFailed,
          action: PillButton(label: l10n.tryAgain, expand: false, onPressed: onRetry),
        ),
      ),
    );
  }
}
