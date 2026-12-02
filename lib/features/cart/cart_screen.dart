import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';

class CartScreen extends ConsumerStatefulWidget {
  const CartScreen({super.key});

  @override
  ConsumerState<CartScreen> createState() => _CartScreenState();
}

enum _PromoState { idle, applied, invalid }

class _CartScreenState extends ConsumerState<CartScreen> {
  late final _code = TextEditingController(text: ref.read(cartProvider).promoCode ?? '');
  late _PromoState _promo = ref.read(cartProvider).promoCode != null ? _PromoState.applied : _PromoState.idle;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _apply() {
    FocusScope.of(context).unfocus();
    final ok = ref.read(cartProvider.notifier).applyPromo(_code.text);
    setState(() => _promo = ok ? _PromoState.applied : _PromoState.invalid);
  }

  void _remove(CartItem item) {
    // Read first: removing the last line empties the cart, restaurant included.
    final restaurant = ref.read(cartProvider).restaurant!;
    ref.read(cartProvider.notifier).remove(item.key);
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text('${item.dish.name} removed'),
        action: SnackBarAction(
          label: 'Undo',
          textColor: context.c.accent,
          onPressed: () => ref
              .read(cartProvider.notifier)
              .add(restaurant, item.dish, qty: item.qty, size: item.size, addons: item.addons, note: item.note),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final cart = ref.watch(cartProvider);

    return Scaffold(
      body: Stack(
        children: [
          const Positioned(left: -220, top: -190, child: Glow(size: Size(480, 380), opacity: .22)),
          SafeArea(
            child: Column(
              children: [
                ScreenHeader(
                  title: 'My cart',
                  onBack: () => context.canPop() ? context.pop() : context.go(Routes.home),
                  trailing: cart.isEmpty
                      ? null
                      : Text('${cart.count} ${cart.count == 1 ? 'item' : 'items'}', style: AppText.body(13, color: c.textMuted)),
                ),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 350),
                    child: cart.isEmpty ? _empty(context) : _content(context, cart),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _empty(BuildContext context) {
    return Center(
      key: const ValueKey('empty'),
      child: SingleChildScrollView(
        child: EmptyState(
          icon: Icons.shopping_bag_outlined,
          title: 'Your cart is empty',
          message: 'Kottu, hoppers and more are a few taps away.',
          actionLabel: 'Browse restaurants',
          onAction: () => context.pushReplacement(Routes.restaurants),
        ),
      ).animate().fadeIn().scale(begin: const Offset(.95, .95)),
    );
  }

  Widget _content(BuildContext context, CartState cart) {
    final c = context.c;
    final r = cart.restaurant!;
    final shortBy = r.minOrder - cart.subtotal;
    final promoColor = switch (_promo) {
      _PromoState.idle => c.textMuted,
      _PromoState.applied => Brand.success,
      _PromoState.invalid => Brand.dangerText,
    };
    final promoBorder = switch (_promo) {
      _PromoState.idle => c.border,
      _PromoState.applied => Brand.success.withValues(alpha: .5),
      _PromoState.invalid => Brand.danger,
    };
    final promoMsg = switch (_promo) {
      _PromoState.idle => 'Try YUM20 for 20% off (up to Rs 500).',
      _PromoState.applied => 'YUM20 applied. You save ${rs(cart.discount)}.',
      _PromoState.invalid => 'That code isn’t valid. Check it and try again.',
    };

    return Column(
      key: const ValueKey('content'),
      children: [
        Expanded(
          child: SlidableAutoCloseBehavior(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              children: [
                Row(
                  children: [
                    Icon(Icons.storefront_outlined, size: 18, color: context.c.accent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(r.name, style: AppText.body(15, weight: FontWeight.w600)),
                    ),
                    TextButton(
                      onPressed: () => context.push(Routes.restaurant(r.id)),
                      child: Text(
                        '+ Add items',
                        style: AppText.body(14, weight: FontWeight.w600, color: context.c.accent),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                for (final (i, item) in cart.items.indexed)
                  Padding(
                    key: ValueKey(item.key),
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _CartRow(
                      item: item,
                      onRemove: () => _remove(item),
                    ).animate(delay: (60 * i).ms).fadeIn(duration: 300.ms).slideX(begin: .1, end: 0),
                  ),
                Text(
                  'Swipe left on an item to delete it',
                  textAlign: TextAlign.center,
                  style: AppText.body(12, color: c.textMuted),
                ),
                const SizedBox(height: 20),
                // Promo
                AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  height: 54,
                  padding: const EdgeInsets.only(left: 14, right: 6),
                  decoration: BoxDecoration(
                    color: c.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: promoBorder),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.local_offer_outlined, color: context.c.accent, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Semantics(
                          label: 'Promo code',
                          child: TextField(
                            controller: _code,
                            textCapitalization: TextCapitalization.characters,
                            onChanged: (_) {
                              if (_promo != _PromoState.idle) setState(() => _promo = _PromoState.idle);
                            },
                            onSubmitted: (_) => _apply(),
                            style: AppText.body(15, weight: FontWeight.w600, letterSpacing: 1),
                            decoration: InputDecoration.collapsed(
                              hintText: 'Promo code',
                              hintStyle: AppText.body(15, color: c.textMuted),
                            ),
                          ),
                        ),
                      ),
                      Pressable(
                        onTap: _apply,
                        child: Container(
                          height: 42,
                          padding: const EdgeInsets.symmetric(horizontal: 18),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: c.text, borderRadius: BorderRadius.circular(12)),
                          child: Text(
                            'Apply',
                            style: AppText.body(14, weight: FontWeight.w700, color: c.background),
                          ),
                        ),
                      ),
                    ],
                  ),
                ).animate(target: _promo == _PromoState.invalid ? 1 : 0).shakeX(hz: 5, amount: 4, duration: 350.ms),
                const SizedBox(height: 8),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: Padding(
                    key: ValueKey(promoMsg),
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Text(
                      promoMsg,
                      style: AppText.body(12, weight: FontWeight.w500, color: promoColor),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                // Summary
                CardBox(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  child: Column(
                    children: [
                      _SummaryRow('Subtotal', cart.subtotal),
                      _SummaryRow('Delivery fee', cart.deliveryFee, freeLabel: 'Free'),
                      _SummaryRow('Taxes & fees', cart.serviceFee),
                      _SummaryRow('Discount', -cart.discount, highlight: true),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Divider(height: 1, color: c.border),
                      ),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Expanded(
                            child: Text('Total', style: AppText.body(16, weight: FontWeight.w600)),
                          ),
                          AnimatedAmount(cart.total, style: AppText.heading(20)),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (shortBy > 0)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      'Add ${rs(shortBy)} more to reach ${r.name}’s minimum order of ${rs(r.minOrder)}.',
                      textAlign: TextAlign.center,
                      style: AppText.body(13, weight: FontWeight.w600, color: Brand.dangerText),
                    ),
                  ),
                ),
              PrimaryButton(
                label: 'Proceed to checkout',
                height: 60,
                trailing: const Icon(Icons.arrow_forward_rounded),
                onPressed: shortBy > 0 ? null : () => context.push(Routes.checkout),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CartRow extends ConsumerWidget {
  const _CartRow({required this.item, required this.onRemove});
  final CartItem item;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Slidable(
        key: ValueKey(item.key),
        endActionPane: ActionPane(
          motion: const BehindMotion(),
          extentRatio: .26,
          dismissible: DismissiblePane(onDismissed: onRemove),
          children: [
            SlidableAction(
              onPressed: (_) => onRemove(),
              backgroundColor: const Color(0xFFB4232A),
              foregroundColor: Colors.white,
              icon: Icons.delete_outline_rounded,
              label: 'Delete',
            ),
          ],
        ),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: c.border),
          ),
          child: Row(
            children: [
              DishThumb(item.dish.image, size: 68, radius: 14),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.dish.name,
                      style: AppText.body(15, weight: FontWeight.w600),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      item.optionsLabel,
                      style: AppText.body(12, color: c.textMuted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    AnimatedAmount(
                      item.lineTotal,
                      style: AppText.body(14, weight: FontWeight.w700, color: context.c.accent),
                    ),
                  ],
                ),
              ),
              QuantityStepper(
                value: item.qty,
                min: 0,
                compact: true,
                itemName: item.dish.name,
                onChanged: (v) => v == 0 ? onRemove() : ref.read(cartProvider.notifier).setQty(item.key, v),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow(this.label, this.amount, {this.highlight = false, this.freeLabel});
  final String label;
  final int amount;
  final bool highlight;
  final String? freeLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final text = amount < 0 ? '− ${rs(-amount)}' : (amount == 0 && freeLabel != null ? freeLabel! : rs(amount));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3.5),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: AppText.body(14, color: c.textSecondary)),
          ),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: Text(
              text,
              key: ValueKey(text),
              style: AppText.body(
                14,
                weight: highlight ? FontWeight.w600 : FontWeight.w400,
                color: highlight && amount != 0 ? Brand.success : c.text,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Counts up or down to a new rupee amount.
class AnimatedAmount extends StatelessWidget {
  const AnimatedAmount(this.amount, {super.key, required this.style});
  final int amount;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: amount.toDouble()),
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => Text(rs(v.round()), style: style),
    );
  }
}
