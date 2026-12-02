import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/catalog.dart';
import '../../data/location_service.dart';
import '../../state/app_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../utils/location.dart';
import 'common.dart';

/// Explains why the app wants the location and, only if the person agrees, asks the phone for it.
/// Shown once after login. Saying "Not now" is remembered, and the district list still offers
/// "Use my location" later.
Future<void> offerLocation(BuildContext context, WidgetRef ref) async {
  final allow = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      icon: const Icon(Icons.location_on_rounded, color: Brand.orange, size: 32),
      title: const Text('Find kitchens near you?'),
      content: Text(
        'YumLanka can use your location once, to pick your district and show the kitchens that deliver to you.\n\n'
        'It is not tracked in the background and not saved on our server. You can say no and choose a district yourself.',
        style: AppText.body(14, color: dialogContext.c.textSecondary, height: 1.5),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Not now')),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Allow')),
      ],
    ),
  );
  if (!context.mounted) return;
  ref.read(locationChoiceProvider.notifier).set(allow == true ? 'allowed' : 'declined');
  if (allow == true) await useMyLocation(context, ref);
}

/// Reads the location once and, if it is in Sri Lanka, switches the district to the nearest one.
Future<void> useMyLocation(BuildContext context, WidgetRef ref) async {
  final service = ref.read(locationServiceProvider);
  final result = await service.locate();
  if (!context.mounted) return;
  switch (result.status) {
    case LocationStatus.ok:
      final Catalog? catalog = await ref.read(catalogProvider.future).then<Catalog?>((c) => c, onError: (_) => null);
      if (!context.mounted) return;
      final district = catalog == null ? null : nearestDistrict(catalog.restaurants, result.latitude!, result.longitude!);
      if (district == null) {
        showYLSnack(context, 'No kitchens near your location yet. Pick a district instead.', icon: Icons.info_outline_rounded);
      } else {
        ref.read(districtProvider.notifier).select(district);
        showYLSnack(context, 'Showing kitchens in $district');
      }
    case LocationStatus.denied:
      showYLSnack(context, 'Location is off. Pick a district instead.', icon: Icons.info_outline_rounded);
    case LocationStatus.deniedForever:
      showYLSnack(
        context,
        'Location is blocked for YumLanka. Allow it in your phone settings, or pick a district.',
        icon: Icons.info_outline_rounded,
      );
    case LocationStatus.serviceOff:
      showYLSnack(context, 'Switch on location on your phone, or pick a district.', icon: Icons.info_outline_rounded);
    case LocationStatus.failed:
      showYLSnack(context, 'Couldn’t find your location. Pick a district instead.', icon: Icons.info_outline_rounded);
  }
}
