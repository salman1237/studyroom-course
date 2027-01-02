import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/icons.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/db/preference_revision.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/choice_row.dart';
import '../../../core/widgets/nav_row.dart';
import '../../../core/widgets/option_bubble.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/switch_row.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../onboarding/data/onboarding_controller.dart';
import '../../onboarding/data/target_controller.dart';
import '../../universities/data/guide_repository.dart';
import '../../universities/domain/guide.dart';
import '../../universities/presentation/guide_text.dart';
import '../data/reminder_controller.dart';
import '../data/reminder_scheduler.dart';
import '../domain/reminder_plan.dart';
import '../domain/reminder_time.dart';

/// What each reminder says, in [l10n]'s language (F127).
ReminderWords reminderWords(AppLocalizations l10n) {
  final language = l10n.localeName;
  String day(ReminderDate d) => guideDate(GuideDate(d.day.year, d.day.month, d.day.day), language);
  return (
    note: (message) => switch (message) {
      ExamAhead(:final exam, days: 0) => (
        title: l10n.reminderExamTodayTitle(exam.nameIn(language)),
        body: l10n.reminderExamTodayBody,
      ),
      ExamAhead(:final exam, days: 1) => (
        title: l10n.reminderExamTomorrowTitle(exam.nameIn(language)),
        body: l10n.reminderExamTomorrowBody,
      ),
      ExamAhead(:final exam, :final days) => (
        title: l10n.reminderExamTitle(exam.nameIn(language), days),
        body: l10n.reminderExamBody(day(exam)),
      ),
      ExamComing(:final exam) => (
        title: l10n.reminderExamComingTitle(exam.nameIn(language)),
        body: l10n.reminderExamComingBody(day(exam)),
      ),
      FormCloses(:final form, days: 0) => (
        title: l10n.reminderFormTodayTitle(form.nameIn(language)),
        body: l10n.reminderFormTodayBody,
      ),
      FormCloses(:final form, :final days) => (
        title: l10n.reminderFormTitle(form.nameIn(language), days),
        body: l10n.reminderFormBody(day(form)),
      ),
      MistakesWait(:final count) => (title: l10n.reminderMistakesTitle(count), body: l10n.reminderMistakesBody),
      StreakEnds(:final days) => (title: l10n.reminderStreakTitle(days), body: l10n.reminderStreakBody),
      ComeBack() => (title: l10n.reminderComeBackTitle, body: l10n.reminderComeBackBody),
      PracticeNow(variant: 0) => (title: l10n.reminderPractice0Title, body: l10n.reminderPractice0Body),
      PracticeNow(variant: 2) => (title: l10n.reminderPractice2Title, body: l10n.reminderPractice2Body),
      PracticeNow(variant: 3) => (title: l10n.reminderPractice3Title, body: l10n.reminderPractice3Body),
      PracticeNow() => (title: l10n.reminderTitle, body: l10n.reminderBody),
    },
    channel: l10n.reminderChannel,
    channelDescription: l10n.reminderChannelDescription,
  );
}

/// "Every 3 hours", "Once a day": a choice of how often.
String reminderOften(AppLocalizations l10n, ReminderFrequency frequency) => switch (frequency.hours) {
  final hours? => l10n.reminderHours(hours),
  null => frequency == ReminderFrequency.off ? l10n.reminderOff : l10n.reminderOnceADay,
};

