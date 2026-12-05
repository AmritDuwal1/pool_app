import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'format.dart';
import 'theme.dart';

/// Ambient backdrop shared by all screens: dark gradient with two soft
/// "lamp" glows, like a lounge lit from above.
class AppBackground extends StatelessWidget {
  const AppBackground({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF111A31), AppColors.ink]),
      ),
      child: Stack(
        children: [
          const Positioned.fill(child: CustomPaint(painter: _GlowPainter())),
          Positioned.fill(child: child),
        ],
      ),
    );
  }
}

class _GlowPainter extends CustomPainter {
  const _GlowPainter();

  @override
  void paint(Canvas canvas, Size size) {
    void glow(Offset c, double r, Color color) {
      canvas.drawCircle(
        c,
        r,
        Paint()..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: c, radius: r)),
      );
    }

    glow(Offset(size.width * 0.2, -size.height * 0.1), size.height * 0.9, const Color(0x22E8B04B));
    glow(Offset(size.width * 0.85, size.height * 1.1), size.height * 0.8, const Color(0x182EC4B6));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.radius = 18,
    this.borderColor,
    this.gradient,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? borderColor;
  final Gradient? gradient;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient:
            gradient ??
            const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [AppColors.panelHi, AppColors.panel]),
        border: Border.all(color: borderColor ?? AppColors.stroke),
        boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 18, offset: Offset(0, 8))],
      ),
      child: child,
    );
  }
}

/// Primary call-to-action: brass gradient pill with a press-down effect.
class GoldButton extends StatefulWidget {
  const GoldButton({super.key, required this.label, this.onPressed, this.icon, this.busy = false, this.compact = false});

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool busy;
  final bool compact;

  @override
  State<GoldButton> createState() => _GoldButtonState();
}

class _GoldButtonState extends State<GoldButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null && !widget.busy;
    final pad = widget.compact
        ? const EdgeInsets.symmetric(horizontal: 16, vertical: 9)
        : const EdgeInsets.symmetric(horizontal: 26, vertical: 13);
    return GestureDetector(
      onTapDown: enabled ? (_) => setState(() => _down = true) : null,
      onTapCancel: () => setState(() => _down = false),
      onTapUp: enabled
          ? (_) {
              setState(() => _down = false);
              HapticFeedback.selectionClick();
              widget.onPressed!();
            }
          : null,
      child: AnimatedScale(
        scale: _down ? 0.96 : 1,
        duration: const Duration(milliseconds: 90),
        child: AnimatedOpacity(
          opacity: enabled ? 1 : 0.45,
          duration: const Duration(milliseconds: 150),
          child: Container(
            padding: pad,
            decoration: BoxDecoration(
              gradient: AppColors.goldGradient,
              borderRadius: BorderRadius.circular(40),
              border: Border.all(color: const Color(0xFFFFE7AE), width: 1),
              boxShadow: [
                BoxShadow(
                  color: AppColors.gold.withValues(alpha: _down ? 0.15 : 0.35),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.busy)
                  const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF2A1C05)))
                else if (widget.icon != null)
                  Icon(widget.icon, size: widget.compact ? 16 : 20, color: const Color(0xFF2A1C05)),
                if (widget.icon != null || widget.busy) const SizedBox(width: 8),
                Text(
                  widget.label.toUpperCase(),
                  style: TextStyle(
                    color: const Color(0xFF2A1C05),
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.1,
                    fontSize: widget.compact ? 12.5 : 15,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class GhostButton extends StatelessWidget {
  const GhostButton({super.key, required this.label, this.onPressed, this.icon, this.color = AppColors.text});
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: icon == null ? const SizedBox.shrink() : Icon(icon, size: 18, color: color),
      label: Text(
        label,
        style: TextStyle(color: color, fontWeight: FontWeight.w700),
      ),
      style: OutlinedButton.styleFrom(
        side: const BorderSide(color: AppColors.stroke),
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        backgroundColor: AppColors.panel.withValues(alpha: 0.6),
      ),
    );
  }
}

class CoinIcon extends StatelessWidget {
  const CoinIcon({super.key, this.size = 18});
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _CoinPainter());
}

class _CoinPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    canvas.drawCircle(c, r, Paint()..color = AppColors.goldDeep);
    canvas.drawCircle(
      c.translate(0, -r * 0.06),
      r * 0.92,
      Paint()..shader = AppColors.goldGradient.createShader(Rect.fromCircle(center: c, radius: r)),
    );
    canvas.drawCircle(
      c,
      r * 0.6,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.14
        ..color = AppColors.goldDeep.withValues(alpha: 0.7),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class CoinChip extends StatelessWidget {
  const CoinChip({super.key, required this.amount, this.onAdd});
  final int amount;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 5, 6, 5),
      decoration: BoxDecoration(
        color: AppColors.night,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: AppColors.stroke),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CoinIcon(size: 22),
          const SizedBox(width: 7),
          Text(formatCoinsFull(amount), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          const SizedBox(width: 6),
          if (onAdd != null)
            GestureDetector(
              onTap: onAdd,
              child: Container(
                width: 22,
                height: 22,
                decoration: const BoxDecoration(gradient: AppColors.goldGradient, shape: BoxShape.circle),
                child: const Icon(Icons.add_rounded, size: 18, color: Color(0xFF2A1C05)),
              ),
            ),
        ],
      ),
    );
  }
}

