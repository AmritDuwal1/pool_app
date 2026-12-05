// Renders the app icon and splash images from the in-app brand mark, so they
// always match it. Run, then regenerate the platform assets:
//
//   flutter test tool/render_branding_test.dart
//   dart run flutter_launcher_icons
//   dart run flutter_native_splash:create
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:velvet_break/core/brand.dart';
import 'package:velvet_break/core/theme.dart';

const _out = 'assets/branding';

Future<void> _render(String name, int size, void Function(Canvas canvas, double s) draw) async {
  final recorder = ui.PictureRecorder();
  final s = size.toDouble();
  draw(Canvas(recorder, Rect.fromLTWH(0, 0, s, s)), s);
  final image = await recorder.endRecording().toImage(size, size);
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  File('$_out/$name')
    ..createSync(recursive: true)
    ..writeAsBytesSync(png!.buffer.asUint8List());
}

/// The brand mark, [fraction] of the canvas wide, centred.
void _mark(Canvas canvas, double s, double fraction) {
  final d = s * fraction;
  canvas.save();
  canvas.translate((s - d) / 2, (s - d) / 2);
  BrandPainter().paint(canvas, Size.square(d));
  canvas.restore();
}

/// The lobby's dark room, with warm light falling on the mark.
void _room(Canvas canvas, double s) {
  final rect = Rect.fromLTWH(0, 0, s, s);
  canvas.drawRect(rect, Paint()..color = AppColors.ink);
  canvas.drawRect(
    rect,
    Paint()
      ..shader = ui.Gradient.radial(
        Offset(s * 0.5, s * 0.42),
        s * 0.62,
        const [Color(0xFF26304A), Color(0xFF111829), AppColors.ink],
        const [0, 0.55, 1],
      ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('render branding images', () async {
    // iOS and store icon: opaque and full bleed (the OS rounds the corners).
    await _render('icon.png', 1024, (c, s) {
      _room(c, s);
      _mark(c, s, 0.78);
    });
    // Android adaptive icon foreground: launchers crop to the inner 66/108 of
    // the canvas, so the mark stays inside that circle.
    await _render('icon_foreground.png', 1024, (c, s) => _mark(c, s, 0.56));
    // Splash: drawn at 4x, so this shows at 104 logical px like the in-app
    // splash.
    await _render('splash.png', 416, (c, s) => _mark(c, s, 1));
    // Android 12+ splash: 960 px canvas, visible inside a 640 px circle.
    await _render('splash_android12.png', 960, (c, s) => _mark(c, s, 0.6));
  });
}