/// "8:00 PM" (or "20:00" when the phone uses 24-hour time), in the display language's digits.
String reminderTimeText(BuildContext context, ReminderTime time) {
  final text = MaterialLocalizations.of(context).formatTimeOfDay(
    TimeOfDay(hour: time.hour, minute: time.minute),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
  return localDigits(text, Localizations.localeOf(context).languageCode);
}

/// Settings → Reminders (FR-9.2, F059, F127): on, every three hours, from the first launch. How often can be changed, and
/// the time of the once-a-day one. Turning them on again asks the phone for permission. Outcomes in a snack bar.
class ReminderSettings extends ConsumerStatefulWidget {
  const ReminderSettings({super.key});

  @override
  ConsumerState<ReminderSettings> createState() => _ReminderSettingsState();
}

class _ReminderSettingsState extends ConsumerState<ReminderSettings> {
  bool _busy = false;

  /// Back from the phone's settings: notifications may have been turned on or off there.
  late final _lifecycle = AppLifecycleListener(onResume: () => ref.invalidate(notificationsAllowedProvider));

  @override
  void initState() {
    super.initState();
    _lifecycle; // starts listening
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _run(Future<String?> Function() change) async {
    if (_busy) return;
    final messenger = ScaffoldMessenger.of(context);
    final failed = context.l10n.reminderFailed;
    setState(() => _busy = true);
    String? message;
    try {
      message = await change();
    } on Object {
      message = failed;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (message != null) messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<String?> _set(ReminderSetting setting) async {
    final l10n = context.l10n;
    final said = switch (setting.frequency.hours) {
      final hours? => l10n.reminderHoursSet(hours),
      null => setting.on ? l10n.reminderSet(reminderTimeText(context, setting.time)) : null,
    };
    if (!await ref.read(reminderProvider.notifier).set(setting, reminderWords(l10n))) return l10n.reminderDenied;
    ref.invalidate(notificationsAllowedProvider);
    return said;
  }

  Future<void> _toggle(bool on, ReminderSetting now) =>
      _run(() => _set(ReminderSetting(on ? ReminderFrequency.threeHours : ReminderFrequency.off, time: now.time)));

  Future<void> _often(ReminderSetting now) async {
    final picked = await showModalBottomSheet<ReminderFrequency>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      builder: (context) => _OftenSheet(now.frequency),
    );
    if (picked == null || picked == now.frequency || !mounted) return;
    await _run(() => _set(ReminderSetting(picked, time: now.time)));
  }

  Future<void> _pick(ReminderTime current) async {
    final choice = await showModalBottomSheet<(ReminderTime?,)>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      builder: (context) => _TimeSheet(current),
    );
    if (choice == null || !mounted) return;
    var time = choice.$1;
    if (time == null) {
      final picked = await showTimePicker(
        context: context,
        initialTime: TimeOfDay(hour: current.hour, minute: current.minute),
      );
      if (picked == null || !mounted) return;
      time = ReminderTime(picked.hour, picked.minute);
    }
    final chosen = time;
    if (chosen == current) return;
    await _run(() => _set(ReminderSetting(ReminderFrequency.daily, time: chosen)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final setting = ref.watch(reminderProvider).value ?? const ReminderSetting(ReminderFrequency.off);
    final daily = setting.frequency == ReminderFrequency.daily;
    // On, but the phone's settings now stop it from showing: say so, under the switch.
    final blocked = setting.on && ref.watch(notificationsAllowedProvider).value == false;
    final often = daily
        ? l10n.reminderEvery(reminderTimeText(context, setting.time))
        : reminderOften(l10n, setting.frequency);
    return Column(
      children: [
        SwitchRow(
          key: const Key('reminder-switch'),
          icon: AppIcons.notifications,
          title: l10n.reminderDaily,
          hint: often,
          value: setting.on,
          onChanged: _busy ? null : (on) => _toggle(on, setting),
        ),
        if (blocked) ...[
          const Divider(height: 1),
          NavRow(
            icon: AppIcons.notificationsOff,
            iconColor: Theme.of(context).colorScheme.error,
            tint: Theme.of(context).colorScheme.errorContainer,
            title: l10n.reminderBlocked,
          ),
        ],
        if (setting.on) ...[
          const Divider(height: 1),
          NavRow(
            key: const Key('reminder-often'),
            icon: AppIcons.replay,
            title: l10n.reminderOften,
            subtitle: daily ? l10n.reminderOnceADay : l10n.reminderHoursHint,
            onTap: _busy ? null : () => _often(setting),
          ),
        ],
        if (daily) ...[
          const Divider(height: 1),
          NavRow(
            icon: AppIcons.clock,
            title: l10n.reminderTime,
            subtitle: reminderTimeText(context, setting.time),
            onTap: _busy ? null : () => _pick(setting.time),
          ),
        ],
      ],
    );
  }
}

/// How often, one of five; a tap answers.
class _OftenSheet extends StatelessWidget {
  const _OftenSheet(this.current);

  final ReminderFrequency current;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(header: true, child: Text(l10n.reminderOften, style: Theme.of(context).textTheme.headlineMedium)),
            const SizedBox(height: AppSpacing.md),
            for (final f in ReminderFrequency.values)
              if (f != ReminderFrequency.off)
                ChoiceRow(
                  key: ValueKey('reminder-often-${f.name}'),
                  label: reminderOften(l10n, f),
                  selected: f == current,
                  onTap: () => Navigator.of(context).pop(f),
                ),
          ],
        ),
      ),
    );
  }
}

