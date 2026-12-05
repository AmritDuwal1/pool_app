import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../game_models.dart';
import '../table_view.dart';

/// Renders the static table (frame, cushions, cloth, pockets, sights) into a
/// picture once per size/theme; every frame just replays it.
ui.Picture buildTablePicture(TableView view, TableTheme theme) {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final t = view.table;
  final s = view.scale;
  final lx = t.halfLength, ly = t.halfWidth;

  // --- wooden frame
  final frame = view.frameRect;
  final frameR = RRect.fromRectAndRadius(frame, Radius.circular(0.055 * s));
  canvas.drawRRect(
    frameR.shift(Offset(0, 0.012 * s)),
    Paint()
      ..color = const Color(0xAA000000)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 0.03 * s),
  );
  canvas.drawRRect(
    frameR,
    Paint()
      ..shader = ui.Gradient.linear(
        frame.topLeft,
        frame.bottomRight,
        const [Color(0xFF5A321C), Color(0xFF3A1F10), Color(0xFF4C2A17), Color(0xFF2E180C)],
        const [0.0, 0.35, 0.7, 1.0],
      ),
  );
  // Fine grain.
  final grain = Paint()
    ..color = const Color(0x14000000)
    ..strokeWidth = 1;
  for (var i = 0; i < 70; i++) {
    final y = frame.top + frame.height * ((i * 37) % 70) / 70;
    canvas.drawLine(Offset(frame.left + 4, y), Offset(frame.right - 4, y + ((i % 3) - 1) * 1.5), grain);
  }
  // Brass trim.
  canvas.drawRRect(
    frameR.deflate(0.006 * s),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.004 * s
      ..color = theme.accent.withValues(alpha: 0.55),
  );

  // --- cushion strip
  final cushionRect = view.rectFor(
    -lx - TableView.cushionDepth,
    -ly - TableView.cushionDepth,
    lx + TableView.cushionDepth,
    ly + TableView.cushionDepth,
  );
  final cushionColor = Color.lerp(theme.cloth, Colors.black, 0.28)!;
  canvas.drawRRect(RRect.fromRectAndRadius(cushionRect, Radius.circular(0.012 * s)), Paint()..color = cushionColor);

  // --- pockets
  final holes = view.holes;
  for (final (c, r) in holes) {
    canvas.drawCircle(c, r + 0.009 * s, Paint()..color = const Color(0xFF121212));
    canvas.drawCircle(
      c,
      r + 0.009 * s,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.004 * s
        ..color = theme.accent.withValues(alpha: 0.35),
    );
    canvas.drawCircle(
      c,
      r,
      Paint()..shader = ui.Gradient.radial(c, r, const [Color(0xFF000000), Color(0xFF050505), Color(0xFF1C1C1C)], const [0, 0.7, 1]),
    );
  }

  // --- cloth (physics outline minus the holes)
  final outline = Path();
  for (var i = 0; i < t.vertices.length; i++) {
    final p = view.toScreen(t.vertices[i][0], t.vertices[i][1]);
    i == 0 ? outline.moveTo(p.dx, p.dy) : outline.lineTo(p.dx, p.dy);
  }
  outline.close();
  final holesPath = Path();
  for (final (c, r) in holes) {
    holesPath.addOval(Rect.fromCircle(center: c, radius: r));
  }
  final cloth = Path.combine(PathOperation.difference, outline, holesPath);
  final center = view.toScreen(0, 0);
  canvas.drawPath(
    cloth,
    Paint()
      ..shader = ui.Gradient.radial(
        center,
        lx * s * 1.15,
        [Color.lerp(theme.cloth, Colors.white, 0.10)!, theme.cloth, Color.lerp(theme.cloth, Colors.black, 0.30)!],
        const [0.0, 0.55, 1.0],
      ),
  );
  // Inner shadow along the cushion noses.
  canvas.save();
  canvas.clipPath(cloth);
  canvas.drawPath(
    outline,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.012 * s
      ..color = const Color(0x40000000)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 0.004 * s),
  );
  canvas.restore();
  // Cushion nose highlight.
  canvas.drawPath(
    cloth,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.0025 * s
      ..color = Colors.white.withValues(alpha: 0.06),
  );

  // --- markings
  final mark = Paint()
    ..color = Colors.white.withValues(alpha: 0.13)
    ..strokeWidth = 1.2;
  canvas.drawLine(view.toScreen(t.headStringX, -ly), view.toScreen(t.headStringX, ly), mark);
  for (final x in [t.headSpotX, t.footSpotX]) {
    canvas.drawCircle(view.toScreen(x, 0), 0.006 * s, Paint()..color = Colors.white.withValues(alpha: 0.28));
  }

  // --- sights (diamonds) on the rails
  final pearl = Paint()..color = const Color(0xFFEDE3CF);
  void diamond(double x, double y, bool horizontal) {
    final c = view.toScreen(x, y);
    final a = 0.011 * s, b = 0.006 * s;
    final p = Path()
      ..moveTo(c.dx - (horizontal ? a : b), c.dy)
      ..lineTo(c.dx, c.dy - (horizontal ? b : a))
      ..lineTo(c.dx + (horizontal ? a : b), c.dy)
      ..lineTo(c.dx, c.dy + (horizontal ? b : a))
      ..close();
    canvas.drawPath(p, pearl);
  }

  const railMid = TableView.cushionDepth + (TableView.railOuter - TableView.cushionDepth) / 2;
  for (final sx in [-1.0, 1.0]) {
    for (final f in [0.25, 0.5, 0.75]) {
      diamond(sx * lx * f, ly + railMid, true);
      diamond(sx * lx * f, -ly - railMid, true);
    }
  }
  for (final f in [-0.5, 0.0, 0.5]) {
    diamond(-lx - railMid, ly * f, false);
    diamond(lx + railMid, ly * f, false);
  }

  return recorder.endRecording();
}