/// Avatars are drawn, not downloaded: a gradient medallion with a glyph.
const _avatarStyles = <String, (IconData, Color, Color)>{
  'a1': (Icons.star_rounded, Color(0xFFF6C453), Color(0xFFB7791F)),
  'a2': (Icons.bolt_rounded, Color(0xFF7AD7F0), Color(0xFF1B6CA8)),
  'a3': (Icons.nightlight_round, Color(0xFFB39DDB), Color(0xFF4527A0)),
  'a4': (Icons.local_fire_department_rounded, Color(0xFFFF8A65), Color(0xFFC62828)),
  'a5': (Icons.diamond_rounded, Color(0xFF80CBC4), Color(0xFF00695C)),
  'a6': (Icons.pets_rounded, Color(0xFFFFCC80), Color(0xFFEF6C00)),
  'a7': (Icons.rocket_launch_rounded, Color(0xFF90CAF9), Color(0xFF283593)),
  'a8': (Icons.sports_esports_rounded, Color(0xFFA5D6A7), Color(0xFF2E7D32)),
  'a9': (Icons.water_drop_rounded, Color(0xFF81D4FA), Color(0xFF01579B)),
  'a10': (Icons.auto_awesome_rounded, Color(0xFFF48FB1), Color(0xFFAD1457)),
  'a11': (Icons.shield_rounded, Color(0xFFCFD8DC), Color(0xFF455A64)),
  'a12': (Icons.anchor_rounded, Color(0xFFFFE082), Color(0xFF6D4C41)),
};

List<String> get avatarKeys => _avatarStyles.keys.toList();

class PlayerAvatar extends StatelessWidget {
  const PlayerAvatar({super.key, required this.avatar, this.size = 44, this.ringColor, this.dimmed = false, this.icon});
  final String avatar;
  final double size;
  final Color? ringColor;
  final bool dimmed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final style = _avatarStyles[avatar] ?? _avatarStyles['a1']!;
    return Opacity(
      opacity: dimmed ? 0.5 : 1,
      child: Container(
        width: size,
        height: size,
        padding: EdgeInsets.all(size * 0.06),
        decoration: BoxDecoration(shape: BoxShape.circle, color: ringColor ?? AppColors.stroke),
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [style.$2, style.$3]),
          ),
          child: Icon(icon ?? style.$1, size: size * 0.5, color: Colors.white.withValues(alpha: 0.92)),
        ),
      ),
    );
  }
}

class LevelBadge extends StatelessWidget {
  const LevelBadge({super.key, required this.level, this.size = 20});
  final int level;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: size,
      padding: EdgeInsets.symmetric(horizontal: size * 0.32),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size),
        gradient: const LinearGradient(colors: [Color(0xFF2EC4B6), Color(0xFF1B7F8C)]),
      ),
      child: Text(
        '$level',
        style: TextStyle(fontSize: size * 0.6, fontWeight: FontWeight.w900, height: 1),
      ),
    );
  }
}

/// Horizontal segmented meter for cue stats (0..10).
class StatMeter extends StatelessWidget {
  const StatMeter({super.key, required this.label, required this.value, this.max = 10});
  final String label;
  final int value;
  final int max;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 46,
          child: Text(
            label,
            style: const TextStyle(fontSize: 11, color: AppColors.textDim, fontWeight: FontWeight.w700),
          ),
        ),
        Expanded(
          child: Row(
            children: [
              for (var i = 0; i < max; i++)
                Expanded(
                  child: Container(
                    height: 6,
                    margin: const EdgeInsets.symmetric(horizontal: 1),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(2), color: i < value ? AppColors.gold : AppColors.stroke),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class ScreenHeader extends StatelessWidget {
  const ScreenHeader({super.key, required this.title, this.onBack, this.trailing});
  final String title;
  final VoidCallback? onBack;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 16, 6),
      child: Row(
        children: [
          IconButton(
            onPressed: onBack ?? () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          ),
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          const Spacer(),
          ?trailing,
        ],
      ),
    );
  }
}

class LoadingView extends StatelessWidget {
  const LoadingView({super.key, this.label});
  final String? label;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.gold)),
          if (label != null) ...[const SizedBox(height: 12), Text(label!, style: const TextStyle(color: AppColors.textDim))],
        ],
      ),
    );
  }
}

class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.message, this.onRetry});
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    // Scrolls rather than overflowing when the space is short (e.g. a small
    // panel in landscape).
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.wifi_off_rounded, color: AppColors.textDim, size: 28),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.textDim),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 14),
              GhostButton(label: 'Try again', icon: Icons.refresh_rounded, onPressed: onRetry),
            ],
          ],
        ),
      ),
    );
  }
}

void showToast(BuildContext context, String message, {bool error = false}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  messenger?.hideCurrentSnackBar();
  messenger?.showSnackBar(
    SnackBar(
      content: Row(
        children: [
          Icon(
            error ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded,
            color: error ? AppColors.danger : AppColors.success,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(message)),
        ],
      ),
      width: math.min(480, MediaQuery.sizeOf(context).width - 40),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      duration: const Duration(seconds: 3),
    ),
  );
}
