import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/auth_repository.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../../state/saved_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'common.dart';

/// Lists the saved addresses: choose one, add, edit or delete.
Future<void> showAddressSheet(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  // Above the tab bar.
  useRootNavigator: true,
  useSafeArea: true,
  builder: (_) => const _AddressSheet(),
);

/// Adds a new address, or edits [existing]. Returns true if it was saved.
Future<bool> showAddressForm(BuildContext context, {Address? existing}) async =>
    await showDialog<bool>(context: context, builder: (_) => _AddressForm(existing: existing)) ?? false;

IconData addressIcon(String label) => switch (label.trim().toLowerCase()) {
  'home' => Icons.home_outlined,
  'work' || 'office' => Icons.work_outline_rounded,
  _ => Icons.location_on_outlined,
};

String _messageOf(Object error) => error is AuthException ? error.message : 'Couldn’t save the change. Try again.';

class _AddressSheet extends ConsumerStatefulWidget {
  const _AddressSheet();

  @override
  ConsumerState<_AddressSheet> createState() => _AddressSheetState();
}

class _AddressSheetState extends ConsumerState<_AddressSheet> {
  String? _error;
  bool _busy = false;

  Future<bool> _run(Future<void> Function(AddressesNotifier) change) async {
    if (_busy) return false;
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      await change(ref.read(addressesProvider.notifier));
    } catch (e) {
      error = _messageOf(e);
    }
    // An ended session signs out, which closes this sheet.
    if (mounted) {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
    return error == null;
  }

  Future<void> _choose(String id) async {
    if (await _run((n) => n.choose(id)) && mounted) Navigator.pop(context);
  }

  Future<void> _delete(Address address) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete this address?', style: AppText.heading(20)),
        content: Text('${address.label}: ${address.line}', style: AppText.body(14)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('Delete', style: AppText.body(14, weight: FontWeight.w700, color: Brand.dangerText)),
          ),
        ],
      ),
    );
    if (sure == true) await _run((n) => n.remove(address.id));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final addresses = ref.watch(addressesProvider);
    final selected = ref.watch(selectedAddressProvider)?.id;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Deliver to', style: AppText.heading(20, weight: FontWeight.w600)),
            const SizedBox(height: 14),
            if (addresses.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Text('You haven’t saved an address yet.', style: AppText.body(14, color: c.textSecondary)),
              ),
            for (final a in addresses)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Semantics(
                  inMutuallyExclusiveGroup: true,
                  checked: a.id == selected,
                  child: Pressable(
                    scale: .98,
                    onTap: () => _choose(a.id),
                    child: CardBox(
                      padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
                      border: Border.all(
                        color: a.id == selected ? Brand.orange : c.border,
                        width: a.id == selected ? 1.5 : 1,
                      ),
                      child: Row(
                        children: [
                          Icon(a.id == selected ? Icons.check_circle_rounded : addressIcon(a.label), color: c.accent),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(a.label, style: AppText.body(15, weight: FontWeight.w600)),
                                Text('${a.line}, ${a.city}', style: AppText.body(13, color: c.textSecondary)),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Edit ${a.label}',
                            onPressed: () => showAddressForm(context, existing: a),
                            icon: Icon(Icons.edit_outlined, size: 20, color: c.textSecondary),
                          ),
                          IconButton(
                            tooltip: 'Delete ${a.label}',
                            onPressed: () => _delete(a),
                            icon: Icon(Icons.delete_outline_rounded, size: 20, color: c.textSecondary),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(_error!, style: AppText.body(13, color: Brand.dangerText)),
              ),
            if (_busy) const Padding(padding: EdgeInsets.only(bottom: 10), child: LinearProgressIndicator()),
            OutlinePill(label: 'Add address', icon: Icons.add_rounded, onPressed: () => showAddressForm(context)),
          ],
        ),
      ),
    );
  }
}

class _AddressForm extends ConsumerStatefulWidget {
  const _AddressForm({this.existing});
  final Address? existing;

  @override
  ConsumerState<_AddressForm> createState() => _AddressFormState();
}

class _AddressFormState extends ConsumerState<_AddressForm> {
  final _form = GlobalKey<FormState>();
  late final _label = TextEditingController(text: widget.existing?.label ?? 'Home');
  late final _line = TextEditingController(text: widget.existing?.line);
  late final _city = TextEditingController(text: widget.existing?.city);
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _label.dispose();
    _line.dispose();
    _city.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(addressesProvider.notifier)
          .save(
            Address(
              id: widget.existing?.id ?? '',
              label: _label.text.trim(),
              line: _line.text.trim(),
              city: _city.text.trim(),
              isDefault: widget.existing?.isDefault ?? false,
            ),
          );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _messageOf(e);
      });
    }
  }

  /// The same limits as the server.
  Widget _field(TextEditingController controller, String label, int min, int max, {TextInputAction? action}) =>
      TextFormField(
        controller: controller,
        textInputAction: action ?? TextInputAction.next,
        textCapitalization: TextCapitalization.words,
        onFieldSubmitted: action == TextInputAction.done ? (_) => _save() : null,
        decoration: InputDecoration(labelText: label),
        validator: (v) {
          final length = (v ?? '').trim().length;
          if (length < min) return 'Enter the ${label.toLowerCase()}.';
          return length > max ? 'Keep it under $max characters.' : null;
        },
      );

  /// Kitchens deliver within their own district, so people pick the district instead of typing a city.
  /// If the catalog hasn't loaded there is nothing to pick from, so a text field stands in.
  Widget _district(List<String> districts) => DropdownButtonFormField<String>(
    initialValue: districts.contains(_city.text) ? _city.text : null,
    isExpanded: true,
    decoration: const InputDecoration(labelText: 'District'),
    items: [for (final d in districts) DropdownMenuItem(value: d, child: Text(d))],
    onChanged: (value) => _city.text = value ?? '',
    validator: (value) => value == null ? 'Choose the district.' : null,
  );

  @override
  Widget build(BuildContext context) {
    final districts = ref.watch(catalogProvider).value?.districts ?? const <String>[];
    return AlertDialog(
      title: Text(widget.existing == null ? 'New address' : 'Edit address', style: AppText.heading(20)),
      content: SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _field(_label, 'Label', 1, 30),
              _field(_line, 'Street address', 5, 200),
              if (districts.isEmpty) _field(_city, 'City', 2, 60, action: TextInputAction.done) else _district(districts),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(_error!, style: AppText.body(13, color: Brand.dangerText)),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context, false), child: const Text('Cancel')),
        TextButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Saving…' : 'Save')),
      ],
    );
  }
}
