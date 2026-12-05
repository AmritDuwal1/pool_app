/// Compact coin amounts: 950, 1.2K, 25K, 1.5M.
String formatCoins(num value) {
  final v = value.abs();
  final sign = value < 0 ? '-' : '';
  String trim(double d) {
    final s = d.toStringAsFixed(d >= 10 ? 0 : 1);
    return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
  }

  if (v >= 1000000) return '$sign${trim(v / 1000000)}M';
  if (v >= 10000) return '$sign${trim(v / 1000)}K';
  if (v >= 1000) return '$sign${trim(v / 1000)}K';
  return '$sign${v.toInt()}';
}

/// Full amount with thousands separators: 25,000.
String formatCoinsFull(num value) {
  final digits = value.abs().toInt().toString();
  final buf = StringBuffer(value < 0 ? '-' : '');
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buf.write(',');
    buf.write(digits[i]);
  }
  return buf.toString();
}

String formatCountdown(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '$m:$s';
}
