import 'dart:async';

import 'package:flutter/material.dart';

/// Tints [child] for a moment when [active] turns on, to point it out, then fades the tint away.
class Flash extends StatefulWidget {
  /// How long a flash takes, fading included.
  static const Duration duration = Duration(milliseconds: 1800);

  final bool active;
  final Widget child;

  const Flash({super.key, required this.active, required this.child});

  @override
  State<Flash> createState() => _FlashState();
}

class _FlashState extends State<Flash> with SingleTickerProviderStateMixin {
  /// Made for the first flash: every chat message has a [Flash], and hardly any of them ever flashes.
  AnimationController? _controller;

  void _flash() =>
      unawaited((_controller ??= AnimationController(vsync: this, duration: Flash.duration)).forward(from: 0.0));

  @override
  void initState() {
    super.initState();
    if (widget.active) _flash();
  }

  @override
  void didUpdateWidget(Flash oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) _flash();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return CustomPaint(
      // In front of the child, as a mention has a background of its own.
      foregroundPainter: controller == null ? null : _FlashPainter(controller, Theme.of(context).colorScheme.primary),
      child: widget.child,
    );
  }
}

class _FlashPainter extends CustomPainter {
  static const double _maxAlpha = 0.4;

  final Animation<double> animation;
  final Color color;

  _FlashPainter(this.animation, this.color) : super(repaint: animation);

  @override
  void paint(Canvas canvas, Size size) {
    // Full strength for the first part, so it's still there when the tab has finished sliding in.
    final alpha = _maxAlpha * (1.0 - const Interval(0.4, 1.0, curve: Curves.easeOut).transform(animation.value));
    if (alpha > 0.0) canvas.drawRect(Offset.zero & size, Paint()..color = color.withValues(alpha: alpha));
  }

  // Never in the way of a tap on the message.
  @override
  bool hitTest(Offset position) => false;

  @override
  bool shouldRepaint(_FlashPainter oldDelegate) => oldDelegate.animation != animation || oldDelegate.color != color;
}
