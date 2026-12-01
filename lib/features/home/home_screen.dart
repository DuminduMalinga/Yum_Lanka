import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smooth_page_indicator/smooth_page_indicator.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/cards.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/district_picker.dart';
import '../../data/mock_data.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../../state/auth_state.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  String _cat = 'all';

  List<Restaurant> _filter(List<Restaurant> all) => _cat == 'all' ? all : all.where((r) => r.categories.contains(_cat)).toList();

  void _openRestaurant(Restaurant r, String heroTag) => context.push(Routes.restaurant(r.id), extra: heroTag);

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final restaurants = ref.watch(restaurantsProvider);
    final cartCount = ref.watch(cartProvider.select((s) => s.count));
    final district = ref.watch(districtProvider);

    return Scaffold(
      body: Stack(
        children: [
          const Positioned(left: -70, top: -200, child: Glow(size: Size(520, 420))),
          SafeArea(
            bottom: false,
            child: RefreshIndicator(
              color: Brand.orange,
              backgroundColor: c.surface,
              onRefresh: () => ref.refresh(catalogProvider.future),
              child: CustomScrollView(
                slivers: [
                  // Top bar
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                      child: Row(
                        children: [
                          Expanded(
                            child: Semantics(
                              button: true,
                              label: 'Deliver to ${MockData.deliveryArea}. Change address',
                              excludeSemantics: true,
                              child: Pressable(
                                onTap: () => _showAddressSheet(context),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 44,
                                      height: 44,
                                      decoration: BoxDecoration(
                                        color: Brand.orange.withValues(alpha: .14),
                                        shape: BoxShape.circle,
                                      ),
                                      child: Icon(Icons.location_on_outlined, color: context.c.accent, size: 20),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text('Deliver to', style: AppText.body(12, color: c.textMuted)),
                                          const SizedBox(height: 2),
                                          Row(
                                            children: [
                                              Flexible(
                                                child: Text(
                                                  MockData.deliveryArea,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: AppText.body(15, weight: FontWeight.w600),
                                                ),
                                              ),
                                              Icon(Icons.keyboard_arrow_down_rounded, color: context.c.accent, size: 18),
                                            ],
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
                          CircleIconButton(
                            icon: Icons.notifications_none_rounded,
                            tooltip: 'Notifications',
                            onPressed: () => showYLSnack(context, 'You’re all caught up', icon: Icons.notifications_none_rounded),
                          ),
                          const SizedBox(width: 10),
                          CircleIconButton(
                            icon: Icons.shopping_bag_outlined,
                            tooltip: cartCount == 0 ? 'Cart, empty' : 'Cart, $cartCount items',
                            filled: true,
                            badge: cartCount > 0 ? CountBadge(cartCount) : null,
                            onPressed: () => context.push(Routes.cart),
                          ),
                        ],
                      ),
                    ),
                  ),
                  // Greeting
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Ayubowan, ${ref.watch(accountProvider).name.split(' ').first}', style: AppText.body(15, color: c.textSecondary)),
                          const SizedBox(height: 4),
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(text: 'Hungry for something '),
                                TextSpan(
                                  text: 'Lankan?',
                                  style: TextStyle(color: context.c.accent),
                                ),
                              ],
                            ),
                            style: AppText.heading(29, letterSpacing: -.6, height: 1.12),
                          ),
                        ].animate(interval: 60.ms).fadeIn(duration: 400.ms).slideY(begin: .3, end: 0),
                      ),
                    ),
                  ),
                  // Search
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
                      child: Row(
                        children: [
                          Expanded(
                            child: Container(
                              height: 52,
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              decoration: BoxDecoration(
                                color: c.surface,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: c.border),
                              ),
                              child: Row(
                                children: [
                                  Icon(Icons.search_rounded, color: c.textMuted, size: 20),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Semantics(
                                      label: 'Search restaurants and dishes',
                                      child: TextField(
                                        textInputAction: TextInputAction.search,
                                        onSubmitted: (q) =>
                                            context.push('${Routes.restaurants}?q=${Uri.encodeQueryComponent(q.trim())}'),
                                        style: AppText.body(15),
                                        decoration: InputDecoration.collapsed(
                                          hintText: 'Search kottu, hoppers, biryani…',
                                          hintStyle: AppText.body(15, color: c.textMuted),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Tooltip(
                            message: 'Filters',
                            child: Semantics(
                              button: true,
                              label: 'Filters',
                              excludeSemantics: true,
                              child: Pressable(
                                onTap: () => context.push('${Routes.restaurants}?filters=1'),
                                child: Container(
                                  width: 52,
                                  height: 52,
                                  decoration: BoxDecoration(
                                    color: c.surface,
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(color: c.border),
                                  ),
                                  child: Icon(Icons.tune_rounded, color: context.c.accent, size: 20),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  // District
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(20, 14, 20, 0),
                      child: Align(alignment: Alignment.centerLeft, child: DistrictPill()),
                    ),
                  ),
                  // Categories
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: 86 + 36,
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                        scrollDirection: Axis.horizontal,
                        itemCount: MockData.categories.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 10),
                        itemBuilder: (context, i) {
                          final cat = MockData.categories[i];
                          return CategoryChip(
                            category: cat,
                            selected: cat.id == _cat,
                            onTap: () => setState(() => _cat = cat.id),
                          ).animate(delay: (40 * i).ms).fadeIn(duration: 300.ms).slideX(begin: .3, end: 0);
                        },
                      ),
                    ),
                  ),
                  // Promo
                  const SliverToBoxAdapter(child: _PromoCarousel()),
                  // Featured
                  SliverToBoxAdapter(
                    child: _SectionTitle(
                      title: 'Featured kitchens',
                      action: 'See all',
                      onAction: () => context.push(Routes.restaurants),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: 176,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 350),
                        child: restaurants.when(
                          skipLoadingOnRefresh: false,
                          loading: () => const _FeaturedSkeleton(key: ValueKey('loading')),
                          error: (e, _) =>
                              _LoadError(key: const ValueKey('error'), onRetry: () => ref.invalidate(catalogProvider)),
                          data: (all) {
                            // The six best rated; the full list is below.
                            final list = ([..._filter(all)]..sort((a, b) => b.rating.compareTo(a.rating))).take(6).toList();
                            if (list.isEmpty) {
                              return Center(
                                key: const ValueKey('none'),
                                child: Text('No kitchens for this category yet', style: AppText.body(14, color: c.textSecondary)),
                              );
                            }
                            return ListView.separated(
                              key: ValueKey('featured-$_cat-$district'),
                              padding: const EdgeInsets.symmetric(horizontal: 20),
                              scrollDirection: Axis.horizontal,
                              itemCount: list.length,
                              separatorBuilder: (_, _) => const SizedBox(width: 12),
                              itemBuilder: (context, i) {
                                final tag = restaurantHeroTag(list[i].id, 'featured');
                                return FeaturedRestaurantCard(
                                      restaurant: list[i],
                                      heroTag: tag,
                                      onTap: () => _openRestaurant(list[i], tag),
                                    )
                                    .animate(delay: (70 * i).ms)
                                    .fadeIn(duration: 350.ms)
                                    .slideX(begin: .2, end: 0, curve: Curves.easeOut);
                              },
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                  // All kitchens
                  SliverToBoxAdapter(child: _SectionTitle(title: district == null ? 'All kitchens' : 'Kitchens in $district')),
                  ...restaurants.when(
                    skipLoadingOnRefresh: false,
                    loading: () => [
                      SliverList.separated(
                        itemCount: 3,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (_, _) => const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 20),
                          child: ShimmerBox(width: double.infinity, height: 112),
                        ),
                      ),
                    ],
                    error: (_, _) => const [SliverToBoxAdapter(child: SizedBox.shrink())],
                    data: (all) {
                      final list = _filter(all);
                      return [
                        SliverList.separated(
                          itemCount: list.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 12),
                          itemBuilder: (context, i) {
                            final tag = restaurantHeroTag(list[i].id, 'nearby');
                            return Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 20),
                              child: RestaurantListCard(
                                restaurant: list[i],
                                heroTag: tag,
                                onTap: () => _openRestaurant(list[i], tag),
                              ),
                            ).animate(delay: (60 * (i < 6 ? i : 0)).ms).fadeIn(duration: 350.ms).slideY(begin: .15, end: 0);
                          },
                        ),
                      ];
                    },
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 120)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showAddressSheet(BuildContext context) {
    final c = context.c;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Deliver to', style: AppText.heading(20, weight: FontWeight.w600)),
              const SizedBox(height: 14),
              for (final (icon, title, sub, selected) in [
                (Icons.home_outlined, 'Home', MockData.homeAddress, true),
                (Icons.work_outline_rounded, 'Work', '42 Dharmapala Mawatha, Colombo 07', false),
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: CardBox(
                    border: Border.all(color: selected ? Brand.orange : c.border, width: selected ? 1.5 : 1),
                    child: Row(
                      children: [
                        Icon(icon, color: context.c.accent),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(title, style: AppText.body(15, weight: FontWeight.w600)),
                              Text(sub, style: AppText.body(13, color: c.textSecondary)),
                            ],
                          ),
                        ),
                        if (selected) const Icon(Icons.check_circle_rounded, color: Brand.orange),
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

class CategoryChip extends StatelessWidget {
  const CategoryChip({super.key, required this.category, required this.selected, required this.onTap});
  final FoodCategory category;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      button: true,
      selected: selected,
      label: category.label,
      excludeSemantics: true,
      child: Pressable(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
          width: 74,
          height: 86,
          decoration: BoxDecoration(
            gradient: selected
                ? LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: Theme.of(context).brightness == Brightness.dark
                        ? const [Color(0xFF3A2414), Color(0xFF241812)]
                        : const [Color(0xFFFFE6D3), Color(0xFFFFF4EB)],
                  )
                : null,
            color: selected ? null : c.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: selected ? Brand.orange : c.border, width: selected ? 1.5 : 1),
            boxShadow: selected
                ? [BoxShadow(color: Brand.orange.withValues(alpha: .25), blurRadius: 22, offset: const Offset(0, 8))]
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedScale(
                scale: selected ? 1.1 : 1,
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOutBack,
                child: FoodImage(category.image, size: 38),
              ),
              const SizedBox(height: 6),
              Text(
                category.label,
                style: AppText.body(
                  12,
                  weight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? c.text : c.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 22, 12, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(title, style: AppText.heading(18, weight: FontWeight.w600)),
          ),
          if (action != null)
            TextButton(
              onPressed: onAction,
              child: Text(
                action!,
                style: AppText.body(14, weight: FontWeight.w600, color: context.c.accent),
              ),
            ),
        ],
      ),
    );
  }
}

class _FeaturedSkeleton extends StatelessWidget {
  const _FeaturedSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Loading kitchens',
      child: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        children: const [ShimmerBox(width: 214, height: 176), SizedBox(width: 12), ShimmerBox(width: 214, height: 176)],
      ),
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({super.key, required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: c.borderStrong),
        ),
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Couldn’t load kitchens', style: AppText.body(15, weight: FontWeight.w600)),
            const SizedBox(height: 6),
            Text('Check your connection and try again.', style: AppText.body(13, color: c.textSecondary)),
            const SizedBox(height: 12),
            OutlinePill(
              label: 'Retry',
              onPressed: onRetry,
              height: 40,
              color: context.c.accent,
              borderColor: Brand.orange,
              fontSize: 14,
            ),
          ],
        ),
      ),
    );
  }
}

class _Promo {
  const _Promo({
    required this.kicker,
    required this.title,
    required this.accent,
    required this.image,
    required this.restaurantId,
    this.sticker,
  });
  final String kicker;
  final String title;
  final String accent;
  final String image;
  final String restaurantId;
  final String? sticker;
}

// Promos point at restaurants in the sample catalog.
const _promos = [
  _Promo(
    kicker: 'Tonight only',
    title: 'Kottu Night',
    accent: 'Combo',
    image: FoodImages.kottu,
    restaurantId: 'little-paradise-anuradhapura',
    sticker: '20%',
  ),
  _Promo(kicker: 'Free delivery', title: 'Hoppers for', accent: 'breakfast', image: FoodImages.hoppers, restaurantId: 'saruketha-kurunegala'),
  _Promo(kicker: 'Use code YUM20', title: 'Something', accent: 'sweet', image: FoodImages.dessert, restaurantId: 'pedlars-inn-cafe'),
];

class _PromoCarousel extends StatefulWidget {
  const _PromoCarousel();

  @override
  State<_PromoCarousel> createState() => _PromoCarouselState();
}

class _PromoCarouselState extends State<_PromoCarousel> {
  final _controller = PageController(viewportFraction: 1);
  Timer? _auto;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _auto = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!_controller.hasClients) return;
      _controller.animateToPage(
        (_page + 1) % _promos.length,
        duration: const Duration(milliseconds: 600),
        curve: Curves.easeInOutCubic,
      );
    });
  }

  @override
  void dispose() {
    _auto?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      children: [
        SizedBox(
          height: 132,
          child: PageView.builder(
            controller: _controller,
            itemCount: _promos.length,
            onPageChanged: (i) => _page = i,
            itemBuilder: (context, i) {
              final p = _promos[i];
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: dark ? const [Color(0xFF2A1A10), Color(0xFF1A1513)] : const [Color(0xFFFFE9D8), Color(0xFFFFF8F2)],
                    ),
                    border: Border.all(color: Brand.orange.withValues(alpha: .25)),
                  ),
                  child: Stack(
                    children: [
                      const Positioned(right: -80, top: -60, child: Glow(size: Size(260, 260), opacity: .45)),
                      Positioned(
                        right: -26,
                        top: -14,
                        child: FoodImage(
                          p.image,
                          size: 168,
                        ).animate(onPlay: (ctl) => ctl.repeat()).rotate(begin: 0, end: 1, duration: 40.seconds),
                      ),
                      if (p.sticker != null)
                        Positioned(
                          right: 120,
                          top: 14,
                          child: Transform.rotate(
                            angle: -.17,
                            child: Container(
                              width: 54,
                              height: 54,
                              decoration: const BoxDecoration(color: Color(0xFFF6EFE9), shape: BoxShape.circle),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    p.sticker!,
                                    style: AppText.heading(16, weight: FontWeight.w800, color: Brand.onOrange, height: 1),
                                  ),
                                  Text('OFF', style: AppText.heading(10, color: Brand.onOrange, height: 1)),
                                ],
                              ),
                            ),
                          ).animate(onPlay: (ctl) => ctl.repeat(reverse: true)).scaleXY(begin: 1, end: 1.06, duration: 900.ms),
                        ),
                      Positioned(
                        left: 18,
                        top: 16,
                        bottom: 16,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.local_fire_department_rounded, size: 14, color: Brand.orange),
                                const SizedBox(width: 6),
                                Text(
                                  p.kicker,
                                  style: AppText.body(12, weight: FontWeight.w600, color: context.c.accent),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.topLeft,
                                child: Text.rich(
                                  TextSpan(
                                    children: [
                                      TextSpan(text: '${p.title}\n'),
                                      TextSpan(
                                        text: p.accent,
                                        style: TextStyle(color: context.c.accent),
                                      ),
                                    ],
                                  ),
                                  style: AppText.heading(20, color: c.text, height: 1.1),
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            const Spacer(),
                            Semantics(
                              button: true,
                              label: 'Order now from ${p.title} ${p.accent}',
                              excludeSemantics: true,
                              child: Pressable(
                                onTap: () => context.push(Routes.restaurant(p.restaurantId)),
                                child: Container(
                                  height: 34,
                                  padding: const EdgeInsets.symmetric(horizontal: 16),
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(color: Brand.orange, borderRadius: BorderRadius.circular(999)),
                                  child: Text(
                                    'Order now',
                                    style: AppText.body(13, weight: FontWeight.w700, color: Brand.onOrange),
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
              );
            },
          ),
        ),
        const SizedBox(height: 10),
        SmoothPageIndicator(
          controller: _controller,
          count: _promos.length,
          effect: ExpandingDotsEffect(
            dotWidth: 6,
            dotHeight: 6,
            expansionFactor: 3.3,
            spacing: 6,
            activeDotColor: Brand.orange,
            dotColor: c.dotInactive,
          ),
        ),
      ],
    );
  }
}
