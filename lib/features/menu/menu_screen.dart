import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/cards.dart';
import '../../core/widgets/common.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../dish/dish_sheet.dart';

/// Resolves the restaurant from the catalog, covering loading, failure and unknown ids.
class MenuScreen extends ConsumerWidget {
  const MenuScreen({super.key, required this.restaurantId, this.heroTag});
  final String restaurantId;
  final String? heroTag;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(catalogProvider)
        .when(
          skipLoadingOnRefresh: false,
          loading: () => const _MenuMessage(child: CircularProgressIndicator(color: Brand.orange)),
          error: (_, _) => _MenuMessage(
            child: EmptyState(
              icon: Icons.wifi_off_rounded,
              title: 'Couldn’t load the menu',
              message: 'Check your connection and try again.',
              actionLabel: 'Retry',
              onAction: () => ref.invalidate(catalogProvider),
            ),
          ),
          data: (catalog) {
            final restaurant = catalog.restaurant(restaurantId);
            if (restaurant == null) {
              return _MenuMessage(
                child: EmptyState(
                  icon: Icons.storefront_outlined,
                  title: 'Restaurant not found',
                  message: 'It may no longer be listed.',
                  actionLabel: 'Back to home',
                  onAction: () => context.go(Routes.home),
                ),
              );
            }
            return _MenuBody(
              // A reloaded catalog rebuilds the page with the new menu.
              key: ObjectKey(catalog),
              restaurant: restaurant,
              menu: catalog.menuFor(restaurant.id),
              heroTag: heroTag,
            );
          },
        );
  }
}

