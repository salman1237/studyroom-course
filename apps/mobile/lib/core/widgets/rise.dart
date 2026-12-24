import 'package:material_ui/material_ui.dart';

import '../../app/theme/motion.dart';
import '../../app/theme/tokens.dart';

/// Fades its child in while it rises 16 dp, once, after [delay] (D-045, the web's "rise"). Under Reduce Motion it
/// is simply there. The child is laid out, tappable and in the semantics tree (TalkBack) from the first frame; only
/// its paint animates. It keeps its state in a lazy list, so a tile scrolled away and back does not rise again.
class Rise extends StatefulWidget {
  const Rise({required this.child, this.delay = Duration.zero, super.key});

  final Widget child;
  final Duration delay;

  /// The step between items that rise one after another.
  static const Duration stagger = Duration(milliseconds: 80);

  /// The longest wait: items far down a list don't wait their turn.
  static const Duration maxDelay = Duration(milliseconds: 400);

  @override
  State<Rise> createState() => _RiseState();
}

class _RiseState extends State<Rise> with SingleTickerProviderStateMixin, AutomaticKeepAliveClientMixin {
  late final AnimationController _controller = AnimationController(vsync: this);
  late final Animation<double> _progress;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    final delay = widget.delay > Rise.maxDelay ? Rise.maxDelay : widget.delay;
    final total = delay + AppDurations.fill;
    final start = delay.inMicroseconds / total.inMicroseconds;
    _controller.duration = total;
    _progress = CurvedAnimation(
      parent: _controller,
      curve: Interval(start, 1, curve: AppCurves.enter),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (AppMotion.reduced(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return FadeTransition(
      opacity: _progress,
      alwaysIncludeSemantics: true,
      child: AnimatedBuilder(
        animation: _progress,
        child: widget.child,
        builder: (context, child) => Transform.translate(offset: Offset(0, 16 * (1 - _progress.value)), child: child),
      ),
    );
  }
}
