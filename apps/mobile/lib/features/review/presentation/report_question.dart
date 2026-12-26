import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/api/campus365_api.dart' show Campus365Unavailable;
import '../../../core/api/course_api.dart';
import '../../../core/auth/session.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/notice.dart';
import '../../../core/widgets/pill_button.dart';
import '../data/report_question.dart';
import '../domain/report_reason.dart';

/// The questions reported from this phone since the app started (`<note code> <question id>`), so a card scrolled
/// away and back still says "Reported". Not stored: course-service keeps the report itself.
class ReportedQuestions extends Notifier<Set<String>> {
  /// Empty again whenever the session changes (sign-out, another student): never another student's "Reported".
  @override
  Set<String> build() {
    ref.watch(
      sessionProvider.select(
        (s) => switch (s.value) {
          SignedIn(:final user) => 'in ${user?.uid}',
          final other => '${other.runtimeType}',
        },
      ),
    );
    return const {};
  }

  void add(String key) => state = {...state, key};
}

final reportedQuestionsProvider = NotifierProvider<ReportedQuestions, Set<String>>(ReportedQuestions.new);

String _key(String noteCode, String questionId) => '$noteCode $questionId';

/// "Report this question" under a reviewed question (FR-5.5, F061). Signed in: opens the report sheet. In the demo
/// (no Campus365 account) it says to sign in. After a report it reads "Reported" and can be sent again (it replaces
/// the student's open report on that question).
class ReportQuestionButton extends ConsumerWidget {
  const ReportQuestionButton({
    required this.noteCode,
    required this.release,
    required this.questionId,
    required this.number,
    this.alignment = AlignmentDirectional.centerStart,
    super.key,
  });

  /// Where the button sits in its line (the review centres it, F095).
  final AlignmentGeometry alignment;
  final String noteCode;
  final String release;
  final String questionId;
  final String number;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final reported = ref.watch(reportedQuestionsProvider).contains(_key(noteCode, questionId));
    return Align(
      alignment: alignment,
      child: TextButton.icon(
        style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
        icon: Icon(reported ? Icons.check_circle_outline_rounded : Icons.feedback_outlined),
        label: Text(reported ? l10n.reportReported : l10n.reportQuestion),
        onPressed: () => _open(context, ref),
      ),
    );
  }

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    if (ref.read(sessionProvider).value is! SignedIn) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.reportSignIn)));
      return;
    }
    final sent = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => _ReportSheet(noteCode: noteCode, release: release, questionId: questionId, number: number),
    );
    if (sent != true) return;
    ref.read(reportedQuestionsProvider.notifier).add(_key(noteCode, questionId));
    messenger.showSnackBar(SnackBar(content: Text(l10n.reportSent)));
  }
}

class _ReportSheet extends ConsumerStatefulWidget {
  const _ReportSheet({required this.noteCode, required this.release, required this.questionId, required this.number});

  final String noteCode;
  final String release;
  final String questionId;
  final String number;

  @override
  ConsumerState<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends ConsumerState<_ReportSheet> {
  final _note = TextEditingController();
  ReportReason? _reason;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final reason = _reason;
    if (reason == null || _busy) return;
    final l10n = context.l10n;
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      await ref
          .read(reportQuestionProvider)
          .send(
            noteCode: widget.noteCode,
            release: widget.release,
            questionId: widget.questionId,
            reason: reason,
            note: _note.text,
          );
    } on CourseApiUnauthorized {
      error = l10n.signInAgain; // the session has ended (or wasn't there)
    } on CourseApiNotFound {
      error = l10n.reportNotFound;
    } on CourseApiUnavailable {
      error = l10n.reportOffline;
    } on Campus365Unavailable {
      error = l10n.signInUnavailable;
    } on CourseApiException {
      error = l10n.reportRefused;
    }
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  String _label(ReportReason reason) {
    final l10n = context.l10n;
    return switch (reason) {
      ReportReason.wrongAnswer => l10n.reportReasonWrongAnswer,
      ReportReason.wrongQuestion => l10n.reportReasonWrongQuestion,
      ReportReason.typo => l10n.reportReasonTypo,
      ReportReason.image => l10n.reportReasonImage,
      ReportReason.other => l10n.reportReasonOther,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final error = _error;
    return Padding(
      // Above the keyboard while the note is typed; Send stays in view under the scrolling part.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      l10n.reportTitle(localDigits(widget.number, language)),
                      style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(l10n.reportHint, style: theme.textTheme.bodyMedium),
                  const SizedBox(height: AppSpacing.sm),
                  RadioGroup<ReportReason>(
                    groupValue: _reason,
                    onChanged: (value) {
                      if (_busy) return;
                      setState(() => _reason = value);
                    },
                    child: Column(
                      children: [
                        for (final reason in ReportReason.values)
                          RadioListTile<ReportReason>(
                            value: reason,
                            contentPadding: EdgeInsets.zero,
                            title: Text(_label(reason)),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: _note,
                    enabled: !_busy,
                    minLines: 2,
                    maxLines: 5,
                    // Counted in code points, as course-service and Postgres count them: a Bangla conjunct is one
                    // character on screen but several code points, so a grapheme count would let a note through
                    // that the server refuses.
                    inputFormatters: const [CodePointLimit(reportNoteMax)],
                    buildCounter: (context, {required currentLength, required isFocused, required maxLength}) => Text(
                      '${localDigits('${_note.text.runes.length}', language)}/${localDigits('$reportNoteMax', language)}',
                      style: theme.textTheme.bodySmall,
                    ),
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(labelText: l10n.reportNoteLabel, border: const OutlineInputBorder()),
                  ),
                  if (error != null) ...[const SizedBox(height: AppSpacing.sm), Notice(message: error, isError: true)],
                  const SizedBox(height: AppSpacing.sm),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.lg),
            child: PillButton(
              label: l10n.reportSend,
              icon: Icons.send_rounded,
              loading: _busy,
              loadingLabel: l10n.reportSending,
              onPressed: _reason == null ? null : _send,
            ),
          ),
        ],
      ),
    );
  }
}

/// At most [max] code points. Typing or pasting at the end keeps whole characters up to the limit; an edit in the
/// middle that would go over is refused. Never cuts a character in two (a vowel sign from its letter).
class CodePointLimit extends TextInputFormatter {
  const CodePointLimit(this.max);

  final int max;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    if (newValue.text.runes.length <= max) return newValue;
    if (newValue.selection.end != newValue.text.length) return oldValue;
    final kept = StringBuffer();
    var count = 0;
    for (final character in newValue.text.characters) {
      final n = character.runes.length;
      if (count + n > max) break;
      kept.write(character);
      count += n;
    }
    final text = kept.toString();
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
