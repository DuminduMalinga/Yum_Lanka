import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../../state/auth_state.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  Timer? _timer;
  bool _left = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 2400), _continue);
  }

  void _continue() {
    if (_left || !mounted) return;
    _left = true;
    _timer?.cancel();
    final s = ref.read(settingsProvider);
    context.go(ref.read(signedInProvider) ? Routes.home : (s.onboardingSeen ? Routes.login : Routes.onboarding));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return AnnotatedRegion(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: Brand.orange,
        body: Semantics(
          button: true,
          label: 'Continue to YumLanka',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _continue,
            child: Stack(
              children: [
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: const Alignment(0, -.08),
                        radius: .9,
                        colors: [const Color(0xFFFF9A45), Brand.orange.withValues(alpha: 0)],
                      ),
                    ),
                  ),
                ),
                // Slowly rotating dishes.
                Positioned(
                  left: -130,
                  top: -96,
                  child: Opacity(
                    opacity: .95,
                    child: const FoodImage(FoodImages.hoppers, size: 300),
                  ).animate(onPlay: (c) => c.repeat()).rotate(duration: 60.seconds),
                ),
                Positioned(
                  right: -150,
                  bottom: -110,
                  child: const FoodImage(
                    FoodImages.kottu,
                    size: 340,
                  ).animate(onPlay: (c) => c.repeat()).rotate(duration: 60.seconds),
                ),
                Positioned(
                  right: -34,
                  top: size.height * .18,
                  child: const Opacity(opacity: .9, child: FoodImage(FoodImages.dessert, size: 120))
                      .animate(onPlay: (c) => c.repeat(reverse: true))
                      .moveY(begin: -6, end: 6, duration: 2.seconds, curve: Curves.easeInOut),
                ),
                Align(
                  alignment: const Alignment(0, -.08),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children:
                        [
                              Container(
                                    decoration: const BoxDecoration(
                                      borderRadius: BorderRadius.all(Radius.circular(34)),
                                      boxShadow: [BoxShadow(color: Color(0x595A1E00), blurRadius: 48, offset: Offset(0, 24))],
                                    ),
                                    child: const AppLogoMark(
                                      size: 112,
                                      background: Brand.onOrange,
                                      foreground: Brand.orange,
                                      radius: 34,
                                    ),
                                  )
                                  .animate()
                                  .fadeIn(duration: 400.ms)
                                  .scale(begin: const Offset(.7, .7), duration: 900.ms, curve: Curves.elasticOut),
                              const SizedBox(height: 22),
                              Text.rich(
                                TextSpan(
                                  children: [
                                    const TextSpan(text: 'Yum'),
                                    TextSpan(
                                      text: 'Lanka',
                                      style: TextStyle(color: const Color(0xFFFFF4EA)),
                                    ),
                                  ],
                                ),
                                style: AppText.heading(
                                  44,
                                  weight: FontWeight.w800,
                                  color: Brand.onOrange,
                                  letterSpacing: -1.5,
                                  height: 1,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Sri Lankan flavours, delivered hot.',
                                style: AppText.body(15, weight: FontWeight.w500, color: const Color(0xFF2A1408)),
                              ),
                            ]
                            .animate(interval: 80.ms, delay: 500.ms)
                            .fadeIn(duration: 600.ms)
                            .slideY(begin: .4, end: 0, curve: Curves.easeOut),
                  ),
                ),
                // Loading bar.
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 84,
                  child: Center(
                    child: Container(
                      width: 160,
                      height: 4,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(color: const Color(0x2E140A04), borderRadius: BorderRadius.circular(4)),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: 1),
                          duration: const Duration(milliseconds: 2000),
                          curve: Curves.easeInOut,
                          builder: (context, v, _) => FractionallySizedBox(
                            widthFactor: v,
                            child: Container(
                              decoration: BoxDecoration(color: Brand.onOrange, borderRadius: BorderRadius.circular(4)),
                            ),
                          ),
                        ),
                      ),
                    ),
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
