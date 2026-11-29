import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/cards.dart';
import '../../core/widgets/common.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';

class FavoritesScreen extends ConsumerStatefulWidget {
  const FavoritesScreen({super.key});

  @override
  ConsumerState<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends ConsumerState<FavoritesScreen> {
  final Set<String> _removing = {};

  Future<void> _remove(Restaurant r) async {
    setState(() => _removing.add(r.id));
    await Future<void>.delayed(const Duration(milliseconds: 280));
    if (!mounted) return;
    ref.read(favoritesProvider.notifier).remove(r.id);
    setState(() => _removing.remove(r.id));
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text('${r.name} removed from favorites'),
        action: SnackBarAction(
          label: 'Undo',
          textColor: context.c.accent,
          onPressed: () => ref.read(favoritesProvider.notifier).toggle(r.id),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final catalog = ref.watch(catalogProvider);
    // Ids the catalog doesn't know are kept in storage but not shown.
    final favs = [
      for (final id in ref.watch(favoritesProvider)) ?catalog.value?.restaurant(id),
    ];

    return Scaffold(
      body: Stack(
        children: [
          const Positioned(right: -200, top: -190, child: Glow(size: Size(480, 380), opacity: .22)),
          SafeArea(
            bottom: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Expanded(child: Text('Favorites', style: AppText.heading(28, letterSpacing: -.5))),
                      if (favs.isNotEmpty) Text('${favs.length} saved', style: AppText.body(13, color: c.textMuted)),
                    ],
                  ),
                ),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 350),
                    child: !catalog.hasValue
                        ? Center(
                            key: const ValueKey('unavailable'),
                            child: catalog.isLoading
                                ? const CircularProgressIndicator(color: Brand.orange)
                                : SingleChildScrollView(
                                    child: EmptyState(
                                      icon: Icons.wifi_off_rounded,
                                      title: 'Couldn’t load favorites',
                                      message: 'Check your connection and try again.',
                                      actionLabel: 'Retry',
                                      onAction: () => ref.invalidate(catalogProvider),
                                    ),
                                  ),
                          )
                        : favs.isEmpty
                        ? Center(
                            key: const ValueKey('empty'),
                            child: SingleChildScrollView(
                              child: EmptyState(
                                icon: Icons.favorite_border_rounded,
                                tint: Brand.heart,
                                title: 'No favorites yet',
                                message: 'Tap the heart on any kitchen to keep it here.',
                                actionLabel: 'Explore restaurants',
                                onAction: () => context.push(Routes.restaurants),
                              ),
                            ),
                          )
                        : GridView.builder(
                            key: const ValueKey('grid'),
                            padding: const EdgeInsets.fromLTRB(20, 16, 20, 120),
                            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 2,
                              crossAxisSpacing: 12,
                              mainAxisSpacing: 12,
                              mainAxisExtent: 196,
                            ),
                            itemCount: favs.length,
                            itemBuilder: (context, i) {
                              final r = favs[i];
                              final removing = _removing.contains(r.id);
                              return AnimatedScale(
                                key: ValueKey(r.id),
                                scale: removing ? .6 : 1,
                                duration: const Duration(milliseconds: 260),
                                curve: Curves.easeInBack,
                                child: AnimatedOpacity(
                                  opacity: removing ? 0 : 1,
                                  duration: const Duration(milliseconds: 260),
                                  child: _FavCard(restaurant: r, onRemove: () => _remove(r)),
                                ),
                              ).animate(delay: (50 * i).ms).fadeIn(duration: 300.ms).scaleXY(begin: .92, end: 1);
                            },
                          ),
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

class _FavCard extends StatelessWidget {
  const _FavCard({required this.restaurant, required this.onRemove});
  final Restaurant restaurant;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final r = restaurant;
    final tag = restaurantHeroTag(r.id, 'favorites');
    return Stack(
      children: [
        Positioned.fill(
          child: Semantics(
            button: true,
            label: '${r.name}, rated ${r.rating}, ${r.etaLabel}',
            excludeSemantics: true,
            child: Pressable(
              onTap: () => context.push(Routes.restaurant(r.id), extra: tag),
              child: Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: c.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      height: 112,
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: const Alignment(0, .4),
                          radius: .7,
                          colors: [Brand.orange.withValues(alpha: .26), Brand.orange.withValues(alpha: 0)],
                        ),
                      ),
                      child: OverflowBox(
                        maxHeight: 140,
                        alignment: const Alignment(0, .6),
                        child: Hero(tag: tag, child: FoodImage(r.image, size: 120)),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            r.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.body(14, weight: FontWeight.w600),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              RatingLabel(r.rating),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  '${r.etaRange} min',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppText.body(12, color: c.textSecondary),
                                ),
                              ),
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
        ),
        Positioned(
          top: 4,
          right: 4,
          child: HeartButton(active: true, backdrop: true, name: r.name, onToggle: onRemove),
        ),
      ],
    );
  }
}
