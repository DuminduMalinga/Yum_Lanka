import 'dart:async';

import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../data/catalog.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';

class OrdersScreen extends ConsumerStatefulWidget {
  const OrdersScreen({super.key});

  @override
  ConsumerState<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends ConsumerState<OrdersScreen> with SingleTickerProviderStateMixin {
  late final _tabs = TabController(length: 2, vsync: this, initialIndex: _hasActive ? 0 : 1);

  bool get _hasActive => ref.read(ordersProvider).any((o) => o.status.isActive);

  Future<void> _refresh() async {
    if (!await ref.read(ordersProvider.notifier).sync() && mounted) _warn('Couldn’t refresh your orders');
  }

  Timer? _refresher;

  @override
  void initState() {
    super.initState();
    // Keep active orders up to date while this tab is open.
    _refresher = Timer.periodic(const Duration(seconds: 10), (_) {
      final notifier = ref.read(ordersProvider.notifier);
      if (notifier.followsServer && ref.read(ordersProvider).any((o) => o.status.isActive)) notifier.sync();
    });
    // Pick up orders placed on another device since the app started.
    Future.microtask(() {
      if (mounted) ref.read(ordersProvider.notifier).sync();
    });
    _tabs.addListener(() => setState(() {}));
  }

  /// True once the person has chosen a tab themselves, so a late sync never moves them.
  bool _chosen = false;

  /// Orders can arrive after this screen opened (the first sync takes a moment). If nothing was
  /// active then and something is now, show Active instead of leaving the person on Past.
  void _showActiveIfAppeared(List<Order> orders) {
    if (_chosen || _tabs.index == 0 || !orders.any((o) => o.status.isActive)) return;
    _tabs.animateTo(0);
  }

  @override
  void dispose() {
    _refresher?.cancel();
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _reorder(Order o) async {
    final Catalog catalog;
    try {
      catalog = await ref.read(catalogProvider.future);
    } catch (_) {
      ref.invalidate(catalogProvider);
      if (mounted) _warn('Couldn’t load the menu. Try again.');
      return;
    }
    if (!mounted) return;
    if (!o.lines.any((l) => catalog.dish(l.dishId)?.restaurantId == o.restaurantId)) {
      return _warn('These dishes are no longer available');
    }
    final cart = ref.read(cartProvider);
    if (!cart.isEmpty && cart.restaurantId != o.restaurantId) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Start a new cart?', style: AppText.heading(20)),
          content: Text(
            'Your cart has items from ${cart.restaurant?.name}. Reordering will clear them.',
            style: AppText.body(14, color: context.c.textSecondary, height: 1.5),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep cart')),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(
                'New cart',
                style: AppText.body(14, weight: FontWeight.w700, color: context.c.accent),
              ),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    if (!mounted) return;
    final added = ref.read(cartProvider.notifier).reorder(o, catalog);
    final missing = o.itemCount - added;
    showYLSnack(
      context,
      missing == 0 ? 'Added ${itemCount(added)} to your cart' : 'Added ${itemCount(added)} · $missing no longer available',
    );
    context.push(Routes.cart);
  }

  void _warn(String message) =>
      showYLSnack(context, message, icon: Icons.error_outline_rounded, iconColor: Brand.dangerText);

  @override
  Widget build(BuildContext context) {
    final orders = ref.watch(ordersProvider);
    ref.listen(ordersProvider, (_, next) => _showActiveIfAppeared(next));
    final active = orders.where((o) => o.status.isActive).toList();
    final past = orders.where((o) => !o.status.isActive).toList();

    return Scaffold(
      body: Stack(
        children: [
          const Positioned(left: -200, top: -190, child: Glow(size: Size(480, 380), opacity: .22)),
          SafeArea(
            bottom: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                  child: Text('My orders', style: AppText.heading(28, letterSpacing: -.5)),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                  child: SegmentedTabs(
                    labels: ['Active (${active.length})', 'Past'],
                    index: _tabs.index,
                    onChanged: (i) {
                      _chosen = true;
                      _tabs.animateTo(i);
                    },
                  ),
                ),
                Expanded(
                  child: TabBarView(
                    controller: _tabs,
                    children: [
                      _OrderList(
                        orders: active,
                        empty: const EmptyState(
                          icon: Icons.delivery_dining_outlined,
                          title: 'No active orders',
                          message: 'When you place an order, you can track it here.',
                        ),
                        onReorder: _reorder,
                        onRefresh: _refresh,
                      ),
                      _OrderList(
                        orders: past,
                        empty: const EmptyState(
                          icon: Icons.receipt_long_outlined,
                          title: 'No past orders yet',
                          message: 'Your delivered orders will show up here.',
                        ),
                        onReorder: _reorder,
                        onRefresh: _refresh,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OrderList extends StatelessWidget {
  const _OrderList({required this.orders, required this.empty, required this.onReorder, required this.onRefresh});
  final Future<void> Function() onRefresh;
  final List<Order> orders;
  final Widget empty;
  final ValueChanged<Order> onReorder;

  @override
  Widget build(BuildContext context) =>
      RefreshIndicator(color: Brand.orange, onRefresh: onRefresh, child: _list(context));

  Widget _list(BuildContext context) {
    // Scrollable even when short, so it can be pulled to refresh.
    if (orders.isEmpty) {
      return LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: SizedBox(height: box.maxHeight, child: Center(child: SingleChildScrollView(child: empty))),
        ),
      );
    }
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 120),
      itemCount: orders.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, i) => _OrderCard(
        order: orders[i],
        onReorder: () => onReorder(orders[i]),
      ).animate(delay: (60 * i).ms).fadeIn(duration: 300.ms).slideY(begin: .12, end: 0),
    );
  }
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({required this.order, required this.onReorder});
  final Order order;
  final VoidCallback onReorder;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final (chipBg, chipFg) = switch (order.status) {
      OrderStatus.delivered => (Brand.success.withValues(alpha: .14), Brand.success),
      OrderStatus.cancelled => (Brand.danger.withValues(alpha: .16), Brand.dangerText),
      _ => (Brand.orange.withValues(alpha: .16), context.c.accent),
    };
    return CardBox(
      radius: 22,
      child: Column(
        children: [
          Row(
            children: [
              DishThumb(order.restaurantImage, size: 56, radius: 14),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            order.restaurantName,
                            style: AppText.body(15, weight: FontWeight.w600),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                          decoration: BoxDecoration(color: chipBg, borderRadius: BorderRadius.circular(999)),
                          child: Text(
                            order.awaitingPayment ? order.paymentStatus.label : order.status.label,
                            style: AppText.body(11, weight: FontWeight.w700, color: chipFg),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text('${orderDate(order.placedAt)} · #${order.id}', style: AppText.body(12, color: c.textMuted)),
                    const SizedBox(height: 3),
                    Text(
                      order.itemsLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.body(13, color: c.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Divider(height: 1, color: c.border),
          ),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Total', style: AppText.body(11, color: c.textMuted)),
                    Text(rs(order.total), style: AppText.heading(16)),
                  ],
                ),
              ),
              // PrimaryButton fills the width it is given, so inside this row it needs a width of its own.
              // Without one the layout fails and the whole card of an active order is never drawn.
              if (order.status.isActive && order.awaitingPayment)
                SizedBox(
                  width: 144,
                  child: PrimaryButton(
                    label: 'Pay',
                    icon: Icons.lock_outline_rounded,
                    height: 42,
                    fontSize: 14,
                    onPressed: () => context.push(Routes.confirmed(order.id)),
                  ),
                )
              else if (order.status.isActive)
                SizedBox(
                  width: 144,
                  child: PrimaryButton(
                    label: 'Track',
                    icon: Icons.location_on_outlined,
                    height: 42,
                    fontSize: 14,
                    onPressed: () => context.push(Routes.tracking(order.id)),
                  ),
                )
              else ...[
                OutlinePill(label: 'Details', height: 42, fontSize: 14, onPressed: () => _details(context)),
                const SizedBox(width: 8),
                Pressable(
                  onTap: onReorder,
                  haptic: true,
                  scale: .9,
                  child: Container(
                    height: 42,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: Brand.orange.withValues(alpha: .14),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: Brand.orange.withValues(alpha: .5)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.replay_rounded, size: 18, color: context.c.accent),
                        const SizedBox(width: 6),
                        Text(
                          'Reorder',
                          style: AppText.body(14, weight: FontWeight.w700, color: context.c.accent),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  void _details(BuildContext context) {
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
              Text(order.restaurantName, style: AppText.heading(20, weight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text('${orderDate(order.placedAt)} · #${order.id}', style: AppText.body(13, color: c.textMuted)),
              const SizedBox(height: 16),
              for (final l in order.lines)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(child: Text('${l.qty} × ${l.name}', style: AppText.body(14))),
                      Text(rs(l.price * l.qty), style: AppText.body(14, color: c.textSecondary)),
                    ],
                  ),
                ),
              Divider(color: c.border, height: 24),
              Row(
                children: [
                  Expanded(
                    child: Text('Total · ${order.payment.short}', style: AppText.body(15, weight: FontWeight.w600)),
                  ),
                  Text(rs(order.total), style: AppText.heading(17)),
                ],
              ),
              const SizedBox(height: 6),
              Text('${order.status == OrderStatus.delivered ? 'Delivered to' : 'Delivery address:'} ${order.address}', style: AppText.body(13, color: c.textSecondary)),
            ],
          ),
        ),
      ),
    );
  }
}
