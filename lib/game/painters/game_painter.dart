import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../engine/engine.dart';
import '../../models/models.dart';
import '../game_controller.dart';
import '../game_models.dart';
import '../table_view.dart';
import 'ball_painter.dart';
import 'cue_painter.dart';

/// Paints one frame of the table from the controller's current state.
class GamePainter extends CustomPainter {
  GamePainter(this.c, this.view) : super(repaint: c.frame);

  final GameController c;
  final TableView view;

  static final _hand = TextPainter(
    text: TextSpan(
      text: String.fromCharCode(Icons.open_with_rounded.codePoint),
      style: TextStyle(fontFamily: Icons.open_with_rounded.fontFamily, fontSize: 18, color: Colors.white),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPicture(c.tablePicture(view));
    final balls = c.balls;
    final art = BallArt.instance;
    final rad = view.ballPx;

    if (c.canPlaceCue && c.rules.kitchenOnly) _paintKitchen(canvas);

    // Ball positions for this frame.
    final pos = <(int, Offset, double)>[];
    final pb = c.playback;
    for (var i = 0; i < numBalls; i++) {
      if (pb != null) {
        final p = pb.ballAt(i);
        if (p != null) pos.add((i, view.toScreen(p.$1, p.$2), p.$3));
      } else if (balls.active[i]) {
        pos.add((i, view.toScreen(balls.x[i], balls.y[i]), 1.0));
      }
    }

    for (final (_, o, s) in pos) {
      art.paintShadow(canvas, o, rad, scale: s);
    }
    for (final (i, o, s) in pos) {
      art.paintBall(canvas, i, o, rad * s, c.orientations.m[i], darken: (1 - s) * 1.6);
    }

    final localAim = c.canAim && !c.placingCue;
    final remote = c.showRemoteCue && c.remoteAim != null && c.phase == GamePhase.waiting;
    if (localAim || remote) {
      // Guides stay on the bed of the table, never over the rails or HUD.
      final t = c.table;
      const m = TableView.cushionDepth + 0.02;
      canvas.save();
      canvas.clipRect(view.rectFor(-t.halfLength - m, -t.halfWidth - m, t.halfLength + m, t.halfWidth + m));
      if (localAim) {
        _paintGuide(canvas, c.aim, opacity: 1, seat: c.current);
      } else {
        _paintGuide(canvas, c.remoteAim!, opacity: 0.55, seat: c.current);
      }
      canvas.restore();
    }

    if ((c.canAim || c.phase == GamePhase.waiting) && c.onEight) _paintPocketCalls(canvas);
    if (c.canPlaceCue) _paintBallInHand(canvas);

    // Cue stick.
    if ((balls.active[cueBall] && pb == null) || c.strikeT >= 0) {
      final cx = balls.x[cueBall], cy = balls.y[cueBall];
      if (c.strikeT >= 0) {
        final u = (c.strikeT / GameController.strikeDuration).clamp(0.0, 1.0);
        final gap = _gap(c.strikePower) * (1 - u * u);
        _paintCue(canvas, cx, cy, c.strikeAim, gap, c.seats[c.strikeSeat].cue, 1);
      } else if (localAim) {
        _paintCue(canvas, cx, cy, c.aim, _gap(c.power), c.seats[c.current].cue, 1);
      } else if (remote) {
        _paintCue(canvas, cx, cy, c.remoteAim!, _gap(c.remotePower), c.seats[c.current].cue, 0.9);
      }
    }
    if (pb != null && c.cueFade > 0) {
      final f = pb.frames;
      final cx = f[0], cy = f[1];
      _paintCue(canvas, cx, cy, c.strikeAim, -0.02 * (1 - c.cueFade), c.seats[c.strikeSeat].cue, c.cueFade);
    }
  }

  double _gap(double power) => 0.01 + power * 0.24;

  void _paintCue(Canvas canvas, double cx, double cy, double angle, double gap, CueDesign design, double opacity) {
    final d = ballRadius + gap;
    final tip = view.toScreen(cx - math.cos(angle) * d, cy - math.sin(angle) * d);
    CueArt.paintAt(canvas, tip, -angle, view.scale, design, opacity: opacity);
  }

  void _paintKitchen(Canvas canvas) {
    final t = c.table;
    final r = view.rectFor(-t.halfLength, -t.halfWidth, t.headStringX, t.halfWidth);
    canvas.drawRect(r, Paint()..color = Colors.white.withValues(alpha: 0.05));
    final p = Paint()
      ..color = AppColors.goldLight.withValues(alpha: 0.55)
      ..strokeWidth = 1.5;
    final top = view.toScreen(t.headStringX, t.halfWidth);
    final bottom = view.toScreen(t.headStringX, -t.halfWidth);
    const dash = 7.0;
    for (var y = top.dy; y < bottom.dy; y += dash * 2) {
      canvas.drawLine(Offset(top.dx, y), Offset(top.dx, math.min(y + dash, bottom.dy)), p);
    }
  }

  void _paintGuide(Canvas canvas, double angle, {required double opacity, required int seat}) {
    final pred = c.predictionFor(angle);
    if (pred == null) return;
    final aimStat = c.seats[seat].aimStat;
    final full = c.fullGuide || c.kind != GameKind.online;
    final objLen = full ? 0.5 : 0.14 + 0.035 * aimStat;
    final cueLen = full ? 0.22 : 0.06 + 0.014 * aimStat;
    final showBounce = full || aimStat >= 3;

    final line = Paint()
      ..color = Colors.white.withValues(alpha: 0.85 * opacity)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final pts = [for (final p in pred.path) view.toScreen(p.$1, p.$2)];
    final legs = showBounce ? pts.length - 1 : math.min(1, pts.length - 1);
    for (var k = 0; k < legs; k++) {
      line.color = Colors.white.withValues(alpha: (k == 0 ? 0.85 : 0.45) * opacity);
      var a = pts[k];
      if (k == 0) {
        // Start at the cue ball's edge, not its centre.
        final dir = pts[1] - pts[0];
        if (dir.distance > 0) a = a + dir / dir.distance * view.ballPx;
      }
      canvas.drawLine(a, pts[k + 1], line);
    }

    final rad = view.ballPx;
    if (pred.hitBall != null && pred.ghostX != null) {
      final g = view.toScreen(pred.ghostX!, pred.ghostY!);
      final legal = !c.enforceTargets || c.targets.contains(pred.hitBall);
      final ring = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = (legal ? Colors.white : AppColors.danger).withValues(alpha: 0.9 * opacity);
      canvas.drawCircle(g, rad, ring);
      if (!legal) {
        final k = rad * 0.55;
        canvas.drawLine(g + Offset(-k, -k), g + Offset(k, k), ring);
        canvas.drawLine(g + Offset(-k, k), g + Offset(k, -k), ring);
        return;
      }
      // Each line stops where its ball would first touch something.
      final hb = pred.hitBall!;
      final bx = c.balls.x[hb], by = c.balls.y[hb];
      final ob = view.toScreen(bx, by);
      final od = Offset(pred.objDirX!, -pred.objDirY!);
      final objRun = traceBall(c.balls, c.table, bx, by, pred.objDirX!, pred.objDirY!, ignore: {cueBall, hb}, maxDistance: objLen).distance;
      line
        ..color = Colors.white.withValues(alpha: 0.9 * opacity)
        ..strokeWidth = 2;
      canvas.drawLine(ob + od * rad, ob + od * (rad + objRun * view.scale), line);
      if (pred.cueDirX != null) {
        final cd = Offset(pred.cueDirX!, -pred.cueDirY!);
        final cueRun = traceBall(
          c.balls,
          c.table,
          pred.ghostX!,
          pred.ghostY!,
          pred.cueDirX!,
          pred.cueDirY!,
          ignore: {cueBall, hb},
          maxDistance: cueLen,
        ).distance;
        line
          ..color = Colors.white.withValues(alpha: 0.45 * opacity)
          ..strokeWidth = 1.4;
        canvas.drawLine(g + cd * rad, g + cd * (rad + cueRun * view.scale), line);
      }
    } else if (pred.pocket != null) {
      // Straight into a pocket: warn about the scratch.
      final end = pts.last;
      canvas.drawCircle(
        end,
        rad,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = AppColors.danger.withValues(alpha: 0.8 * opacity),
      );
    } else if (pts.length > 1) {
      canvas.drawCircle(
        pts[legs],
        rad,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = Colors.white.withValues(alpha: 0.5 * opacity),
      );
    }
  }

  void _paintPocketCalls(Canvas canvas) {
    final called = c.calledPocket;
    final suggested = called == null ? c.suggestedPocket : null;
    final pulse = 0.5 + 0.5 * math.sin(c.clock * 5);
    final holes = view.holes;
    for (var k = 0; k < holes.length; k++) {
      final (o, r) = holes[k];
      final isCalled = k == called;
      final isSuggested = k == suggested;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = isCalled ? 3 : 1.6
        ..color = isCalled
            ? AppColors.gold
            : isSuggested
            ? AppColors.goldLight.withValues(alpha: 0.45 + 0.4 * pulse)
            : Colors.white.withValues(alpha: 0.22 + 0.2 * pulse);
      canvas.drawCircle(o, r * 1.1, paint);
      if (isCalled) {
        canvas.drawCircle(o, r * 0.5, Paint()..color = AppColors.gold.withValues(alpha: 0.85));
        final tp = TextPainter(
          text: const TextSpan(
            text: '8',
            style: TextStyle(color: Color(0xFF2A1C05), fontWeight: FontWeight.w900, fontSize: 12),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, o - Offset(tp.width / 2, tp.height / 2));
      }
    }
  }

  void _paintBallInHand(Canvas canvas) {
    final o = view.toScreen(c.balls.x[cueBall], c.balls.y[cueBall]);
    final rad = view.ballPx;
    final pulse = 0.5 + 0.5 * math.sin(c.clock * 4);
    final color = c.placementValid ? AppColors.goldLight : AppColors.danger;
    canvas.drawCircle(
      o,
      rad * (1.9 + 0.25 * pulse),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = color.withValues(alpha: 0.35 + 0.45 * (c.placingCue ? 1 : pulse)),
    );
    if (!c.placingCue) {
      _hand.paint(canvas, o + Offset(rad * 1.5, -rad * 2.6));
    }
  }

  @override
  bool shouldRepaint(covariant GamePainter oldDelegate) => oldDelegate.view != view || oldDelegate.c != c;
}
