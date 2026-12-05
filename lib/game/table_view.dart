import 'dart:math' as math;
import 'dart:ui';

import '../engine/engine.dart';

/// Maps table coordinates (metres, y up, origin at the centre) to screen
/// pixels (y down), fitting the whole table including its wooden rails.
class TableView {
  TableView(this.size, {TableGeometry? table}) : table = table ?? TableGeometry.standard {
    final w = 2 * (this.table.halfLength + railOuter);
    final h = 2 * (this.table.halfWidth + railOuter);
    scale = math.min(size.width / w, size.height / h);
    center = Offset(size.width / 2, size.height / 2);
  }

  /// How far the wooden frame extends beyond the cushion noses.
  static const railOuter = 0.115;

  /// Depth of the rubber cushion strip.
  static const cushionDepth = 0.034;

  final Size size;
  final TableGeometry table;
  late final double scale;
  late final Offset center;

  Offset toScreen(double x, double y) => Offset(center.dx + x * scale, center.dy - y * scale);

  (double, double) toTable(Offset p) => ((p.dx - center.dx) / scale, -(p.dy - center.dy) / scale);

  double get ballPx => ballRadius * scale;

  Rect rectFor(double x0, double y0, double x1, double y1) => Rect.fromPoints(toScreen(x0, y0), toScreen(x1, y1));

  Rect get frameRect =>
      rectFor(-table.halfLength - railOuter, -table.halfWidth - railOuter, table.halfLength + railOuter, table.halfWidth + railOuter);

  /// Screen centre and radius of each pocket's visible hole.
  List<(Offset, double)> get holes => [
    for (final p in table.pockets)
      p.isSide
          ? (toScreen(0, p.y.sign * (table.halfWidth + 0.042)), 0.052 * scale)
          : (toScreen(p.x.sign * (table.halfLength + 0.012), p.y.sign * (table.halfWidth + 0.012)), 0.06 * scale),
  ];

  @override
  bool operator ==(Object other) => other is TableView && other.size == size;

  @override
  int get hashCode => size.hashCode;
}
