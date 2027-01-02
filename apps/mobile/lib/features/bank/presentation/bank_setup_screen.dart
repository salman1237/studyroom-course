import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme/icons.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/auth/session.dart';
import '../../../core/bubbles/bubble_glyphs.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/bubble_message.dart';
import '../../../core/widgets/choice_row.dart';
import '../../../core/widgets/count_choice.dart';
import '../../../core/widgets/foot_bar.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/page_top.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/segmented_choice.dart';
import '../../../core/widgets/status_chip.dart';
import '../../../core/widgets/switch_row.dart';
import '../../exam/data/exam_screens_data.dart';
import '../../practice/domain/drill.dart' show drillCounts;
import '../data/bank_controller.dart';
import '../data/bank_repository.dart';
import '../domain/bank.dart';
import 'bank_screen.dart';

/// How to practise one subject of the bank, or all mixed ([subject] null): how many questions, in which language, only
/// verified answers or not, and which chapter; then Start (F112).
class BankSetupScreen extends ConsumerStatefulWidget {
  const BankSetupScreen({required this.subject, required this.university, this.repeat = BankRepeat.all, super.key});

  final String? subject;
  final String? university;

  /// Only the repeated questions, only those asked once, or all (F121): chosen on the page before, said here.
  final BankRepeat repeat;

  @override
  ConsumerState<BankSetupScreen> createState() => _BankSetupScreenState();
}

class _BankSetupScreenState extends ConsumerState<BankSetupScreen> {
  int _count = drillCounts.first;
  String? _language;
  String? _chapter;

  /// On at first: most of the bank is not verified yet, and the student decides to see it (D-096).
  bool _verifiedOnly = true;
  bool _starting = false;
  String? _error;

  Future<void> _start() async {
    if (_starting) return;
    setState(() {
      _starting = true;
      _error = null;
    });
    final l10n = context.l10n;
    final verifiedOnly = _verifiedOnly; // as asked for, whatever is switched while it loads
    try {
      final opened = await ref
          .read(bankControllerProvider.notifier)
          .start(
            BankChoice(
              university: widget.university,
              subject: widget.subject,
              chapter: _chapter,
              language: _language,
              verifiedOnly: verifiedOnly,
              repeat: widget.repeat,
              count: _count,
            ),
          );
      if (opened && mounted) await context.push(Routes.bankRun);
    } on BankEmpty {
      _error = verifiedOnly ? l10n.bankNoneVerified : l10n.bankNone;
    } on Object catch (error) {
      if (mounted) _error = bankProblem(context, error);
    }
    if (mounted) setState(() => _starting = false);
  }

  /// A changed choice: what was said about the old one no longer holds.
  void _set(VoidCallback change) => setState(() {
    change();
    _error = null;
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final language = Localizations.localeOf(context).languageCode;
    final subject = widget.subject;
    final title = subject == null
        ? l10n.bankMixed
        : subjectName(ref.watch(subjectNamesProvider).value, subject, language);
    final signedIn = ref.watch(sessionProvider).value is SignedIn;
    final subjects = signedIn
        ? ref.watch(bankSubjectsProvider((university: widget.university, repeat: widget.repeat))).value
        : null;
    final chosen = subjects?.where((s) => subject == null || s.id == subject).toList() ?? const <BankSubject>[];
    final chapters = subject == null ? const <BankChapter>[] : chosen.firstOrNull?.chapters ?? const <BankChapter>[];
    final verified = chosen.fold(0, (n, s) => n + s.verified);
    final all = chosen.fold(0, (n, s) => n + s.questions);
    Widget heading(String words) => Padding(
      padding: const EdgeInsets.only(top: 26, bottom: AppSpacing.md),
      child: Semantics(container: true, header: true, child: Text(words, style: text.titleLarge)),
    );
    return PopScope(
      // Left while the questions are on their way: they open nothing.
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) ref.read(bankControllerProvider.notifier).cancel();
      },
      child: PageFrame(
        title: title,
        onBack: () => context.canPop() ? context.pop() : context.go(Routes.bank),
        child: !signedIn
            ? Center(
                child: SingleChildScrollView(
                  child: BubbleMessage(picture: BubblePictures.cards, title: l10n.bankSignIn),
                ),
              )
            : Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(20, AppSpacing.xs, 20, AppSpacing.xl),
                      children: [
                        if (widget.repeat != BankRepeat.all) ...[
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: StatusChip(
                              key: const Key('bank-setup-asked'),
                              label: widget.repeat == BankRepeat.repeated ? l10n.bankAskedRepeated : l10n.bankAskedOnce,
                              icon: widget.repeat == BankRepeat.repeated ? AppIcons.replay : AppIcons.check,
                              tone: ChipTone.brand,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                        ],
                        Semantics(
                          container: true,
                          header: true,
                          child: Text(l10n.practiceCountLabel, style: text.titleLarge),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        CountChoice(counts: drillCounts, selected: _count, onSelected: (n) => _set(() => _count = n)),
                        heading(l10n.bankLanguage),
                        SegmentedChoice<String?>(
                          key: const Key('bank-language'),
                          options: [
                            SegmentOption(value: null, label: l10n.bankLanguageBoth),
                            SegmentOption(value: 'bn', label: l10n.bankLanguageBn),
                            SegmentOption(value: 'en', label: l10n.bankLanguageEn),
                          ],
                          selected: _language,
                          onChanged: (v) => _set(() => _language = v),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        SwitchRow(
                          key: const Key('bank-verified-only'),
                          icon: AppIcons.checkCircle,
                          title: l10n.bankVerifiedOnly,
                          hint: all == 0 ? l10n.bankVerifiedOnlyHint : l10n.bankVerifiedOf(verified, all),
                          value: _verifiedOnly,
                          onChanged: (v) => _set(() => _verifiedOnly = v),
                        ),
                        if (chapters.isNotEmpty) ...[
                          heading(l10n.bankChapter),
                          ChoiceRow(
                            key: const ValueKey('bank-chapter-all'),
                            label: l10n.bankAllChapters,
                            selected: _chapter == null,
                            onTap: () => _set(() => _chapter = null),
                          ),
                          for (final c in chapters)
                            ChoiceRow(
                              key: ValueKey('bank-chapter-${c.name}'),
                              label: chapterName(c.name, language),
                              hint: l10n.bankQuestions(c.questions),
                              selected: _chapter == c.name,
                              onTap: () => _set(() => _chapter = c.name),
                            ),
                        ],
                      ],
                    ),
                  ),
                  // Over the button, in view: why it didn't start.
                  if (_error case final message?)
                    ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.3),
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, AppSpacing.sm),
                        child: Notice(message: message, isError: true),
                      ),
                    ),
                  FootBar(
                    children: [
                      PillButton(
                        key: const Key('bank-start'),
                        label: l10n.practiceStart,
                        loading: _starting,
                        loadingLabel: l10n.startStarting,
                        onPressed: _start,
                      ),
                    ],
                  ),
                ],
              ),
      ),
    );
  }
}
