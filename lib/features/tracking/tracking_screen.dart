import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';

/// Used when a kitchen has no coordinates: Colombo 03.
const _fallbackKitchen = LatLng(6.9147, 79.8486);

/// An illustrative path from the kitchen. It does not follow real roads.
const _routeOffsets = [(0.0, 0.0), (-0.0026, 0.0011), (-0.0033, 0.0042), (-0.0046, 0.0055), (-0.0050, 0.0081)];

const _riderName = 'Kasun Perera';
const _riderPhone = '+94771234567';
const _tripSeconds = 12 * 60;

class TrackingScreen extends ConsumerStatefulWidget {
  const TrackingScreen({super.key, required this.orderId});
  final String orderId;

  @override
  ConsumerState<TrackingScreen> createState() => _TrackingScreenState();
}

class _TrackingScreenState extends ConsumerState<TrackingScreen> {
  Timer? _timer;
  int _tick = 0;
  int _secs = _tripSeconds;

  Order? get _order => ref.read(ordersProvider.notifier).byId(widget.orderId);

  late final List<LatLng> _route = () {
    final lat = _order?.latitude, lng = _order?.longitude;
    final kitchen = lat == null || lng == null ? _fallbackKitchen : LatLng(lat, lng);
    return [for (final (dLat, dLng) in _routeOffsets) LatLng(kitchen.latitude + dLat, kitchen.longitude + dLng)];
  }();

  bool get _server => ref.read(ordersProvider.notifier).followsServer;

