import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';
import '../game_controller.dart';

/// Pull-back power slider: drag down to load the cue, release to shoot.
class PowerBar extends StatefulWidget {
  const PowerBar({super.key, required this.c});
  final GameController c;

  @override
  State<PowerBar> createState() => _PowerBarState();
}

class _PowerBarState extends State<PowerBar> {
  double? _startY;
  double _track = 200;
  int _lastTick = 0;

  void _update(double dy) {
    final p = (dy / _track).clamp(0.0, 1.0);
    widget.c.setPower(p);
    final tick = (p * 10).floor();
    if (tick != _lastTick) {
      _lastTick = tick;
      if (widget.c.haptics) HapticFeedback.selectionClick();
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, cons) {
        final h = math.min(cons.maxHeight - 16, 300.0);
        _track = h - 36;
        return Center(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragStart: (d) {
              if (!widget.c.canAim) return;
              _startY = d.localPosition.dy;
              _lastTick = 0;
            },
            onVerticalDragUpdate: (d) {
              final s = _startY;
              if (s != null) _update(d.localPosition.dy - s);
            },
            onVerticalDragEnd: (_) {
              if (_startY == null) return;
              _startY = null;
              widget.c.releasePower();
            },
            onVerticalDragCancel: () {
              _startY = null;
              widget.c.setPower(0);
            },
            child: SizedBox(
              width: 58,
              height: h,
              child: CustomPaint(painter: _PowerPainter(widget.c)),
            ),
          ),
        );
      },
    );
  }
}

class _PowerPainter extends CustomPainter {
  _PowerPainter(this.c) : super(repaint: c.frame);
  final GameController c;

  @override
  void paint(Canvas canvas, Size size) {
    final enabled = c.canAim;
    final track = RRect.fromRectAndRadius(Rect.fromLTWH(size.width / 2 - 13, 18, 26, size.height - 36), const Radius.circular(13));
    canvas.drawRRect(track, Paint()..color = const Color(0xFF0A0F1C));
    canvas.drawRRect(
      track,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = enabled ? AppColors.gold.withValues(alpha: 0.55) : AppColors.stroke,
    );
    final p = c.power;
    if (p > 0) {
      final inner = track.deflate(3);
      final fill = Rect.fromLTWH(inner.left, inner.top, inner.width, inner.height * p);
      canvas.save();
      canvas.clipRRect(inner);
      canvas.drawRect(
        fill,
        Paint()
          ..shader = ui.Gradient.linear(
            inner.outerRect.topCenter,
            inner.outerRect.bottomCenter,
            const [Color(0xFF3DD68C), Color(0xFFF6D58C), Color(0xFFE5484D)],
            const [0.0, 0.55, 1.0],
          ),
      );
      canvas.restore();
    }
    // Ticks.
    final tick = Paint()
      ..color = Colors.white.withValues(alpha: 0.14)
      ..strokeWidth = 1;
    for (var i = 1; i < 10; i++) {
      final y = track.top + track.height * i / 10;
      canvas.drawLine(Offset(track.left + 5, y), Offset(track.right - 5, y), tick);
    }
    // Grip handle that travels with the power.
    final gy = track.top + 4 + (track.height - 8) * p;
    final grip = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(size.width / 2, gy), width: 44, height: 14),
      const Radius.circular(7),
    );
    canvas.drawRRect(grip, Paint()..shader = AppColors.goldGradient.createShader(grip.outerRect));
    canvas.drawRRect(
      grip,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = const Color(0x66000000),
    );
    if (!enabled) canvas.drawRRect(grip, Paint()..color = const Color(0x99070B16));

    final label = TextPainter(
      text: TextSpan(
        text: p > 0 ? '${(p * 100).round()}%' : 'PULL',
        style: TextStyle(
          color: enabled ? AppColors.goldLight : AppColors.textFaint,
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.8,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    label.paint(canvas, Offset(size.width / 2 - label.width / 2, 0));
  }

  @override
  bool shouldRepaint(covariant _PowerPainter oldDelegate) => oldDelegate.c != c;
}

/// Cue-ball face: drag the red dot to choose where the tip strikes.
class SpinControl extends StatelessWidget {
  const SpinControl({super.key, required this.c, this.size = 78});
  final GameController c;
  final double size;

  void _set(Offset local) {
    final r = size / 2;
    c.setSpin((local.dx - r) / (r * 0.82), -(local.dy - r) / (r * 0.82));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onPanDown: (d) => _set(d.localPosition),
            onPanUpdate: (d) => _set(d.localPosition),
            onDoubleTap: () => c.setSpin(0, 0),
            child: Opacity(
              opacity: c.canAim ? 1 : 0.5,
              child: CustomPaint(size: Size.square(size), painter: _SpinPainter(c.spinX, c.spinY)),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            c.spinX == 0 && c.spinY == 0 ? 'SPIN' : _spinLabel(c.spinX, c.spinY),
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.textDim, letterSpacing: 0.8),
          ),
        ],
      ),
    );
  }

  static String _spinLabel(double x, double y) {
    final parts = <String>[];
    if (y > 0.2) parts.add('TOP');
    if (y < -0.2) parts.add('DRAW');
    if (x > 0.2) parts.add('RIGHT');
    if (x < -0.2) parts.add('LEFT');
    return parts.isEmpty ? 'CENTRE' : parts.join(' ');
  }
}