/// The times a student studies at as bubbles, or another one on the phone's own picker (answers with a null time).
class _TimeSheet extends StatefulWidget {
  const _TimeSheet(this.current);

  final ReminderTime current;

  @override
  State<_TimeSheet> createState() => _TimeSheetState();
}

class _TimeSheetState extends State<_TimeSheet> {
  static const _hours = [6, 8, 16, 18, 19, 20, 21, 22];
  late ReminderTime _time = widget.current;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final language = Localizations.localeOf(context).languageCode;
    final whole = MediaQuery.alwaysUse24HourFormatOf(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(header: true, child: Text(l10n.reminderWhen, style: text.headlineMedium)),
            const SizedBox(height: AppSpacing.lg),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.md,
              children: [
                for (final hour in _hours)
                  Semantics(
                    key: ValueKey('reminder-$hour'),
                    container: true,
                    inMutuallyExclusiveGroup: true,
                    checked: _time == ReminderTime(hour, 0),
                    label: reminderTimeText(context, ReminderTime(hour, 0)),
                    onTap: () => setState(() => _time = ReminderTime(hour, 0)),
                    excludeSemantics: true,
                    child: InkResponse(
                      onTap: () => setState(() => _time = ReminderTime(hour, 0)),
                      child: Column(
                        children: [
                          OptionBubble(
                            label: localDigits('${whole ? hour : (hour - 1) % 12 + 1}', language),
                            filled: _time == ReminderTime(hour, 0),
                            size: 64,
                            fontSize: 24,
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(switch (hour) {
                            < 12 => l10n.reminderMorning,
                            < 17 => l10n.reminderAfternoon,
                            < 20 => l10n.reminderEvening,
                            _ => l10n.reminderNight,
                          }, style: text.bodySmall),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.xl),
            PillButton(
              key: const Key('reminder-done'),
              label: l10n.reminderDone,
              onPressed: () => Navigator.of(context).pop((_time,)),
            ),
            const SizedBox(height: 10),
            PillButton(
              key: const Key('reminder-other'),
              label: l10n.reminderOther,
              tone: PillTone.secondary,
              onPressed: () => Navigator.of(context).pop((null,)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Keeps the reminders planned (F127): once the introduction is seen it asks the phone for permission (the first time)
/// and plans them; then again when the language changes, when the guide's dates arrive and each time the app is left, so
/// they know what was just answered. Sits below MaterialApp, where the strings are.
class ReminderSync extends ConsumerStatefulWidget {
  const ReminderSync({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<ReminderSync> createState() => _ReminderSyncState();
}

class _ReminderSyncState extends ConsumerState<ReminderSync> {
  Locale? _locale;
  var _started = false;
  late final _lifecycle = AppLifecycleListener(onHide: _resync);

  @override
  void initState() {
    super.initState();
    _lifecycle; // starts listening
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final locale = Localizations.localeOf(context);
    if (locale == _locale) return;
    _locale = locale;
    _resync();
  }

  void _resync() {
    if (_started && mounted) ref.read(reminderProvider.notifier).resync(reminderWords(context.l10n));
  }

  void _start() {
    if (_started || !mounted) return;
    _started = true;
    ref.read(reminderProvider.notifier).start(reminderWords(context.l10n));
  }

  @override
  Widget build(BuildContext context) {
    if (!_started && ref.watch(onboardingProvider).value == true) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _start());
    }
    ref.listen(preferenceRevisionProvider, (_, _) => _resync()); // another setting came with the account (F134)
    ref.listen(targetProvider, (before, now) {
      if (now.hasValue && before?.value != now.value) _resync();
    });
    // the exam and form dates: downloaded at launch, or the copy on the phone
    ref.listen(guideProvider, (before, now) {
      if (now.hasValue && before?.value != now.value) _resync();
    });
    return widget.child;
  }
}