  @override
  void initState() {
    super.initState();
    final o = _order;
    if (o != null && o.status == OrderStatus.delivered) _secs = 0;
    // With a server the kitchen decides the status and this asks for it. Without one, the
    // progress is simulated: placed → preparing → on the way → delivered.
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _advance());
    if (_server) _poll();
  }

  Future<void> _poll() async {
    try {
      await ref.read(ordersProvider.notifier).refresh(widget.orderId);
    } catch (_) {
      // Offline or the server is busy: keep what is shown and ask again soon.
    }
  }

  /// Seconds left of the ride, from when the kitchen sent the rider out.
  int _remaining(Order o) {
    if (o.status == OrderStatus.delivered) return 0;
    final sent = o.statusChangedAt;
    if (o.status != OrderStatus.onTheWay || sent == null) return _tripSeconds;
    return (_tripSeconds - DateTime.now().difference(sent).inSeconds).clamp(0, _tripSeconds);
  }

  void _advance() {
    final o = _order;
    if (o == null || !o.status.isActive || o.awaitingPayment) return _timer?.cancel();
    if (_server) {
      // Redraw each second for the countdown, and ask the server every few seconds.
      setState(() => _tick++);
      if (_tick % 4 == 0) _poll();
      return;
    }
    final notifier = ref.read(ordersProvider.notifier);
    setState(() {
      _tick++;
      if (o.status == OrderStatus.placed && _tick >= 4) {
        notifier.setStatus(o.id, OrderStatus.preparing);
        HapticFeedback.selectionClick();
      } else if (o.status == OrderStatus.preparing && _tick >= 8) {
        notifier.setStatus(o.id, OrderStatus.onTheWay);
        HapticFeedback.selectionClick();
      } else if (o.status == OrderStatus.onTheWay) {
        _secs = (_secs - 6).clamp(0, _tripSeconds);
        if (_secs == 0) {
          notifier.setStatus(o.id, OrderStatus.delivered);
          HapticFeedback.heavyImpact();
        }
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// Rider position along the route for a 0..1 fraction.
  LatLng _along(double f) {
    final d = const Distance();
    final segs = [for (var i = 1; i < _route.length; i++) d(_route[i - 1], _route[i])];
    var left = f * segs.fold<double>(0, (a, b) => a + b);
    for (var i = 0; i < segs.length; i++) {
      if (left <= segs[i]) {
        final t = segs[i] == 0 ? 0.0 : left / segs[i];
        final a = _route[i], b = _route[i + 1];
        return LatLng(a.latitude + (b.latitude - a.latitude) * t, a.longitude + (b.longitude - a.longitude) * t);
      }
      left -= segs[i];
    }
    return _route.last;
  }

  Future<void> _call() async {
    final uri = Uri(scheme: 'tel', path: _riderPhone);
    if (!await launchUrl(uri) && mounted) {
      showYLSnack(context, 'Couldn’t open the dialer', icon: Icons.error_outline_rounded, iconColor: Brand.dangerText);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    ref.watch(ordersProvider);
    final order = _order;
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

    final cancelled = order.status == OrderStatus.cancelled;
    final step = switch (order.status) {
      OrderStatus.placed || OrderStatus.cancelled => 0,
      OrderStatus.preparing => 1,
      OrderStatus.onTheWay => 2,
      OrderStatus.delivered => 3,
    };
    final secs = _server ? _remaining(order) : _secs;
    final frac = step < 2 ? 0.0 : (step >= 3 ? 1.0 : 1 - secs / _tripSeconds);
    final rider = _along(frac);
    final mm = secs ~/ 60, ss = (secs % 60).toString().padLeft(2, '0');
    final etaLabel = cancelled ? 'Status' : (step == 3 ? 'Delivered' : (step == 2 ? 'Arriving in' : 'Estimated arrival'));
    final eta = cancelled ? 'Cancelled' : (step == 3 ? 'Enjoy!' : (step == 2 ? '$mm:$ss min' : order.etaLabel));
    final status = cancelled
        ? 'This order was cancelled'
        : [
            'We’ve received your order',
            'The kitchen is preparing your food',
            '${_riderName.split(' ').first} is on the way to you',
            'Your food has arrived',
          ][step];
    final dark = Theme.of(context).brightness == Brightness.dark;
    final mapHeight = MediaQuery.sizeOf(context).height * .5;

    return Scaffold(
      body: Stack(
        children: [
          // Map
          SizedBox(
            height: mapHeight + 40,
            child: Semantics(
              label: 'Map showing the rider on the way from ${order.restaurantName} to your home',
              child: Stack(
                children: [
                  // Offline fallback art under the tiles.
                  Positioned.fill(child: SvgPicture.asset(FoodImages.map, fit: BoxFit.cover, excludeFromSemantics: true)),
                  FlutterMap(
                    options: MapOptions(
                      backgroundColor: Colors.transparent,
                      initialCameraFit: CameraFit.bounds(
                        bounds: LatLngBounds.fromPoints(_route),
                        padding: EdgeInsets.fromLTRB(50, MediaQuery.paddingOf(context).top + 90, 50, 80),
                      ),
                      interactionOptions: const InteractionOptions(flags: InteractiveFlag.pinchZoom | InteractiveFlag.drag),
                    ),
                    children: [
                      TileLayer(
                        urlTemplate: 'https://{s}.basemaps.cartocdn.com/${dark ? 'dark_all' : 'light_all'}/{z}/{x}/{y}{r}.png',
                        subdomains: const ['a', 'b', 'c', 'd'],
                        retinaMode: RetinaMode.isHighDensity(context),
                        userAgentPackageName: 'com.example.yum_lanka',
                      ),
                      PolylineLayer(
                        polylines: [
                          Polyline(points: _route, strokeWidth: 5, color: c.textMuted.withValues(alpha: .6)),
                          Polyline(
                            points: [..._route.where((p) => _isBefore(p, frac)), rider],
                            strokeWidth: 5,
                            color: Brand.orange,
                          ),
                        ],
                      ),
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: _route.first,
                            width: 150,
                            height: 80,
                            alignment: Alignment.topCenter,
                            child: _PlaceMarker(label: order.restaurantName, icon: Icons.storefront_rounded, filled: true),
                          ),
                          Marker(
                            point: _route.last,
                            width: 150,
                            height: 80,
                            alignment: Alignment.topCenter,
                            child: const _PlaceMarker(label: 'Home', icon: Icons.home_rounded),
                          ),
                          Marker(point: rider, width: 70, height: 70, child: const _RiderMarker()),
                        ],
                      ),
                      Align(
                        alignment: Alignment.bottomLeft,
                        child: Container(
                          margin: const EdgeInsets.fromLTRB(8, 0, 8, 46),
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(color: Colors.white70, borderRadius: BorderRadius.circular(4)),
                          child: Text(
                            '© OpenStreetMap · © CARTO',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.body(9, color: Colors.black87),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          // Top bar
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: Row(
                children: [
                  CircleIconButton(
                    icon: Icons.arrow_back_rounded,
                    tooltip: 'Back',
                    translucent: true,
                    onPressed: () => context.canPop() ? context.pop() : context.go(Routes.orders),
                  ),
                  Expanded(
                    child: Center(
                      child: Container(
                        height: 44,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: c.background.withValues(alpha: .85),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: c.border),
                        ),
                        child: Text(
                          'Order #${order.id}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.body(13, weight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ),
                  CircleIconButton(
                    icon: Icons.help_outline_rounded,
                    tooltip: 'Help',
                    translucent: true,
                    onPressed: () => _help(context),
                  ),
                ],
              ),
            ),
          ),
          // Sheet
          DraggableScrollableSheet(
            initialChildSize: .52,
            minChildSize: .3,
            maxChildSize: .9,
            snap: true,
            snapSizes: const [.52],
            builder: (context, scroll) => Container(
              decoration: BoxDecoration(
                color: c.sheet,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
                border: Border(top: BorderSide(color: c.border)),
                boxShadow: const [BoxShadow(color: Color(0x80000000), blurRadius: 50, offset: Offset(0, -20))],
              ),
              child: ListView(
                controller: scroll,
                padding: EdgeInsets.fromLTRB(20, 10, 20, 20 + MediaQuery.paddingOf(context).bottom),
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 5,
                      decoration: BoxDecoration(color: c.dotInactive, borderRadius: BorderRadius.circular(5)),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          liveRegion: true,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(etaLabel, style: AppText.body(13, color: c.textSecondary)),
                              AnimatedSwitcher(
                                duration: const Duration(milliseconds: 250),
                                transitionBuilder: (child, a) => FadeTransition(opacity: a, child: child),
                                child: Text(
                                  eta,
                                  key: ValueKey(eta.length > 6 ? eta.substring(0, 2) : eta),
                                  style: AppText.heading(34, letterSpacing: -1, height: 1.1),
                                ),
                              ),
                              AnimatedSwitcher(
                                duration: const Duration(milliseconds: 300),
                                child: Text(
                                  status,
                                  key: ValueKey(status),
                                  style: AppText.body(13, weight: FontWeight.w600, color: context.c.accent),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(color: Brand.orange.withValues(alpha: .14), shape: BoxShape.circle),
                        child: Icon(
                          [
                            Icons.receipt_long_rounded,
                            Icons.soup_kitchen_rounded,
                            Icons.delivery_dining_rounded,
                            Icons.check_rounded,
                          ][step],
                          color: context.c.accent,
                          size: 30,
                        ),
                      ).animate(key: ValueKey(step)).scale(curve: Curves.elasticOut, duration: 700.ms),
                    ],
                  ),
                  const SizedBox(height: 20),
                  _Stepper(step: step),
                  const SizedBox(height: 20),
                  // Rider
                  CardBox(
                    padding: const EdgeInsets.all(12),
                    color: c.surfaceAlt,
                    child: Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          alignment: Alignment.center,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(colors: [Brand.peach, Brand.gradientBottom]),
                          ),
                          child: Text('KP', style: AppText.heading(17, color: Brand.onOrange)),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(_riderName, style: AppText.body(15, weight: FontWeight.w600)),
                              const SizedBox(height: 2),
                              Text('Your rider · Honda Dio · WP BHK-4521', style: AppText.body(12, color: c.textMuted)),
                            ],
                          ),
                        ),
                        CircleIconButton(icon: Icons.call_rounded, tooltip: 'Call rider', filled: true, onPressed: _call),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  CardBox(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    color: c.surfaceAlt,
                    child: Column(
                      children: [
                        _Detail('Items', order.itemsLabel),
                        _Detail('Deliver to', order.address),
                        _Detail('Total', '${rs(order.total)} · ${order.payment.short}', accent: true),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinePill(
                    label: step == 3 || cancelled ? 'Back to home' : 'Need help with this order?',
                    icon: step == 3 || cancelled ? Icons.home_outlined : Icons.chat_bubble_outline_rounded,
                    height: 50,
                    fontSize: 15,
                    onPressed: step == 3 || cancelled ? () => context.go(Routes.home) : () => _help(context),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// True if [p] lies on the route before the rider's progress point.
  bool _isBefore(LatLng p, double frac) {
    final i = _route.indexOf(p);
    if (i == 0) return true;
    final d = const Distance();
    var upTo = 0.0, total = 0.0;
    for (var k = 1; k < _route.length; k++) {
      final s = d(_route[k - 1], _route[k]);
      total += s;
      if (k <= i) upTo += s;
    }
    return upTo / total <= frac;
  }

  void _help(BuildContext context) {
    final c = context.c;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('How can we help?', style: AppText.heading(20, weight: FontWeight.w600)),
              const SizedBox(height: 12),
              for (final (icon, label) in [
                (Icons.call_outlined, 'Call the rider'),
                (Icons.schedule_rounded, 'My order is late'),
                (Icons.report_gmailerrorred_rounded, 'Something is missing'),
              ])
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(icon, color: context.c.accent),
                  title: Text(label, style: AppText.body(15)),
                  trailing: Icon(Icons.chevron_right_rounded, color: c.textMuted),
                  onTap: () {
                    Navigator.pop(context);
                    if (icon == Icons.call_outlined) {
                      _call();
                    } else {
                      showYLSnack(this.context, 'Support will reach out shortly', icon: Icons.support_agent_rounded);
                    }
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlaceMarker extends StatelessWidget {
  const _PlaceMarker({required this.label, required this.icon, this.filled = false});
  final String label;
  final IconData icon;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(color: const Color(0xFFF6EFE9), borderRadius: BorderRadius.circular(10)),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.body(11, weight: FontWeight.w700, color: Brand.onOrange),
          ),
        ),
        const SizedBox(height: 4),
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: filled ? Brand.orange : const Color(0xFFF6EFE9),
            shape: BoxShape.circle,
            border: Border.all(color: const Color(0xFF0E0B0A), width: 3),
          ),
          child: Icon(icon, size: 18, color: Brand.onOrange),
        ),
      ],
    );
  }
}

class _RiderMarker extends StatelessWidget {
  const _RiderMarker();

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(color: Brand.orange.withValues(alpha: .5), shape: BoxShape.circle),
            )
            .animate(onPlay: (c) => c.repeat())
            .scaleXY(begin: .6, end: 1.6, duration: 1600.ms, curve: Curves.easeOut)
            .fadeOut(duration: 1600.ms),
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: Brand.orange,
            shape: BoxShape.circle,
            border: Border.all(color: const Color(0xFFF6EFE9), width: 3),
            boxShadow: const [BoxShadow(color: Color(0x80000000), blurRadius: 18, offset: Offset(0, 6))],
          ),
          child: const Icon(Icons.delivery_dining_rounded, color: Brand.onOrange, size: 22),
        ),
      ],
    );
  }
}

/// Four-step progress with animated connecting lines.
class _Stepper extends StatelessWidget {
  const _Stepper({required this.step});
  final int step;

  static const _labels = ['Placed', 'Preparing', 'On the way', 'Delivered'];

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      label: 'Order status: ${_labels[step]}',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < 4; i++)
            Expanded(
              child: Column(
                children: [
                  SizedBox(
                    height: 26,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        // Line from the previous dot to this one.
                        if (i > 0)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: FractionallySizedBox(widthFactor: .5, child: _Line(on: i <= step)),
                          ),
                        if (i < 3)
                          Align(
                            alignment: Alignment.centerRight,
                            child: FractionallySizedBox(widthFactor: .5, child: _Line(on: i + 1 <= step)),
                          ),
                        _Dot(done: i < step || step == 3, current: i == step),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  AnimatedDefaultTextStyle(
                    duration: const Duration(milliseconds: 250),
                    style: AppText.body(
                      11,
                      weight: i == step ? FontWeight.w700 : FontWeight.w500,
                      color: i == step ? c.text : (i < step ? c.textSecondary : c.textMuted),
                    ),
                    child: Text(_labels[i], textAlign: TextAlign.center),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.on});
  final bool on;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 3,
      decoration: BoxDecoration(color: context.c.trackOff, borderRadius: BorderRadius.circular(3)),
      alignment: Alignment.centerLeft,
      child: AnimatedFractionallySizedBox(
        duration: const Duration(milliseconds: 600),
        curve: Curves.easeInOut,
        widthFactor: on ? 1 : 0,
        child: Container(
          decoration: BoxDecoration(color: Brand.orange, borderRadius: BorderRadius.circular(3)),
        ),
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.done, required this.current});
  final bool done;
  final bool current;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutBack,
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: done ? Brand.orange : c.sheet,
        border: done ? null : Border.all(color: current ? Brand.orange : c.dotInactive, width: current ? 3 : 2),
        boxShadow: current && !done ? [BoxShadow(color: Brand.orange.withValues(alpha: .2), spreadRadius: 5)] : null,
      ),
      child: done ? const Icon(Icons.check_rounded, size: 16, color: Brand.onOrange) : null,
    );
  }
}

class _Detail extends StatelessWidget {
  const _Detail(this.label, this.value, {this.accent = false});
  final String label;
  final String value;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppText.body(13, color: c.textMuted)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: AppText.body(
                13,
                weight: accent ? FontWeight.w700 : FontWeight.w400,
                color: accent ? context.c.accent : c.text,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
