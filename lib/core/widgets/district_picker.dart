import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../state/app_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'common.dart';
import 'location_prompt.dart';

const allDistrictsLabel = 'All of Sri Lanka';

/// A pill showing the chosen district; tapping it opens the list.
class DistrictPill extends ConsumerWidget {
  const DistrictPill({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final selected = ref.watch(districtProvider);
    final districts = ref.watch(catalogProvider).value?.districts ?? const <String>[];
    final label = selected ?? allDistrictsLabel;
    return Semantics(
      button: true,
      label: 'District: $label. Change district',
      excludeSemantics: true,
      child: Pressable(
        onTap: districts.isEmpty ? null : () => _pick(context, ref, districts, selected),
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: selected == null ? c.borderStrong : Brand.orange),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.map_outlined, size: 16, color: c.accent),
              const SizedBox(width: 8),
              Flexible(
                child: Text(label, overflow: TextOverflow.ellipsis, style: AppText.body(14, weight: FontWeight.w600)),
              ),
              Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: c.accent),
            ],
          ),
        ),
      ),
    );
  }

  void _pick(BuildContext context, WidgetRef ref, List<String> districts, String? selected) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      // Above the tab bar, which would otherwise cover the end of the list.
      useRootNavigator: true,
      useSafeArea: true,
      builder: (sheetContext) => SizedBox(
        height: MediaQuery.sizeOf(sheetContext).height * .7,
        child: ListView.builder(
          itemCount: districts.length + 2,
          itemBuilder: (context, i) {
            if (i == 0) {
              return ListTile(
                leading: const Icon(Icons.my_location_rounded, color: Brand.orange),
                title: Text('Use my location', style: AppText.body(15, weight: FontWeight.w600, color: context.c.accent)),
                onTap: () {
                  Navigator.pop(sheetContext);
                  useMyLocation(context, ref);
                },
              );
            }
            i -= 1;
            final district = i == 0 ? null : districts[i - 1];
            final isSelected = district == selected;
            return ListTile(
              title: Text(district ?? allDistrictsLabel, style: AppText.body(15)),
              selected: isSelected,
              trailing: isSelected ? const Icon(Icons.check_circle_rounded, color: Brand.orange) : null,
              onTap: () {
                ref.read(districtProvider.notifier).select(district);
                Navigator.pop(sheetContext);
              },
            );
          },
        ),
      ),
    );
  }
}
