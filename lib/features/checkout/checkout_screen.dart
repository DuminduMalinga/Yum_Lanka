import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/address_sheet.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/phone_dialog.dart';
import '../../data/models.dart';
import '../../data/order_repository.dart';
import '../../state/app_state.dart';
import '../../state/auth_state.dart';
import '../../state/saved_state.dart';

class CheckoutScreen extends ConsumerStatefulWidget {
  const CheckoutScreen({super.key});

  @override
  ConsumerState<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends ConsumerState<CheckoutScreen> {
  PaymentMethod _pay = PaymentMethod.cash;
  bool _asap = true;
  TimeOfDay? _scheduled;
  bool _summaryOpen = false;
  bool _placing = false;

  Future<void> _pickTime() async {
    final firstHour = DateTime.now().hour + 1;
    final hours = [for (var h = firstHour; h < 24; h++) h];
    final c = context.c;
    final picked = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: c.sheet,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Schedule delivery',
                style: AppText.body(16, weight: FontWeight.w700, color: c.text),
              ),
              const SizedBox(height: 4),
              Text('Pick a delivery window for today', style: AppText.body(13, color: c.textSecondary)),
              const SizedBox(height: 16),
              if (hours.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text('No more time slots today. Choose ASAP.', style: AppText.body(14, color: c.textSecondary)),
                )
              else
                Flexible(
                  child: GridView.count(
                    shrinkWrap: true,
                    crossAxisCount: 3,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 2.2,
                    physics: const ClampingScrollPhysics(),
                    children: [
                      for (final h in hours)
                        Pressable(
                          onTap: () => Navigator.pop(ctx, h),
                          child: Container(
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: _scheduled?.hour == h ? Brand.orange : c.surfaceAlt,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: _scheduled?.hour == h ? Brand.orange : c.border),
                            ),
                            child: Text(
                              _slotLabel(h),
                              style: AppText.body(
                                13,
                                weight: FontWeight.w600,
                                color: _scheduled?.hour == h ? Brand.onOrange : c.text,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked != null) {
      setState(() {
        _scheduled = TimeOfDay(hour: picked, minute: 0);
        _asap = false;
      });
    }
  }

  static String _hourLabel(int h) {
    final h12 = h % 12 == 0 ? 12 : h % 12;
    return '$h12 ${h < 12 ? 'AM' : 'PM'}';
  }

  /// "10 – 11 AM" style label for the one-hour window starting at [h].
  static String _slotLabel(int h) {
    final end = (h + 1) % 24;
    final start12 = h % 12 == 0 ? 12 : h % 12;
    final samePeriod = (h < 12) == (end < 12) && h != 23;
    return samePeriod ? '$start12 – ${_hourLabel(end)}' : '${_hourLabel(h)} – ${_hourLabel(end)}';
  }

  /// The chosen time today, or null for as soon as possible.
  DateTime? get _scheduledFor {
    final t = _scheduled;
    if (_asap || t == null) return null;
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day, t.hour, t.minute);
  }

  /// A message if the chosen address is outside the kitchen's district, otherwise null. Without a
  /// server the order is only a demo, so any address will do.
  String? _outsideArea(CartState cart) {
    final restaurant = cart.restaurant, address = ref.read(selectedAddressProvider);
    if (restaurant == null || address == null || ref.read(orderRepositoryProvider) == null) return null;
    return restaurant.delivers(address.city)
        ? null
        : '${restaurant.name} delivers only in ${restaurant.district}. Choose or add an address there.';
  }

  Future<void> _place() async {
    final cart = ref.read(cartProvider);
    if (cart.isEmpty) return;
    final when = _scheduledFor;
    if (when != null && when.isBefore(DateTime.now().add(const Duration(minutes: 20)))) {
      showYLSnack(
        context,
        'Pick a delivery time at least 20 minutes from now',
        icon: Icons.schedule_rounded,
        iconColor: Brand.dangerText,
      );
      return;
    }
    // An account made with Google has no phone number until the user adds one.
    if (ref.read(authProvider)?.phone.isEmpty ?? false) {
      if (!await askForPhone(context) || !mounted) return;
    }
    if (ref.read(selectedAddressProvider) == null) {
      if (!await showAddressForm(context) || !mounted) return;
    }
    final outside = _outsideArea(cart);
    if (outside != null) {
      showYLSnack(context, outside, icon: Icons.location_off_outlined, iconColor: Brand.dangerText);
      return;
    }
    setState(() => _placing = true);
    HapticFeedback.mediumImpact();
    try {
      final order = await ref.read(ordersProvider.notifier).submit(cart: cart, payment: _pay, scheduledFor: when);
      if (mounted) context.go(Routes.confirmed(order.id));
    } catch (e) {
      // Prices or dishes changed: reload the menu, which also updates the cart.
      if (e is OrderException && e.cartOutdated) {
        ref.invalidate(catalogProvider);
        await ref.read(catalogProvider.future).then((_) {}, onError: (_) {});
      }
      if (!mounted) return;
      setState(() => _placing = false);
      showYLSnack(
        context,
        e is OrderException ? e.message : 'Couldn’t place the order. Try again.',
        icon: Icons.error_outline_rounded,
        iconColor: Brand.dangerText,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final cart = ref.watch(cartProvider);
    final onlineAvailable = ref.watch(orderRepositoryProvider) != null;
    final address = ref.watch(selectedAddressProvider);
    if (cart.isEmpty && !_placing) {
      return Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              ScreenHeader(title: 'Checkout', onBack: () => context.canPop() ? context.pop() : context.go(Routes.home)),
              const Spacer(),
              EmptyState(
                icon: Icons.shopping_bag_outlined,
                title: 'Nothing to check out',
                message: 'Add a few dishes to your cart first.',
                actionLabel: 'Browse restaurants',
                onAction: () => context.go(Routes.home),
              ),
              const Spacer(flex: 2),
            ],
          ),
        ),
      );
    }

    final r = cart.restaurant;
    return Scaffold(
      body: Stack(
        children: [
          const Positioned(right: -220, top: -190, child: Glow(size: Size(480, 380), opacity: .2)),
          SafeArea(
            child: Column(
              children: [
                ScreenHeader(
                  title: 'Checkout',
                  backTooltip: 'Back to cart',
                  onBack: () => context.canPop() ? context.pop() : context.go(Routes.cart),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
                    children: [
                      // Address
                      _SectionHeader('Delivery address', action: '+ Add new', onAction: () => showAddressForm(context)),
                      CardBox(
                        child: Row(
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: Brand.orange.withValues(alpha: .14),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Icon(addressIcon(address?.label ?? ''), color: context.c.accent),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(address?.label ?? 'No address yet', style: AppText.body(15, weight: FontWeight.w600)),
                                  const SizedBox(height: 2),
                                  Text(
                                    address == null ? 'Add where the food should go' : '${address.line}, ${address.city}',
                                    style: AppText.body(13, color: c.textSecondary, height: 1.4),
                                  ),
                                ],
                              ),
                            ),
                            OutlinePill(
                              label: address == null ? 'Add' : 'Change',
                              height: 36,
                              fontSize: 13,
                              onPressed: () => address == null ? showAddressForm(context) : showAddressSheet(context),
                            ),
                          ],
                        ),
                      ),
                      if (_outsideArea(cart) case final message?)
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              message,
                              style: AppText.body(13, weight: FontWeight.w600, color: Brand.dangerText),
                            ),
                          ),
                        ),
                      const SizedBox(height: 18),
                      // Time
                      const _SectionHeader('Delivery time'),
                      Row(
                        children: [
                          Expanded(
                            child: _ChoiceCard(
                              title: 'ASAP',
                              subtitle: r?.etaLabel ?? '25–35 min',
                              selected: _asap,
                              onTap: () => setState(() => _asap = true),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _ChoiceCard(
                              title: 'Schedule',
                              subtitle: _scheduled == null ? 'Pick a time slot' : _slotLabel(_scheduled!.hour),
                              selected: !_asap,
                              onTap: _pickTime,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      // Payment
                      const _SectionHeader('Payment method'),
                      for (final m in PaymentMethod.values)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _PaymentCard(
                            method: m,
                            selected: _pay == m,
                            enabled: m == PaymentMethod.cash || onlineAvailable,
                            onTap: () => setState(() => _pay = m),
                          ),
                        ),
                      const SizedBox(height: 10),
                      // Summary
                      Semantics(
                        button: true,
                        expanded: _summaryOpen,
                        child: Pressable(
                          scale: .99,
                          onTap: () => setState(() => _summaryOpen = !_summaryOpen),
                          child: CardBox(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text('Order summary', style: AppText.body(15, weight: FontWeight.w600)),
                                          const SizedBox(height: 2),
                                          Text(
                                            '${itemCount(cart.count)} · ${r?.name ?? ''}',
                                            style: AppText.body(12, color: c.textMuted),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Text(rs(cart.total), style: AppText.heading(17)),
                                    const SizedBox(width: 6),
                                    AnimatedRotation(
                                      turns: _summaryOpen ? .5 : 0,
                                      duration: const Duration(milliseconds: 220),
                                      child: Icon(Icons.keyboard_arrow_down_rounded, color: c.textSecondary),
                                    ),
                                  ],
                                ),
                                AnimatedSize(
                                  duration: const Duration(milliseconds: 260),
                                  curve: Curves.easeOutCubic,
                                  child: !_summaryOpen
                                      ? const SizedBox(width: double.infinity)
                                      : Padding(
                                          padding: const EdgeInsets.only(top: 12),
                                          child: DefaultTextStyle(
                                            style: AppText.body(13, color: c.textSecondary),
                                            child: Column(
                                              children: [
                                                for (final i in cart.items) _Line('${i.qty} × ${i.dish.name}', rs(i.lineTotal)),
                                                Divider(color: c.border, height: 16),
                                                _Line('Delivery fee', cart.deliveryFee == 0 ? 'Free' : rs(cart.deliveryFee)),
                                                _Line('Service fee', rs(cart.serviceFee)),
                                                if (cart.discount > 0) _Line('Discount (YUM20)', '− ${rs(cart.discount)}'),
                                              ],
                                            ),
                                          ),
                                        ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      PrimaryButton(
                        label: _placing
                            ? 'Placing order…'
                            : (_pay == PaymentMethod.online ? 'Continue to payment' : 'Place order'),
                        height: 60,
                        spaceBetween: true,
                        onPressed: _placing ? null : _place,
                        trailing: _placing
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(strokeWidth: 2.6, color: Brand.onOrange),
                              )
                            : Text(rs(cart.total)),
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

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title, {this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: Row(
        children: [
          Expanded(
            child: Text(title, style: AppText.heading(16, weight: FontWeight.w600)),
          ),
          if (action != null)
            TextButton(
              onPressed: onAction,
              child: Text(
                action!,
                style: AppText.body(13, weight: FontWeight.w600, color: context.c.accent),
              ),
            ),
        ],
      ),
    );
  }
}

class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({required this.title, required this.subtitle, required this.selected, required this.onTap});
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      button: true,
      label: '$title, $subtitle',
      excludeSemantics: true,
      child: Pressable(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          height: 62,
          decoration: BoxDecoration(
            color: selected ? Brand.orange.withValues(alpha: .14) : c.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: selected ? Brand.orange : c.border, width: selected ? 1.5 : 1),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                title,
                style: AppText.body(14, weight: FontWeight.w600, color: selected ? c.text : c.textSecondary),
              ),
              const SizedBox(height: 2),
              Text(subtitle, style: AppText.body(12, color: selected ? c.text : c.textSecondary)),
            ],
          ),
        ),
      ),
    );
  }
}

class _PaymentCard extends StatelessWidget {
  const _PaymentCard({required this.method, required this.selected, required this.enabled, required this.onTap});
  final PaymentMethod method;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final sub = method == PaymentMethod.cash
        ? 'Pay the rider when food arrives'
        : (enabled ? 'Sandbox test payment · no real money' : 'Needs the YumLanka server');
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      button: true,
      enabled: enabled,
      label: '${method.label}. $sub',
      excludeSemantics: true,
      child: Pressable(
        scale: .98,
        onTap: !enabled
            ? null
            : () {
                HapticFeedback.selectionClick();
                onTap();
              },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? Brand.orange.withValues(alpha: .1) : c.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: selected ? Brand.orange : c.border, width: selected ? 1.5 : 1),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: c.surfaceRaised, borderRadius: BorderRadius.circular(12)),
                child: Icon(
                  method == PaymentMethod.cash ? Icons.payments_outlined : Icons.credit_card_rounded,
                  color: context.c.accent,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(method.label, style: AppText.body(15, weight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(sub, style: AppText.body(12, color: c.textMuted)),
                  ],
                ),
              ),
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutBack,
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? Brand.onOrange : Colors.transparent,
                  border: Border.all(color: selected ? Brand.orange : c.dotInactive, width: selected ? 7 : 2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          Text(value),
        ],
      ),
    );
  }
}
