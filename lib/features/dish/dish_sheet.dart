import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';

/// Asks before replacing a cart from another kitchen. Returns true to continue.
Future<bool> confirmNewCartIfNeeded(BuildContext context, WidgetRef ref, Dish dish) async {
  final cart = ref.read(cartProvider);
  if (!ref.read(cartProvider.notifier).conflictsWith(dish)) return true;
  final c = context.c;
  final ok = await showDialog<bool>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: .7),
    builder: (context) => Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(28),
        side: BorderSide(color: c.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(color: Brand.orange.withValues(alpha: .14), shape: BoxShape.circle),
              child: Icon(Icons.shopping_bag_outlined, color: context.c.accent, size: 28),
            ).animate().scale(curve: Curves.elasticOut, duration: 600.ms),
            const SizedBox(height: 16),
            Text('Start a new cart?', style: AppText.heading(20)),
            const SizedBox(height: 8),
            Text(
              'Your cart has items from ${cart.restaurant?.name ?? 'another kitchen'}. Adding this will clear them.',
              textAlign: TextAlign.center,
              style: AppText.body(14, color: c.textSecondary, height: 1.5),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinePill(
                    label: 'Keep cart',
                    height: 50,
                    fontSize: 15,
                    onPressed: () => Navigator.pop(context, false),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: PrimaryButton(
                    label: 'New cart',
                    height: 50,
                    fontSize: 15,
                    onPressed: () => Navigator.pop(context, true),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  return ok ?? false;
}

/// Opens the dish detail bottom sheet. Returns true if something was added.
Future<bool> showDishSheet(BuildContext context, Restaurant restaurant, Dish dish) async {
  final added = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: .65),
    builder: (_) => _DishSheet(restaurant: restaurant, dish: dish),
  );
  return added ?? false;
}

class _DishSheet extends ConsumerStatefulWidget {
  const _DishSheet({required this.restaurant, required this.dish});
  final Restaurant restaurant;
  final Dish dish;

  @override
  ConsumerState<_DishSheet> createState() => _DishSheetState();
}

class _DishSheetState extends ConsumerState<_DishSheet> {
  late DishOption? _size = widget.dish.sizes.isEmpty ? null : widget.dish.sizes.first;
  final Set<String> _addons = {};
  final _note = TextEditingController();
  int _qty = 1;

  Dish get d => widget.dish;

