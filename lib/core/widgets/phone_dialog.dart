import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/auth_repository.dart';
import '../../state/auth_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Asks the signed-in user for their phone number and saves it. Returns true if saved.
Future<bool> askForPhone(BuildContext context) async =>
    await showDialog<bool>(context: context, builder: (_) => const _PhoneDialog()) ?? false;

class _PhoneDialog extends ConsumerStatefulWidget {
  const _PhoneDialog();

  @override
  ConsumerState<_PhoneDialog> createState() => _PhoneDialogState();
}

class _PhoneDialogState extends ConsumerState<_PhoneDialog> {
  late final _phone = TextEditingController(text: ref.read(authProvider)?.phone);
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    final phone = _phone.text.trim();
    if (!RegExp(r'^\+?[0-9 ]{9,19}$').hasMatch(phone)) {
      setState(() => _error = 'Enter a valid phone number.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authProvider.notifier).updatePhone(phone);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e is AuthException ? e.message : 'Couldn’t save the number. Try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return AlertDialog(
      title: Text('Your phone number', style: AppText.heading(20)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('The rider needs it for your orders.', style: AppText.body(14, color: c.textSecondary)),
          const SizedBox(height: 14),
          TextField(
            controller: _phone,
            autofocus: true,
            keyboardType: TextInputType.phone,
            autofillHints: const [AutofillHints.telephoneNumber],
            onSubmitted: (_) => _save(),
            decoration: InputDecoration(labelText: 'Phone', hintText: '+94 7X XXX XXXX', errorText: _error, errorMaxLines: 3),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context, false), child: const Text('Not now')),
        TextButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Saving…' : 'Save')),
      ],
    );
  }
}
