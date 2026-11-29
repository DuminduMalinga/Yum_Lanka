import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/cards.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/district_picker.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';

enum _Sort { rating, time, price }

class _Filters {
  const _Filters({this.cuisines = const {}, this.minRating4 = false, this.freeDelivery = false});
  final Set<String> cuisines;
  final bool minRating4;
  final bool freeDelivery;

  int get count => cuisines.length + (minRating4 ? 1 : 0) + (freeDelivery ? 1 : 0);
  bool get isEmpty => count == 0;
}

class RestaurantsScreen extends ConsumerStatefulWidget {
  const RestaurantsScreen({super.key, this.initialQuery = '', this.initialCategory = 'all', this.openFilters = false});
  final String initialQuery;
  final String initialCategory;
  final bool openFilters;

  @override
  ConsumerState<RestaurantsScreen> createState() => _RestaurantsScreenState();
}

class _RestaurantsScreenState extends ConsumerState<RestaurantsScreen> {
  _Sort _sort = _Sort.rating;
  _Filters _filters = const _Filters();
  late final _query = TextEditingController(text: widget.initialQuery);

  @override
  void initState() {
    super.initState();
    if (widget.openFilters) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openFilters());
    }
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  List<Restaurant> _apply(List<Restaurant> all, List<Dish> dishes) {
    final q = _query.text.trim().toLowerCase();
    final dishMatches = q.isEmpty
        ? <String>{}
        : dishes.where((d) => d.name.toLowerCase().contains(q)).map((d) => d.restaurantId).toSet();
    final list = all.where((r) {
      if (widget.initialCategory != 'all' && !r.categories.contains(widget.initialCategory)) return false;
      if (q.isNotEmpty &&
          !r.name.toLowerCase().contains(q) &&
          !r.cuisine.toLowerCase().contains(q) &&
          !dishMatches.contains(r.id)) {
        return false;
      }
      if (_filters.cuisines.isNotEmpty && !_filters.cuisines.any(r.cuisines.contains)) return false;
      if (_filters.minRating4 && r.rating < 4.0) return false;
      if (_filters.freeDelivery && !r.freeDelivery) return false;
      return true;
    }).toList();
    list.sort(
      (a, b) => switch (_sort) {
        _Sort.rating => b.rating.compareTo(a.rating),
        _Sort.time => a.etaMinutes.compareTo(b.etaMinutes),
        _Sort.price => a.priceLevel.compareTo(b.priceLevel),
      },
    );
    return list;
  }

  Future<void> _openFilters() async {
    final result = await showModalBottomSheet<_Filters>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _FilterSheet(initial: _filters),
    );
    if (result != null) setState(() => _filters = result);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final async = ref.watch(restaurantsProvider);
    final dishes = ref.watch(catalogProvider).value?.dishes ?? const <Dish>[];
    final district = ref.watch(districtProvider);
    return Scaffold(
      body: Stack(
        children: [
          const Positioned(right: -200, top: -180, child: Glow(size: Size(480, 380), opacity: .22)),
          SafeArea(
            bottom: false,
            child: Column(
              children: [
                ScreenHeader(
                  title: 'Restaurants',
                  subtitle: district ?? allDistrictsLabel,
                  onBack: () => context.canPop() ? context.pop() : context.go(Routes.home),
                  trailing: CircleIconButton(
                    icon: Icons.tune_rounded,
                    tooltip: _filters.isEmpty ? 'Filters' : 'Filters, ${_filters.count} on',
                    filled: true,
                    badge: _filters.isEmpty ? null : CountBadge(_filters.count),
                    onPressed: _openFilters,
                  ),
                ),
                // Search
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                  child: Container(
                    height: 48,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: c.border),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.search_rounded, size: 20, color: c.textMuted),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Semantics(
                            label: 'Search restaurants and dishes',
                            child: TextField(
                              controller: _query,
                              onChanged: (_) => setState(() {}),
                              textInputAction: TextInputAction.search,
                              style: AppText.body(15),
                              decoration: InputDecoration.collapsed(
                                hintText: 'Search kitchens or dishes',
                                hintStyle: AppText.body(15, color: c.textMuted),
                              ),
                            ),
                          ),
                        ),
                        if (_query.text.isNotEmpty)
                          IconButton(
                            tooltip: 'Clear search',
                            onPressed: () => setState(_query.clear),
                            icon: Icon(Icons.close_rounded, size: 18, color: c.textSecondary),
                          ),
                      ],
                    ),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 12, 20, 0),
                  child: Align(alignment: Alignment.centerLeft, child: DistrictPill()),
                ),
                // Sort chips
                SizedBox(
                  height: 60,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                    scrollDirection: Axis.horizontal,
                    children: [
                      Center(
                        child: Text('Sort', style: AppText.body(13, color: c.textMuted)),
                      ),
                      const SizedBox(width: 10),
                      for (final (s, label) in [
                        (_Sort.rating, 'Rating'),
                        (_Sort.time, 'Delivery time'),
                        (_Sort.price, 'Price'),
                      ]) ...[
                        _SortChip(label: label, selected: _sort == s, onTap: () => setState(() => _sort = s)),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ),
                Expanded(
                  child: async.when(
                    skipLoadingOnRefresh: false,
                    loading: () => ListView.separated(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                      itemCount: 5,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (_, _) => const ShimmerBox(width: double.infinity, height: 112),
                    ),
                    error: (_, _) => Center(
                      child: EmptyState(
                        icon: Icons.wifi_off_rounded,
                        title: 'Couldn’t load kitchens',
                        message: 'Check your connection and try again.',
                        actionLabel: 'Retry',
                        onAction: () => ref.invalidate(catalogProvider),
                      ),
                    ),
                    data: (all) {
                      final list = _apply(all, dishes);
                      if (list.isEmpty) {
                        return SingleChildScrollView(
                          padding: const EdgeInsets.only(top: 40),
                          child: EmptyState(
                            icon: Icons.search_off_rounded,
                            title: 'No restaurants found',
                            message: 'Try removing a filter or choosing another district.',
                            actionLabel: 'Clear filters',
                            onAction: () => setState(() {
                              _filters = const _Filters();
                              _query.clear();
                            }),
                          ),
                        ).animate().fadeIn();
                      }
                      return ListView.separated(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
                        itemCount: list.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (context, i) {
                          final r = list[i];
                          final tag = restaurantHeroTag(r.id, 'listing');
                          return RestaurantListCard(
                            key: ValueKey(r.id),
                            restaurant: r,
                            heroTag: tag,
                            onTap: () => context.push(Routes.restaurant(r.id), extra: tag),
                          ).animate(delay: (50 * i).ms).fadeIn(duration: 300.ms).slideY(begin: .12, end: 0);
                        },
                      );
                    },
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

class _SortChip extends StatelessWidget {
  const _SortChip({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      button: true,
      selected: selected,
      label: 'Sort by $label',
      excludeSemantics: true,
      child: Pressable(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? c.text : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: selected ? c.text : c.borderStrong),
          ),
          child: Text(
            label,
            style: AppText.body(
              13,
              weight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? c.background : c.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _FilterSheet extends ConsumerStatefulWidget {
  const _FilterSheet({required this.initial});
  final _Filters initial;

  @override
  ConsumerState<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends ConsumerState<_FilterSheet> {
  late Set<String> _cuisines = {...widget.initial.cuisines};
  late bool _rating = widget.initial.minRating4;
  late bool _free = widget.initial.freeDelivery;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final catalog = ref.watch(catalogProvider).value;
    final cuisines = {for (final r in catalog?.restaurants ?? const <Restaurant>[]) ...r.cuisines}.toList()..sort();
    return Container(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + MediaQuery.paddingOf(context).bottom),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        border: Border(top: BorderSide(color: c.border)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 5,
              decoration: BoxDecoration(color: c.dotInactive, borderRadius: BorderRadius.circular(5)),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text('Filters', style: AppText.heading(20, weight: FontWeight.w600)),
              ),
              TextButton(
                onPressed: () => setState(() {
                  _cuisines = {};
                  _rating = false;
                  _free = false;
                }),
                child: Text(
                  'Reset',
                  style: AppText.body(14, weight: FontWeight.w600, color: context.c.accent),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Cuisine',
            style: AppText.body(14, weight: FontWeight.w600, color: c.textSecondary),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final cuisine in cuisines)
                _CuisineChip(
                  label: cuisine,
                  selected: _cuisines.contains(cuisine),
                  onTap: () => setState(() => _cuisines.contains(cuisine) ? _cuisines.remove(cuisine) : _cuisines.add(cuisine)),
                ),
            ],
          ),
          const SizedBox(height: 18),
          _ToggleRow(label: 'Rated 4.0+', value: _rating, onChanged: (v) => setState(() => _rating = v)),
          _ToggleRow(label: 'Free delivery', value: _free, onChanged: (v) => setState(() => _free = v)),
          const SizedBox(height: 14),
          PrimaryButton(
            label: 'Show results',
            height: 56,
            fontSize: 16,
            onPressed: () => Navigator.pop(context, _Filters(cuisines: _cuisines, minRating4: _rating, freeDelivery: _free)),
          ),
        ],
      ),
    );
  }
}

class _CuisineChip extends StatelessWidget {
  const _CuisineChip({required this.label, required this.selected, required this.onTap});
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
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: selected ? Brand.orange.withValues(alpha: .14) : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: selected ? Brand.orange : c.borderStrong, width: selected ? 1.5 : 1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedSize(
                duration: const Duration(milliseconds: 200),
                child: selected
                    ? Padding(
                        padding: EdgeInsets.only(right: 6),
                        child: Icon(Icons.check_rounded, size: 16, color: context.c.accent),
                      )
                    : const SizedBox.shrink(),
              ),
              Text(
                label,
                style: AppText.body(
                  14,
                  weight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: selected ? Brand.peach : c.text,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ToggleRow extends StatelessWidget {
  const _ToggleRow({required this.label, required this.value, required this.onChanged});
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      child: Container(
        height: 56,
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: context.c.border)),
        ),
        child: Row(
          children: [
            Expanded(child: Text(label, style: AppText.body(15))),
            YLSwitch(value: value, onChanged: onChanged, label: label),
          ],
        ),
      ),
    );
  }
}