class _MenuMessage extends StatelessWidget {
  const _MenuMessage({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            Center(child: SingleChildScrollView(child: child)),
            Positioned(
              top: 6,
              left: 16,
              child: CircleIconButton(
                icon: Icons.arrow_back_rounded,
                tooltip: 'Back',
                onPressed: () => context.canPop() ? context.pop() : context.go(Routes.home),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MenuBody extends ConsumerStatefulWidget {
  const _MenuBody({super.key, required this.restaurant, required this.menu, this.heroTag});
  final Restaurant restaurant;
  final List<Dish> menu;
  final String? heroTag;

  @override
  ConsumerState<_MenuBody> createState() => _MenuBodyState();
}

class _MenuBodyState extends ConsumerState<_MenuBody> {
  static const _expanded = 330.0;
  static const _tabsHeight = 60.0;

  final _scroll = ScrollController();
  Restaurant get _r => widget.restaurant;
  late final List<(String, List<Dish>)> _sections = _buildSections();
  late final _keys = [for (final _ in _sections) GlobalKey()];
  final _tabsScroll = ScrollController();
  int _active = 0;
  bool _jumping = false;

  List<(String, List<Dish>)> _buildSections() {
    final menu = widget.menu;
    final popular = menu.where((d) => d.bestseller).toList();
    final names = <String>[];
    for (final d in menu) {
      if (!names.contains(d.section)) names.add(d.section);
    }
    return [if (popular.isNotEmpty) ('Popular', popular), for (final n in names) (n, menu.where((d) => d.section == n).toList())];
  }

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.dispose();
    _tabsScroll.dispose();
    super.dispose();
  }

  double get _pinned => kToolbarHeight + MediaQuery.paddingOf(context).top + _tabsHeight;

  double? _offsetOf(int i) {
    final ro = _keys[i].currentContext?.findRenderObject();
    if (ro == null) return null;
    return RenderAbstractViewport.of(ro).getOffsetToReveal(ro, 0).offset - _pinned;
  }

  void _onScroll() {
    if (_jumping || _sections.isEmpty) return;
    var active = 0;
    for (var i = 0; i < _sections.length; i++) {
      final o = _offsetOf(i);
      if (o != null && _scroll.offset >= o - 8) active = i;
    }
    if (_scroll.position.maxScrollExtent > 0 && _scroll.offset >= _scroll.position.maxScrollExtent - 4) {
      active = _sections.length - 1;
    }
    if (active != _active) _setActive(active);
  }

  void _setActive(int i) {
    setState(() => _active = i);
    // Keep the active tab in view.
    if (_tabsScroll.hasClients) {
      final target = (i * 110.0 - 60).clamp(0.0, _tabsScroll.position.maxScrollExtent);
      _tabsScroll.animateTo(target, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
    }
  }

  Future<void> _jumpTo(int i) async {
    final o = _offsetOf(i);
    if (o == null) return;
    _setActive(i);
    _jumping = true;
    await _scroll.animateTo(
      o.clamp(0.0, _scroll.position.maxScrollExtent),
      duration: const Duration(milliseconds: 500),
      curve: Curves.easeInOutCubic,
    );
    _jumping = false;
  }

  Future<void> _quickAdd(Dish d) async {
    if (d.sizes.length > 1 || d.addons.isNotEmpty) {
      await showDishSheet(context, _r, d);
      return;
    }
    if (!await confirmNewCartIfNeeded(context, ref, d)) return;
    ref.read(cartProvider.notifier).add(_r, d, size: d.sizes.isEmpty ? null : d.sizes.first);
    if (mounted) showYLSnack(context, '${d.name} added to cart');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final fav = ref.watch(favoritesProvider).contains(_r.id);
    final cart = ref.watch(cartProvider);
    final showCartBar = !cart.isEmpty && cart.restaurantId == _r.id;
    final heroTag = widget.heroTag ?? restaurantHeroTag(_r.id, 'menu');

    return Scaffold(
      body: Stack(
        children: [
          CustomScrollView(
            controller: _scroll,
            slivers: [
              SliverAppBar(
                pinned: true,
                stretch: true,
                expandedHeight: _expanded,
                backgroundColor: c.background,
                surfaceTintColor: Colors.transparent,
                automaticallyImplyLeading: false,
                titleSpacing: 20,
                title: _CollapsingTitle(controller: _scroll, threshold: _expanded - 120, title: _r.name),
                leading: null,
                flexibleSpace: FlexibleSpaceBar(
                  collapseMode: CollapseMode.parallax,
                  stretchModes: const [StretchMode.zoomBackground],
                  background: _Header(restaurant: _r, heroTag: heroTag),
                ),
              ),
              SliverPersistentHeader(
                pinned: true,
                delegate: _TabsHeader(
                  height: _tabsHeight,
                  color: c.background,
                  child: ListView.separated(
                    controller: _tabsScroll,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    scrollDirection: Axis.horizontal,
                    itemCount: _sections.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, i) =>
                        _SectionTab(label: _sections[i].$1, selected: i == _active, onTap: () => _jumpTo(i)),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_sections.isEmpty)
                        const Padding(
                          padding: EdgeInsets.only(top: 32),
                          child: EmptyState(
                            icon: Icons.restaurant_menu_rounded,
                            title: 'No dishes yet',
                            message: 'This kitchen hasn’t added its menu.',
                          ),
                        ),
                      for (var s = 0; s < _sections.length; s++)
                        Column(
                          key: _keys[s],
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: EdgeInsets.only(top: s == 0 ? 4 : 18, bottom: 10),
                              child: Text(
                                s == 0 && _sections[s].$1 == 'Popular' ? 'Popular right now' : _sections[s].$1,
                                style: AppText.heading(17, weight: FontWeight.w600),
                              ),
                            ),
                            for (var i = 0; i < _sections[s].$2.length; i++)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: DishTile(
                                  dish: _sections[s].$2[i],
                                  onTap: () => showDishSheet(context, _r, _sections[s].$2[i]),
                                  onAdd: () => _quickAdd(_sections[s].$2[i]),
                                ).animate(delay: (s == 0 ? 60 * i : 0).ms).fadeIn(duration: 300.ms).slideY(begin: .1, end: 0),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(child: SizedBox(height: showCartBar ? 130 : 40)),
            ],
          ),
          // Floating top buttons (stay above the collapsing header).
          Positioned(
            top: MediaQuery.paddingOf(context).top + 6,
            left: 16,
            right: 16,
            child: Row(
              children: [
                CircleIconButton(
                  icon: Icons.arrow_back_rounded,
                  tooltip: 'Back',
                  translucent: true,
                  onPressed: () => context.canPop() ? context.pop() : context.go(Routes.home),
                ),
                const Spacer(),
                CircleIconButton(
                  icon: Icons.search_rounded,
                  tooltip: 'Search menu',
                  translucent: true,
                  onPressed: () => _searchMenu(context),
                ),
                const SizedBox(width: 10),
                Container(
                  decoration: BoxDecoration(
                    color: c.background.withValues(alpha: .8),
                    shape: BoxShape.circle,
                    border: Border.all(color: c.border),
                  ),
                  child: HeartButton(
                    active: fav,
                    name: _r.name,
                    onToggle: () => ref.read(favoritesProvider.notifier).toggle(_r.id),
                  ),
                ),
              ],
            ),
          ),
          // View cart bar
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: IgnorePointer(
              ignoring: !showCartBar,
              child: AnimatedSlide(
                offset: showCartBar ? Offset.zero : const Offset(0, 1.4),
                duration: const Duration(milliseconds: 420),
                curve: Curves.easeOutBack,
                child: Container(
                  padding: EdgeInsets.fromLTRB(16, 30, 16, 16 + MediaQuery.paddingOf(context).bottom),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [c.background.withValues(alpha: 0), c.background],
                      stops: const [0, .45],
                    ),
                  ),
                  child: _ViewCartBar(count: cart.count, total: cart.subtotal),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _searchMenu(BuildContext context) {
    final all = widget.menu;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (sheetContext) {
        var q = '';
        return StatefulBuilder(
          builder: (context, setSheet) {
            final c = context.c;
            final results = all.where((d) => d.name.toLowerCase().contains(q.toLowerCase())).toList();
            return Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
              child: SizedBox(
                height: MediaQuery.sizeOf(context).height * .7,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Container(
                        height: 50,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: c.surfaceAlt,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: c.border),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.search_rounded, color: c.textMuted, size: 20),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Semantics(
                                label: 'Search ${_r.name} menu',
                                child: TextField(
                                  autofocus: true,
                                  onChanged: (v) => setSheet(() => q = v),
                                  style: AppText.body(15),
                                  decoration: InputDecoration.collapsed(
                                    hintText: 'Search this menu',
                                    hintStyle: AppText.body(15, color: c.textMuted),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: results.isEmpty
                          ? Center(
                              child: Text('No dishes match “$q”', style: AppText.body(14, color: c.textSecondary)),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.all(20),
                              itemCount: results.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 10),
                              itemBuilder: (_, i) => DishTile(
                                dish: results[i],
                                onTap: () {
                                  Navigator.pop(sheetContext);
                                  showDishSheet(this.context, _r, results[i]);
                                },
                                onAdd: () {
                                  Navigator.pop(sheetContext);
                                  _quickAdd(results[i]);
                                },
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.restaurant, required this.heroTag});
  final Restaurant restaurant;
  final String heroTag;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final r = restaurant;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      children: [
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          bottom: 60,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0, .24),
                radius: .9,
                colors: dark
                    ? [const Color(0xFF5A2A0C), const Color(0xFF26150C), c.background]
                    : [const Color(0xFFFFD2AE), const Color(0xFFFFEBDC), c.background],
                stops: const [0, .45, .8],
              ),
            ),
            child: OverflowBox(
              maxHeight: 400,
              alignment: const Alignment(0, .1),
              child: Hero(
                tag: heroTag,
                child: FoodImage(r.image, size: 300, semanticLabel: '${r.name} signature dish'),
              ),
            ),
          ),
        ),
        // Info card
        Positioned(
          left: 16,
          right: 16,
          bottom: 0,
          child: Container(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            decoration: BoxDecoration(
              color: c.surface.withValues(alpha: .97),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: c.border),
              boxShadow: const [BoxShadow(color: Color(0x73000000), blurRadius: 40, offset: Offset(0, 20))],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(r.name, style: AppText.heading(22, letterSpacing: -.3)),
                          const SizedBox(height: 2),
                          Text('${r.cuisine} · ${r.area}', style: AppText.body(13, color: c.textSecondary)),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: Brand.star.withValues(alpha: .14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: RatingLabel(r.rating, size: 14),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    _Stat(r.reviewsLabel, 'reviews', first: true),
                    _Stat(r.etaRange, 'minutes'),
                    _Stat(r.freeDelivery ? 'Free' : rs(r.deliveryFee), 'delivery'),
                    _Stat(rs(r.minOrder), 'min. order'),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.value, this.label, {this.first = false});
  final String value;
  final String label;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Expanded(
      child: Container(
        decoration: BoxDecoration(
          border: first ? null : Border(left: BorderSide(color: c.border)),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: AppText.body(14, weight: FontWeight.w600),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 2),
            Text(label, style: AppText.body(11, color: c.textMuted)),
          ],
        ),
      ),
    );
  }
}

/// Shows the restaurant name in the toolbar once the header has collapsed.
class _CollapsingTitle extends StatelessWidget {
  const _CollapsingTitle({required this.controller, required this.threshold, required this.title});
  final ScrollController controller;
  final double threshold;
  final String title;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final show = controller.hasClients && controller.offset > threshold;
        return AnimatedOpacity(
          opacity: show ? 1 : 0,
          duration: const Duration(milliseconds: 200),
          child: Padding(
            padding: const EdgeInsets.only(left: 52, right: 100),
            child: Text(
              title,
              style: AppText.heading(17, weight: FontWeight.w600),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        );
      },
    );
  }
}

class _TabsHeader extends SliverPersistentHeaderDelegate {
  _TabsHeader({required this.height, required this.color, required this.child});
  final double height;
  final Color color;
  final Widget child;

  @override
  double get minExtent => height;
  @override
  double get maxExtent => height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: color,
        boxShadow: overlapsContent ? const [BoxShadow(color: Color(0x40000000), blurRadius: 12, offset: Offset(0, 6))] : null,
      ),
      child: child,
    );
  }

  @override
  bool shouldRebuild(_TabsHeader old) => old.child != child || old.color != color;
}

class _SectionTab extends StatelessWidget {
  const _SectionTab({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: Pressable(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? Brand.orange : c.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: selected ? Brand.orange : c.borderStrong),
          ),
          child: Text(
            label,
            style: AppText.body(
              14,
              weight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? Brand.onOrange : c.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _ViewCartBar extends StatelessWidget {
  const _ViewCartBar({required this.count, required this.total});
  final int count;
  final int total;

  @override
  Widget build(BuildContext context) {
    return PrimaryButton(
      label: 'View cart · $count ${count == 1 ? 'item' : 'items'}',
      icon: Icons.shopping_bag_outlined,
      height: 62,
      fontSize: 16,
      spaceBetween: true,
      onPressed: () => context.push(Routes.cart),
      trailing: Container(
        height: 46,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: const Color(0x24140A04), borderRadius: BorderRadius.circular(999)),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          transitionBuilder: (child, a) => ScaleTransition(scale: a, child: child),
          child: Text(
            rs(total),
            key: ValueKey(total),
            style: AppText.body(15, weight: FontWeight.w700, color: Brand.onOrange),
          ),
        ),
      ),
    );
  }
}
