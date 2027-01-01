import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/icons.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/nav_row.dart';
import '../../../core/widgets/option_bubble.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/switch_row.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/reminder_controller.dart';
import '../data/reminder_scheduler.dart';
import '../domain/reminder_time.dart';

/// The reminder's words in [l10n]'s language.
ReminderText reminderText(AppLocalizations l10n) => (
  title: l10n.reminderTitle,
  body: l10n.reminderBody,
  channel: l10n.reminderChannel,
  channelDescription: l10n.reminderChannelDescription,
);

/// "8:00 PM" (or "20:00" when the phone uses 24-hour time), in the display language's digits.
String reminderTimeText(BuildContext context, ReminderTime time) {
  final text = MaterialLocalizations.of(context).formatTimeOfDay(
    TimeOfDay(hour: time.hour, minute: time.minute),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
  return localDigits(text, Localizations.localeOf(context).languageCode);
}

/// Settings → Reminder (FR-9.2, F059): the daily study reminder, off by default. Turning it on asks the phone for
/// permission to notify, then offers 8 in the evening; the time can be changed. Outcomes in a snack bar.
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

  Future<void> _toggle(bool on) => _run(() async {
    final l10n = context.l10n;
    final controller = ref.read(reminderProvider.notifier);
    if (!on) {
      await controller.turnOff();
      return null;
    }
    const time = ReminderTime.evening;
    final set = l10n.reminderSet(reminderTimeText(context, time));
    if (!await controller.turnOn(time, reminderText(l10n))) return l10n.reminderDenied;
    ref.invalidate(notificationsAllowedProvider);
    return set;
  });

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
    await _run(() async {
      final l10n = context.l10n;
      final set = l10n.reminderSet(reminderTimeText(context, chosen));
      await ref.read(reminderProvider.notifier).changeTime(chosen, reminderText(l10n));
      return set;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final time = ref.watch(reminderProvider).value;
    // On, but the phone's settings now stop it from showing: say so, under the switch.
    final blocked = time != null && ref.watch(notificationsAllowedProvider).value == false;
    return Column(
      children: [
        SwitchRow(
          key: const Key('reminder-switch'),
          icon: AppIcons.notifications,
          title: l10n.reminderDaily,
          hint: time == null ? l10n.reminderOff : l10n.reminderEvery(reminderTimeText(context, time)),
          value: time != null,
          onChanged: _busy ? null : _toggle,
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
        if (time != null) ...[
          const Divider(height: 1),
          NavRow(
            icon: AppIcons.clock,
            title: l10n.reminderTime,
            subtitle: reminderTimeText(context, time),
            onTap: _busy ? null : () => _pick(time),
          ),
        ],
      ],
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

/// Schedules a saved reminder again whenever the app's language is known or changes (and so at every launch), so
/// the notification's words follow it. Sits below MaterialApp, where the strings are.
class ReminderSync extends ConsumerStatefulWidget {
  const ReminderSync({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<ReminderSync> createState() => _ReminderSyncState();
}

class _ReminderSyncState extends ConsumerState<ReminderSync> {
  Locale? _synced;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final locale = Localizations.localeOf(context);
    if (locale == _synced) return;
    _synced = locale;
    ref.read(reminderProvider.notifier).resync(reminderText(context.l10n));
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