class _SpinPainter extends CustomPainter {
  _SpinPainter(this.sx, this.sy);
  final double sx, sy;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    canvas.drawCircle(c, r, Paint()..color = const Color(0xFF0A0F1C));
    canvas.drawCircle(
      c,
      r * 0.9,
      Paint()
        ..shader = ui.Gradient.radial(
          c.translate(-r * 0.3, -r * 0.35),
          r * 1.2,
          const [Colors.white, Color(0xFFE6E2D6), Color(0xFF9C978A)],
          const [0, 0.55, 1],
        ),
    );
    final guide = Paint()
      ..style = PaintingStyle.stroke
      ..color = const Color(0x33000000)
      ..strokeWidth = 1;
    canvas.drawLine(c.translate(-r * 0.82, 0), c.translate(r * 0.82, 0), guide);
    canvas.drawLine(c.translate(0, -r * 0.82), c.translate(0, r * 0.82), guide);
    canvas.drawCircle(c, r * 0.42, guide);
    final dot = c.translate(sx * r * 0.82, -sy * r * 0.82);
    canvas.drawCircle(dot, r * 0.15, Paint()..color = const Color(0xFFD3212C));
    canvas.drawCircle(
      dot,
      r * 0.15,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = Colors.white,
    );
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = AppColors.stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _SpinPainter oldDelegate) => oldDelegate.sx != sx || oldDelegate.sy != sy;
}

/// Ribbed wheel for fine aim: slow, precise rotation.
class FineAimWheel extends StatefulWidget {
  const FineAimWheel({super.key, required this.c});
  final GameController c;

  @override
  State<FineAimWheel> createState() => _FineAimWheelState();
}

class _FineAimWheelState extends State<FineAimWheel> {
  double _offset = 0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, cons) {
        final h = math.min(cons.maxHeight, 210.0);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onVerticalDragUpdate: (d) {
            if (!widget.c.canAim) return;
            widget.c.rotateAim(-d.delta.dy * 0.0009);
            setState(() => _offset += d.delta.dy);
          },
          child: SizedBox(
            width: 40,
            height: h,
            child: CustomPaint(painter: _WheelPainter(_offset, widget.c.canAim)),
          ),
        );
      },
    );
  }
}

class _WheelPainter extends CustomPainter {
  _WheelPainter(this.offset, this.enabled);
  final double offset;
  final bool enabled;

  @override
  void paint(Canvas canvas, Size size) {
    final rr = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(12));
    canvas.drawRRect(
      rr,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, size.height),
          const [Color(0xFF05080F), Color(0xFF2A3350), Color(0xFF05080F)],
          const [0.0, 0.5, 1.0],
        ),
    );
    canvas.save();
    canvas.clipRRect(rr);
    const gap = 7.0;
    final start = offset % gap;
    for (var y = start - gap; y < size.height + gap; y += gap) {
      // Compress ridges towards the ends to suggest a cylinder.
      final u = (y / size.height).clamp(0.0, 1.0) * 2 - 1;
      final yy = size.height / 2 + math.sin(u * math.pi / 2) * size.height / 2;
      final a = (1 - u.abs()) * (enabled ? 0.55 : 0.25);
      canvas.drawLine(
        Offset(6, yy),
        Offset(size.width - 6, yy),
        Paint()
          ..color = Colors.white.withValues(alpha: a)
          ..strokeWidth = 1.2,
      );
    }
    canvas.restore();
    canvas.drawRRect(
      rr,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = enabled ? AppColors.gold.withValues(alpha: 0.5) : AppColors.stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _WheelPainter oldDelegate) => oldDelegate.offset != offset || oldDelegate.enabled != enabled;
}