  int get _total {
    final addons = d.addons.where((a) => _addons.contains(a.id)).fold(0, (t, a) => t + a.price);
    return (d.price + (_size?.price ?? 0) + addons) * _qty;
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    if (!await confirmNewCartIfNeeded(context, ref, d)) return;
    ref
        .read(cartProvider.notifier)
        .add(widget.restaurant, d, qty: _qty, size: _size, addons: d.addons.where((a) => _addons.contains(a.id)).toList(), note: _note.text.trim());
    HapticFeedback.mediumImpact();
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final restaurant = widget.restaurant;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: .92,
        minChildSize: .5,
        maxChildSize: .96,
        snap: true,
        builder: (context, scroll) => Container(
          decoration: BoxDecoration(
            color: c.sheet,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            border: Border(top: BorderSide(color: c.border)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              ListView(
                controller: scroll,
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 120),
                children: [
                  // Header art
                  SizedBox(
                    height: 210,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        const Positioned(top: -40, child: Glow(size: Size(360, 260), opacity: .4)),
                        Positioned(
                          top: 10,
                          child: Container(
                            width: 40,
                            height: 5,
                            decoration: BoxDecoration(color: c.dotInactive, borderRadius: BorderRadius.circular(5)),
                          ),
                        ),
                        FoodImage(d.image, size: 200, semanticLabel: d.name)
                            .animate()
                            .scale(begin: const Offset(.7, .7), duration: 600.ms, curve: Curves.easeOutBack)
                            .rotate(begin: -.05, end: 0, duration: 600.ms),
                        Positioned(
                          top: 14,
                          right: -4,
                          child: CircleIconButton(
                            icon: Icons.close_rounded,
                            tooltip: 'Close',
                            onPressed: () => Navigator.pop(context, false),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      if (d.spicy) const Tag('Spicy', color: Brand.dangerText),
                      if (d.bestseller) const Tag('Bestseller'),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: Text(d.name, style: AppText.heading(23, letterSpacing: -.3, height: 1.15))),
                      const SizedBox(width: 12),
                      Text(rs(d.price), style: AppText.heading(20, color: context.c.accent)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      RatingLabel(d.rating, size: 13),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          '(${d.ratingCount}) · ${restaurant.name}',
                          style: AppText.body(13, color: c.textSecondary),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(d.description, style: AppText.body(14, color: c.textSecondary, height: 1.5)),
                  if (d.sizes.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    Text('Size', style: AppText.heading(15, weight: FontWeight.w600)),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        for (var i = 0; i < d.sizes.length; i++) ...[
                          if (i > 0) const SizedBox(width: 8),
                          Expanded(
                            child: _SizeOption(
                              option: d.sizes[i],
                              selected: _size?.id == d.sizes[i].id,
                              onTap: () => setState(() => _size = d.sizes[i]),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                  if (d.addons.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text('Add-ons', style: AppText.heading(15, weight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    for (final a in d.addons)
                      InkWell(
                        onTap: () => setState(() => _addons.contains(a.id) ? _addons.remove(a.id) : _addons.add(a.id)),
                        child: SizedBox(
                          height: 48,
                          child: Row(
                            children: [
                              Expanded(
                                child: Text.rich(
                                  TextSpan(
                                    text: a.label,
                                    children: [
                                      TextSpan(
                                        text: '  + ${rs(a.price)}',
                                        style: TextStyle(color: c.textMuted),
                                      ),
                                    ],
                                  ),
                                  style: AppText.body(14),
                                ),
                              ),
                              YLSwitch(
                                value: _addons.contains(a.id),
                                label: a.label,
                                onChanged: (v) => setState(() => v ? _addons.add(a.id) : _addons.remove(a.id)),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                  const SizedBox(height: 12),
                  Container(
                    height: 48,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: c.surfaceAlt,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: c.border),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.edit_note_rounded, color: c.textMuted, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Semantics(
                            label: 'Special notes',
                            child: TextField(
                              controller: _note,
                              textCapitalization: TextCapitalization.sentences,
                              style: AppText.body(14),
                              decoration: InputDecoration.collapsed(
                                hintText: 'Special notes, e.g. less spicy',
                                hintStyle: AppText.body(14, color: c.textMuted),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              // Sticky bottom bar
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  padding: EdgeInsets.fromLTRB(16, 14, 16, 14 + (keyboard > 0 ? 0 : MediaQuery.paddingOf(context).bottom)),
                  decoration: BoxDecoration(
                    color: c.sheet,
                    border: Border(top: BorderSide(color: c.border)),
                  ),
                  child: Row(
                    children: [
                      QuantityStepper(value: _qty, onChanged: (v) => setState(() => _qty = v), itemName: d.name),
                      const SizedBox(width: 12),
                      Expanded(
                        child: PrimaryButton(
                          label: 'Add to cart',
                          spaceBetween: true,
                          fontSize: 16,
                          onPressed: _add,
                          trailing: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 250),
                            transitionBuilder: (child, a) => SlideTransition(
                              position: Tween(begin: const Offset(0, .6), end: Offset.zero).animate(a),
                              child: FadeTransition(opacity: a, child: child),
                            ),
                            child: Text(rs(_total), key: ValueKey(_total)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SizeOption extends StatelessWidget {
  const _SizeOption({required this.option, required this.selected, required this.onTap});
  final DishOption option;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final fg = selected ? Brand.onOrange : c.text;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      button: true,
      label: '${option.label}, ${option.price == 0 ? 'included' : 'plus ${rs(option.price)}'}',
      excludeSemantics: true,
      child: Pressable(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          height: 58,
          decoration: BoxDecoration(
            color: selected ? Brand.orange : c.surfaceAlt,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: selected ? Brand.orange : c.border),
            boxShadow: selected
                ? [BoxShadow(color: Brand.orange.withValues(alpha: .3), blurRadius: 20, offset: const Offset(0, 8))]
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                option.label,
                style: AppText.body(14, weight: FontWeight.w600, color: fg),
              ),
              const SizedBox(height: 2),
              Text(
                option.price == 0 ? 'Included' : '+ ${rs(option.price)}',
                style: AppText.body(11, color: fg.withValues(alpha: .8)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
