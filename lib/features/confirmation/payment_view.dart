import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';

/// Shown for an online order until the server reports it paid. It checks every few seconds
/// and when the customer comes back from the browser.
class PaymentView extends ConsumerStatefulWidget {
  const PaymentView({super.key, required this.order, this.pollEvery = const Duration(seconds: 4)});
  final Order order;
  final Duration pollEvery;

  @override
  ConsumerState<PaymentView> createState() => _PaymentViewState();
}

class _PaymentViewState extends ConsumerState<PaymentView> {
  late final Timer _timer = Timer.periodic(widget.pollEvery, (_) => _check());
  late final AppLifecycleListener _lifecycle = AppLifecycleListener(onResume: _check);
  bool _checking = false;
  String? _problem;

  @override
  void initState() {
    super.initState();
    _timer;
    _lifecycle;
  }

  @override
  void dispose() {
    _timer.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    if (_checking) return;
    setState(() => _checking = true);
    String? problem;
    try {
      await ref.read(ordersProvider.notifier).refreshPayment(widget.order.id);
    } catch (e) {
      problem = '$e';
    }
    // A successful payment replaces this screen, so it may be gone by now.
    if (mounted) {
      setState(() {
        _checking = false;
        _problem = problem;
      });
    }
  }

  Future<void> _pay() async {
    final url = await ref.read(ordersProvider.notifier).paymentLink(widget.order.id);
    if (!mounted) return;
    var opened = false;
    if (url != null) {
      try {
        opened = await ref.read(openUrlProvider)(Uri.parse(url));
      } catch (_) {
        opened = false;
      }
    }
    if (!opened && mounted) {
      showYLSnack(context, 'Couldn’t open the payment page', icon: Icons.error_outline_rounded, iconColor: Brand.dangerText);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final order = widget.order;
    final retry = order.paymentStatus != PaymentStatus.pending;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.go(Routes.home);
      },
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Icon(retry ? Icons.error_outline_rounded : Icons.lock_clock_outlined, size: 72, color: c.accent),
                  const SizedBox(height: 20),
                  Text(order.paymentStatus.label, style: AppText.heading(26), textAlign: TextAlign.center),
                  const SizedBox(height: 10),
                  Text(
                    '${order.restaurantName} · #${order.id}\n${rs(order.total)}',
                    textAlign: TextAlign.center,
                    style: AppText.body(15, color: c.textSecondary, height: 1.6),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'You pay on PayHere’s sandbox page with a test card. No real money moves. '
                    'The order is confirmed here once PayHere tells our server.',
                    textAlign: TextAlign.center,
                    style: AppText.body(13, color: c.textMuted, height: 1.6),
                  ),
                  if (_problem != null) ...[
                    const SizedBox(height: 14),
                    Text(_problem!, textAlign: TextAlign.center, style: AppText.body(13, color: Brand.dangerText)),
                  ],
                  const SizedBox(height: 28),
                  PrimaryButton(
                    label: retry ? 'Try payment again' : 'Open PayHere',
                    icon: Icons.open_in_new_rounded,
                    height: 56,
                    onPressed: _pay,
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinePill(label: _checking ? 'Checking…' : 'Check payment status', onPressed: _check),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: () => context.go(Routes.home),
                    child: Text('Back to home', style: AppText.body(14, color: c.textSecondary)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
