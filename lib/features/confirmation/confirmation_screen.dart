import 'dart:math' as math;

import 'package:confetti/confetti.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../state/app_state.dart';
import 'payment_view.dart';

/// Waits for payment on an unpaid online order; otherwise celebrates the placed order.
class ConfirmationScreen extends ConsumerWidget {
  const ConfirmationScreen({super.key, required this.orderId});
  final String orderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final order = ref.watch(ordersProvider).where((o) => o.id == orderId).firstOrNull;
    if (order != null && order.awaitingPayment) return PaymentView(order: order);
    return _PlacedView(orderId: orderId);
  }
}

class _PlacedView extends ConsumerStatefulWidget {
  const _PlacedView({required this.orderId});
  final String orderId;

  @override
  ConsumerState<_PlacedView> createState() => _PlacedViewState();
}

class _PlacedViewState extends ConsumerState<_PlacedView> with TickerProviderStateMixin {
  late final _confetti = ConfettiController(duration: const Duration(milliseconds: 1600));
  late final _check = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
  late final _rings = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat();

  @override
  void initState() {
    super.initState();
    _check.forward();
    Future<void>.delayed(const Duration(milliseconds: 500), () {
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      _confetti.play();
    });
  }

  @override
  void dispose() {
    _confetti.dispose();
    _check.dispose();
    _rings.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final order = ref.watch(ordersProvider.notifier).byId(widget.orderId);
    if (order == null) {
      return Scaffold(
        body: Center(
          child: EmptyState(
            icon: Icons.receipt_long_outlined,
            title: 'Order not found',
            message: 'We couldn’t find that order.',
            actionLabel: 'Back to home',
            onAction: () => context.go(Routes.home),
          ),
        ),
      );
    }
    final scheduled = order.scheduledFor;
    final eta = scheduled ?? order.placedAt.add(Duration(minutes: order.etaMinutes + 5));

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.go(Routes.home);
      },
      child: Scaffold(
        body: Stack(
          children: [
            const Positioned(left: -105, top: -60, child: Glow(size: Size(600, 600), opacity: .3)),
            Align(
              alignment: const Alignment(0, -.75),
              child: ConfettiWidget(
                confettiController: _confetti,
                blastDirectionality: BlastDirectionality.explosive,
                emissionFrequency: .06,
                numberOfParticles: 24,
                maxBlastForce: 28,
                minBlastForce: 10,
                gravity: .25,
                colors: const [Brand.orange, Brand.confettiYellow, Brand.success, Color(0xFFF6EFE9), Brand.peach],
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                child: Column(
                  children:
                      [
                            const Spacer(),
                            // Check with pulse rings
                            SizedBox(
                              width: 170,
                              height: 170,
                              child: AnimatedBuilder(
                                animation: Listenable.merge([_check, _rings]),
                                builder: (context, _) {
                                  final pop = Curves.elasticOut.transform((_check.value / .55).clamp(0, 1));
                                  final draw = Curves.easeOut.transform(((_check.value - .45) / .4).clamp(0, 1));
                                  return Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      for (final offset in [0.0, .5]) _Ring(progress: (_rings.value + offset) % 1),
                                      Transform.scale(
                                        scale: pop,
                                        child: Container(
                                          width: 118,
                                          height: 118,
                                          decoration: BoxDecoration(
                                            gradient: Brand.buttonGradient,
                                            shape: BoxShape.circle,
                                            boxShadow: [
                                              BoxShadow(
                                                color: Brand.orange.withValues(alpha: .45),
                                                blurRadius: 50,
                                                offset: const Offset(0, 20),
                                              ),
                                            ],
                                          ),
                                          child: Semantics(
                                            label: 'Order placed',
                                            child: CustomPaint(painter: _CheckPainter(draw)),
                                          ),
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              ),
                            ),
                            const SizedBox(height: 22),
                            Text('Order placed!', style: AppText.heading(30, letterSpacing: -.5)),
                            const SizedBox(height: 8),
                            Text(
                              '${order.restaurantName} has your order and is firing up the hot plate.',
                              textAlign: TextAlign.center,
                              style: AppText.body(15, color: c.textSecondary, height: 1.5),
                            ),
                            const SizedBox(height: 26),
                            // Receipt card
                            Container(
                              decoration: BoxDecoration(
                                color: c.surface,
                                borderRadius: BorderRadius.circular(24),
                                border: Border.all(color: c.border),
                              ),
                              child: Column(
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text('Order ID', style: AppText.body(12, color: c.textMuted)),
                                              const SizedBox(height: 2),
                                              Text(
                                                '#${order.id}',
                                                style: AppText.heading(17, weight: FontWeight.w600, letterSpacing: .5),
                                              ),
                                            ],
                                          ),
                                        ),
                                        OutlinePill(
                                          label: 'Copy',
                                          icon: Icons.copy_rounded,
                                          height: 36,
                                          fontSize: 13,
                                          onPressed: () {
                                            Clipboard.setData(ClipboardData(text: '#${order.id}'));
                                            showYLSnack(context, 'Order ID copied');
                                          },
                                        ),
                                      ],
                                    ),
                                  ),
                                  CustomPaint(size: const Size(double.infinity, 1), painter: _DashPainter(c.borderStrong)),
                                  Padding(
                                    padding: const EdgeInsets.all(18),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Expanded(
                                          child: _Info(
                                            label: scheduled == null ? 'Estimated delivery' : 'Scheduled delivery',
                                            value: scheduled == null ? order.etaLabel : DateFormat('h:mm a').format(scheduled),
                                            sub: scheduled == null ? 'Around ${DateFormat('h:mm a').format(eta)}' : 'You asked for this time',
                                          ),
                                        ),
                                        Expanded(
                                          child: _Info(
                                            label: 'Total',
                                            value: rs(order.total),
                                            sub: order.payment.label,
                                            accent: true,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Spacer(flex: 2),
                            PrimaryButton(
                              label: 'Track order',
                              icon: Icons.delivery_dining_rounded,
                              height: 60,
                              onPressed: () => context.go(Routes.tracking(order.id)),
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinePill(label: 'Back to home', onPressed: () => context.go(Routes.home)),
                            ),
                          ]
                          .animate(interval: 60.ms, delay: 650.ms)
                          .fadeIn(duration: 450.ms)
                          .slideY(begin: .15, end: 0, curve: Curves.easeOut),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Ring extends StatelessWidget {
  const _Ring({required this.progress});
  final double progress;

  @override
  Widget build(BuildContext context) {
    return Transform.scale(
      scale: .7 + progress * .75,
      child: Container(
        width: 150,
        height: 150,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: Brand.orange.withValues(alpha: .6 * (1 - progress)), width: 2),
        ),
      ),
    );
  }
}

/// Draws the check mark stroke from 0 to [progress].
class _CheckPainter extends CustomPainter {
  _CheckPainter(this.progress);
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final w = size.width;
    final path = Path()
      ..moveTo(w * .3, w * .52)
      ..lineTo(w * .44, w * .66)
      ..lineTo(w * .72, w * .38);
    final metric = path.computeMetrics().first;
    final paint = Paint()
      ..color = Brand.onOrange
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * .08
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(metric.extractPath(0, metric.length * progress), paint);
  }

  @override
  bool shouldRepaint(_CheckPainter old) => old.progress != progress;
}

class _DashPainter extends CustomPainter {
  _DashPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 9) {
      canvas.drawLine(Offset(x, 0), Offset(math.min(x + 5, size.width), 0), p);
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) => old.color != color;
}

class _Info extends StatelessWidget {
  const _Info({required this.label, required this.value, required this.sub, this.accent = false});
  final String label;
  final String value;
  final String sub;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppText.body(12, color: c.textMuted)),
        const SizedBox(height: 4),
        Text(
          value,
          style: AppText.body(16, weight: FontWeight.w600, color: accent ? context.c.accent : c.text),
        ),
        const SizedBox(height: 4),
        Text(sub, style: AppText.body(12, color: c.textSecondary)),
      ],
    );
  }
}
