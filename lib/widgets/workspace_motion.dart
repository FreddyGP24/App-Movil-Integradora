import 'package:flutter/material.dart';

/// Reveals the current content without retaining a previous account or page.
/// The child keeps its identity, so replaying never resets forms or cameras.
class WorkspaceReveal extends StatefulWidget {
  const WorkspaceReveal({
    super.key,
    required this.child,
    this.replay,
    this.duration = const Duration(milliseconds: 240),
  });

  final Widget child;
  final Object? replay;
  final Duration duration;

  @override
  State<WorkspaceReveal> createState() => _WorkspaceRevealState();
}

class _WorkspaceRevealState extends State<WorkspaceReveal>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  late final _curve = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
  );
  bool _started = false;
  bool _reducedMotion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reducedMotion = MediaQuery.disableAnimationsOf(context);
    if (_reducedMotion) {
      _controller.stop();
      _controller.value = 1;
      _started = true;
    } else if (!_started) {
      _started = true;
      _controller.forward();
    }
  }

  @override
  void didUpdateWidget(covariant WorkspaceReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    _controller.duration = widget.duration;
    if (oldWidget.replay != widget.replay) {
      if (_reducedMotion) {
        _controller.value = 1;
      } else {
        _controller.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _curve,
    child: SlideTransition(
      position: _curve.drive(
        Tween(begin: const Offset(0, .018), end: Offset.zero),
      ),
      child: widget.child,
    ),
  );
}
