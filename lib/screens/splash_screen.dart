import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../config.dart';
import '../core/brand.dart';
import '../core/theme.dart';
import '../state/providers.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  @override
  void initState() {
    super.initState();
    // Providers can't change while the tree builds: start after this frame.
    WidgetsBinding.instance.addPostFrameCallback((_) => _boot());
  }

  Future<void> _boot() async {
    final started = DateTime.now();
    await ref.read(authProvider.notifier).bootstrap();
    final wait = 1100 - DateTime.now().difference(started).inMilliseconds;
    if (wait > 0) await Future<void>.delayed(Duration(milliseconds: wait));
    if (mounted) context.go('/lobby');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.ink,
      body: Stack(
        children: [
          // The native launch screen shows the same mark, same size, dead
          // centre on the same ink: it stays put while the rest fades in.
          const Positioned.fill(child: Center(child: BrandMark(size: 104))),
          Positioned.fill(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 700),
              curve: Curves.easeOutCubic,
              builder: (context, v, child) => Opacity(
                opacity: v,
                child: Transform.translate(offset: Offset(0, 10 * (1 - v)), child: child),
              ),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.only(top: 104 + 2 * 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ShaderMask(
                        shaderCallback: (r) => AppColors.goldGradient.createShader(r),
                        child: Text(
                          AppConfig.appName.toUpperCase(),
                          style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: 6, color: Colors.white),
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        '8-BALL  ·  ONLINE',
                        style: TextStyle(color: AppColors.textDim, letterSpacing: 4, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 18),
                      const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: AppColors.gold)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
