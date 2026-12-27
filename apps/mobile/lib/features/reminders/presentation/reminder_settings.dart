import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/digits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/nav_row.dart';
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
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current.hour, minute: current.minute),
    );
    if (picked == null || !mounted) return;
    final time = ReminderTime(picked.hour, picked.minute);
    if (time == current) return;
    await _run(() async {
      final l10n = context.l10n;
      final set = l10n.reminderSet(reminderTimeText(context, time));
      await ref.read(reminderProvider.notifier).changeTime(time, reminderText(l10n));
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
          title: l10n.reminderDaily,
          hint: time == null ? l10n.reminderOff : l10n.reminderEvery(reminderTimeText(context, time)),
          value: time != null,
          onChanged: _busy ? null : _toggle,
        ),
        if (blocked) ...[
          const Divider(height: 1),
          NavRow(
            icon: Icons.notifications_off_outlined,
            iconColor: Theme.of(context).colorScheme.error,
            tint: Theme.of(context).colorScheme.errorContainer,
            title: l10n.reminderBlocked,
          ),
        ],
        if (time != null) ...[
          const Divider(height: 1),
          NavRow(
            icon: Icons.schedule_rounded,
            title: l10n.reminderTime,
            subtitle: reminderTimeText(context, time),
            onTap: _busy ? null : () => _pick(time),
          ),
        ],
      ],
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
