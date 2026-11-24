import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shimmer/shimmer.dart';

import '../../data/models.dart';
import '../../state/app_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import 'common.dart';

String restaurantHeroTag(String id, [String scope = 'list']) => 'restaurant-image-$scope-$id';

/// Horizontal "Featured kitchens" card on Home.
class FeaturedRestaurantCard extends StatelessWidget {
  const FeaturedRestaurantCard({super.key, required this.restaurant, required this.onTap, required this.heroTag});
  final Restaurant restaurant;
  final VoidCallback onTap;
  final String heroTag;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final r = restaurant;
    return Semantics(
      button: true,
      label: '${r.name}, rated ${r.rating}, ${r.etaLabel}',
      child: Pressable(
        onTap: onTap,
        child: Container(
          width: 214,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: c.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 96,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: RadialGradient(
                            center: const Alignment(0, .4),
                            radius: .7,
                            colors: [Brand.orange.withValues(alpha: .28), Brand.orange.withValues(alpha: 0)],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 6,
                      child: Center(
                        child: Hero(tag: heroTag, child: FoodImage(r.image, size: 120)),
                      ),
                    ),
                    if (r.badge != null)
                      Positioned(
                        top: 10,
                        left: 10,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(color: const Color(0xBF0E0B0A), borderRadius: BorderRadius.circular(8)),
                          child: Text(
                            r.badge!,
                            style: AppText.body(11, weight: FontWeight.w600, color: const Color(0xFFF6EFE9)),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      r.name,
                      style: AppText.body(15, weight: FontWeight.w600),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    DefaultTextStyle(
                      style: AppText.body(12, color: c.textSecondary),
                      child: Row(
                        children: [
                          RatingLabel(r.rating),
                          const SizedBox(width: 10),
                          Text(r.etaLabel),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(r.freeDelivery ? 'Free delivery' : rs(r.deliveryFee), overflow: TextOverflow.ellipsis),
                          ),
                        ],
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
  }
}

/// Full-width restaurant row used on listings and Home "Nearby".
class RestaurantListCard extends ConsumerWidget {
  const RestaurantListCard({super.key, required this.restaurant, required this.onTap, required this.heroTag});
  final Restaurant restaurant;
  final VoidCallback onTap;
  final String heroTag;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final r = restaurant;
    final fav = ref.watch(favoritesProvider).contains(r.id);
    return Stack(
      children: [
        Semantics(
          button: true,
          label: '${r.name}, ${r.cuisine}, rated ${r.rating}, ${r.etaLabel}',
          child: Pressable(
            onTap: onTap,
            scale: .98,
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: c.border),
              ),
              child: Row(
                children: [
                  Hero(tag: heroTag, child: DishThumb(r.image, size: 92)),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(right: 36),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            r.name,
                            style: AppText.body(16, weight: FontWeight.w600),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 5),
                          Text(r.cuisine, style: AppText.body(13, color: c.textSecondary)),
                          const SizedBox(height: 7),
                          DefaultTextStyle(
                            style: AppText.body(12, color: c.textSecondary),
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                RatingLabel(r.rating),
                                Text('${r.etaRange} min'),
                                Text(
                                  r.freeDelivery ? 'Free delivery' : '${rs(r.deliveryFee)} delivery',
                                  style: r.freeDelivery ? AppText.body(12, weight: FontWeight.w600, color: Brand.success) : null,
                                ),
                              ],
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
        ),
        Positioned(
          top: 8,
          right: 8,
          child: HeartButton(active: fav, name: r.name, onToggle: () => ref.read(favoritesProvider.notifier).toggle(r.id)),
        ),
      ],
    );
  }
}

/// Menu dish row with a quick-add button.
class DishTile extends StatelessWidget {
  const DishTile({super.key, required this.dish, required this.onTap, required this.onAdd});
  final Dish dish;
  final VoidCallback onTap;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              button: true,
              label: '${dish.name}, ${rs(dish.price)}. Open details',
              excludeSemantics: true,
              child: Pressable(
                onTap: onTap,
                scale: .98,
                child: Row(
                  children: [
                    DishThumb(dish.image),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  dish.name,
                                  style: AppText.body(15, weight: FontWeight.w600),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (dish.spicy) ...[
                                const SizedBox(width: 6),
                                const Tag('SPICY', color: Brand.dangerText, small: true),
                              ],
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            dish.description,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.body(12, color: c.textSecondary, height: 1.4),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            rs(dish.price),
                            style: AppText.body(15, weight: FontWeight.w700, color: context.c.accent),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Align(
            alignment: Alignment.bottomCenter,
            child: Tooltip(
              message: 'Add ${dish.name}',
              child: Semantics(
                button: true,
                label: 'Add ${dish.name}',
                excludeSemantics: true,
                child: Pressable(
                  onTap: onAdd,
                  scale: .85,
                  haptic: true,
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: Brand.orange,
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(color: Brand.orange.withValues(alpha: .3), blurRadius: 16, offset: const Offset(0, 6)),
                      ],
                    ),
                    child: const Icon(Icons.add_rounded, color: Brand.onOrange),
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

/// Shimmering placeholder block.
class ShimmerBox extends StatelessWidget {
  const ShimmerBox({super.key, required this.width, required this.height, this.radius = 22});
  final double width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Shimmer.fromColors(
      baseColor: c.surface,
      highlightColor: c.surfaceRaised,
      period: const Duration(milliseconds: 1400),
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(radius)),
      ),
    );
  }
}
