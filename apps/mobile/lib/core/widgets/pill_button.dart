import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/motion.dart';
import '../../app/theme/sheet.dart';
import '../../app/theme/tokens.dart';

enum PillTone {
  /// The screen's main action, in the pen's ink (a [FilledButton]).
  primary,

  /// The main action on the sheet: the ink itself, as the pen would not show there (a [FilledButton]).
  ink,

  /// Deletes or leaves something for good (a [FilledButton] in the danger colour; its words say what).
  danger,

  /// A second action: an outline round plain words (an [OutlinedButton]).
  secondary,
}

/// The app's button: a flat pill at least 56 dp tall, it presses in a little (120 ms) and shows a spinner while
/// [loading]. Built on Material's [FilledButton] / [OutlinedButton], so focus, semantics and keyboard behave as
/// theirs. Not tappable when [onPressed] is null or while
/// loading; only a null [onPressed] greys it out (loading looks busy, not disabled).
class PillButton extends StatefulWidget {
  const PillButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.leading,
    this.tone = PillTone.primary,
    this.loading = false,
    this.loadingLabel,
    this.expand = true,
    this.dense = false,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  /// In place of [icon]: a picture with its own colours (Google's mark).
  final Widget? leading;
  final PillTone tone;
  final bool loading;

  /// Shown (and read out) instead of [label] while [loading], e.g. "Signing in".
  final String? loadingLabel;

  /// Fill the available width (the default) or hug the label.
  final bool expand;

  /// Less padding at the sides, for a row of buttons that share a narrow width (the exam's bottom row).
  final bool dense;

  /// The padding at each side ([dense] or not), so a caller can tell whether a label fits on one line.
  static double sidePadding({bool dense = false}) => dense ? AppSpacing.md : AppSpacing.xl;

  @override
  State<PillButton> createState() => _PillButtonState();
}

class _PillButtonState extends State<PillButton> {
  final _states = WidgetStatesController();
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    _states.addListener(_onStates);
  }

  /// The button reports its states while it builds (e.g. it is disabled under a finger), when setState is not
  /// allowed: then the press look follows on the next frame.
  void _onStates() {
    final pressed = _states.value.contains(WidgetState.pressed) && !_states.value.contains(WidgetState.disabled);
    if (pressed == _pressed) return;
    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.idle || phase == SchedulerPhase.postFrameCallbacks) {
      setState(() => _pressed = pressed);
    } else {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final now = _states.value.contains(WidgetState.pressed) && !_states.value.contains(WidgetState.disabled);
        if (now != _pressed) setState(() => _pressed = now);
      });
    }
  }

  @override
  void dispose() {
    _states.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final sheet = SheetColors.read(context);
    final night = Theme.of(context).brightness == Brightness.dark;
    final primary = widget.tone != PillTone.secondary;
    // On a dark sheet the ink button takes the sheet's own colour, with the dark ink on it.
    final (fill, onFill) = switch (widget.tone) {
      PillTone.ink when night && sheet.hero != sheet.mist => (SheetPalette.onSheet, Colors.white),
      PillTone.ink when night => (sheet.heroDot, SheetPalette.onSheet),
      PillTone.ink => (SheetPalette.onSheet, Colors.white),
      PillTone.danger => (AnswerColors.of(context).wrongFill, AnswerColors.of(context).onFill),
      _ => (sheet.pen, sheet.onPen),
    };
    final looksEnabled = widget.onPressed != null;
    final onPressed = widget.loading ? null : widget.onPressed;
    final foreground = !looksEnabled
        ? scheme.onSurfaceVariant
        : primary
        ? onFill
        : DefaultTextStyle.of(context).style.color ?? scheme.onSurface;
    final label = widget.loading ? (widget.loadingLabel ?? widget.label) : widget.label;
    final leading = widget.loading
        ? SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2.4, color: foreground))
        : widget.leading ?? (widget.icon == null ? null : Icon(widget.icon, size: 20));
    final content = Row(
      mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (leading != null) ...[leading, const SizedBox(width: AppSpacing.sm)],
        Flexible(child: Text(label, textAlign: TextAlign.center)),
      ],
    );
    final textStyle = Theme.of(context).textTheme.labelLarge!
        .copyWith(fontSize: widget.dense ? 17 : 19, fontWeight: FontWeight.w700, height: 1.2);
    final padding = EdgeInsets.symmetric(
      horizontal: PillButton.sidePadding(dense: widget.dense),
      vertical: AppSpacing.md,
    );
    const minimumSize = Size(AppSizes.minTapTarget, AppSizes.buttonHeight);
    final Widget button = primary
        ? FilledButton(
            onPressed: onPressed,
            statesController: _states,
            style: FilledButton.styleFrom(
              backgroundColor: fill,
              disabledBackgroundColor: looksEnabled ? fill : scheme.surfaceContainerHighest,
              foregroundColor: foreground,
              disabledForegroundColor: foreground,
              shadowColor: Colors.transparent,
              elevation: 0,
              minimumSize: minimumSize,
              padding: padding,
              textStyle: textStyle,
              shape: const StadiumBorder(),
            ),
            child: content,
          )
        : OutlinedButton(
            onPressed: onPressed,
            statesController: _states,
            style: OutlinedButton.styleFrom(
              foregroundColor: foreground,
              disabledForegroundColor: foreground,
              minimumSize: minimumSize,
              padding: padding,
              textStyle: textStyle,
              shape: const StadiumBorder(),
              side: BorderSide(color: looksEnabled ? sheet.control : sheet.ring, width: 1.7),
            ),
            child: content,
          );
    return AnimatedScale(
      scale: _pressed ? 0.97 : 1,
      duration: AppMotion.of(context, AppDurations.tap),
      curve: AppCurves.standard,
      child: button,
    );
  }
}
